import Foundation

/**
 * 模块：配额阈值、耗尽与回血提醒引擎
 * 职责：持久化提醒偏好与单次回血关注项，并基于状态机生成防抖去重后的提醒事件。
 * 边界：纯状态评估与偏好存储，不调用系统通知框架，不访问网络，也不保存凭据。
 */
public enum QuotaThresholdOption: Int, CaseIterable, Equatable, Sendable, Codable {
    case off = 0
    case p80 = 80
    case p90 = 90
    case p95 = 95
}

public struct QuotaAlertSettings: Equatable, Sendable, Codable {
    public var threshold: QuotaThresholdOption
    public var autoNotifyOnRecovery: Bool
    public var notifyOnLoginExpired: Bool

    public init(
        threshold: QuotaThresholdOption = .off,
        autoNotifyOnRecovery: Bool = false,
        notifyOnLoginExpired: Bool = false
    ) {
        self.threshold = threshold
        self.autoNotifyOnRecovery = autoNotifyOnRecovery
        self.notifyOnLoginExpired = notifyOnLoginExpired
    }
}

/// UserDefaults 读写是线程安全的。这里只保存提醒开关与单次回血关注池标识，不保存凭据。
public struct QuotaAlertSettingsStore: @unchecked Sendable {
    public static let settingsKey = "quotabar.alertSettings"
    public static let watchesKey = "quotabar.recoveryWatches"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func loadSettings() -> QuotaAlertSettings {
        guard let data = defaults.data(forKey: Self.settingsKey),
              let decoded = try? JSONDecoder().decode(QuotaAlertSettings.self, from: data) else {
            return QuotaAlertSettings()
        }
        return decoded
    }

    public func saveSettings(_ settings: QuotaAlertSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: Self.settingsKey)
    }

    public func loadWatches() -> Set<String> {
        Set(defaults.stringArray(forKey: Self.watchesKey) ?? [])
    }

    public func saveWatches(_ watches: Set<String>) {
        defaults.set(watches.sorted(), forKey: Self.watchesKey)
    }
}

public struct QuotaPoolObservation: Equatable, Sendable {
    public var poolKey: String
    public var displayName: String
    public var usedPercent: Double?
    public var isExhausted: Bool
    public var resetAt: Date?

    public init(
        poolKey: String,
        displayName: String,
        usedPercent: Double?,
        isExhausted: Bool,
        resetAt: Date?
    ) {
        self.poolKey = poolKey
        self.displayName = displayName
        self.usedPercent = usedPercent
        self.isExhausted = isExhausted
        self.resetAt = resetAt
    }
}

public enum QuotaAlertEvent: Equatable, Sendable {
    case thresholdReached(poolKey: String, displayName: String, usedPercent: Double, threshold: Int)
    case exhausted(poolKey: String, displayName: String, resetAt: Date?)
    case recovered(poolKey: String, displayName: String)
    case loginExpired(vendor: VendorID)
}

public struct QuotaAlertState: Equatable, Sendable {
    public var exhaustedPools: Set<String>
    public var notifiedThresholdKeys: Set<String>
    public var notifiedExhaustedKeys: Set<String>
    public var notifiedExpiredVendors: Set<VendorID>
    public var recoveryWatches: Set<String>

    public init(
        exhaustedPools: Set<String> = [],
        notifiedThresholdKeys: Set<String> = [],
        notifiedExhaustedKeys: Set<String> = [],
        notifiedExpiredVendors: Set<VendorID> = [],
        recoveryWatches: Set<String> = []
    ) {
        self.exhaustedPools = exhaustedPools
        self.notifiedThresholdKeys = notifiedThresholdKeys
        self.notifiedExhaustedKeys = notifiedExhaustedKeys
        self.notifiedExpiredVendors = notifiedExpiredVendors
        self.recoveryWatches = recoveryWatches
    }
}

public enum QuotaAlertEvaluator {
    private static let recoveryMaxUsedPercent: Double = 50.0
    private static let bucketSeconds: TimeInterval = 600.0

    /// 将刷新时刻按 10 分钟取整分桶，避免服务端时钟轻微抖动导致同一周期重复提醒。
    public static func windowBucket(for resetAt: Date?) -> String {
        guard let resetAt else { return "none" }
        let bucket = Int((resetAt.timeIntervalSince1970 / bucketSeconds).rounded())
        return String(bucket)
    }

    public static func evaluate(
        observations: [QuotaPoolObservation],
        expiredVendors: Set<VendorID>,
        settings: QuotaAlertSettings,
        state: inout QuotaAlertState
    ) -> [QuotaAlertEvent] {
        var events: [QuotaAlertEvent] = []

        for obs in observations {
            let bucket = windowBucket(for: obs.resetAt)

            if obs.isExhausted {
                state.exhaustedPools.insert(obs.poolKey)
                if settings.threshold != .off || settings.autoNotifyOnRecovery {
                    let exhaustedKey = "\(obs.poolKey)|\(bucket)"
                    if state.notifiedExhaustedKeys.insert(exhaustedKey).inserted {
                        events.append(.exhausted(
                            poolKey: obs.poolKey,
                            displayName: obs.displayName,
                            resetAt: obs.resetAt
                        ))
                    }
                }
                continue
            }

            let effectiveUsed = obs.usedPercent.flatMap { $0.isFinite ? $0 : nil }
            if state.exhaustedPools.contains(obs.poolKey),
               (effectiveUsed ?? 100.0) <= recoveryMaxUsedPercent {
                state.exhaustedPools.remove(obs.poolKey)
                clearUnboundedDedupeKeys(for: obs.poolKey, state: &state)
                let watched = state.recoveryWatches.contains(obs.poolKey)
                if settings.autoNotifyOnRecovery || watched {
                    events.append(.recovered(poolKey: obs.poolKey, displayName: obs.displayName))
                    state.recoveryWatches.remove(obs.poolKey)
                }
            }

            if settings.threshold != .off,
               let used = effectiveUsed,
               used >= Double(settings.threshold.rawValue) {
                let thresholdKey = "\(obs.poolKey)|\(settings.threshold.rawValue)|\(bucket)"
                if state.notifiedThresholdKeys.insert(thresholdKey).inserted {
                    events.append(.thresholdReached(
                        poolKey: obs.poolKey,
                        displayName: obs.displayName,
                        usedPercent: used,
                        threshold: settings.threshold.rawValue
                    ))
                }
            }
        }

        state.notifiedExpiredVendors.formIntersection(expiredVendors)
        if settings.notifyOnLoginExpired {
            for vendor in VendorID.allCases where expiredVendors.contains(vendor) {
                if state.notifiedExpiredVendors.insert(vendor).inserted {
                    events.append(.loginExpired(vendor: vendor))
                }
            }
        }

        return events
    }

    /// 无刷新时间戳的池在确认回血后清理 `"none"` 桶键，确保下个周期仍能正常提醒。
    private static func clearUnboundedDedupeKeys(for poolKey: String, state: inout QuotaAlertState) {
        state.notifiedExhaustedKeys.remove("\(poolKey)|none")
        for option in QuotaThresholdOption.allCases where option != .off {
            state.notifiedThresholdKeys.remove("\(poolKey)|\(option.rawValue)|none")
        }
    }
}
