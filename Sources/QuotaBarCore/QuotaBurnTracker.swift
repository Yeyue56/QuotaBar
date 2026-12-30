import Foundation

/**
 * 模块：配额消耗速率与趋势追踪
 * 职责：记录各池采样点与各厂商每日峰值 Tokens，估算近期消耗速率、耗尽预计时间与重置前存活判断。
 * 边界：仅在 UserDefaults 中保存无凭据的数值序列与本地日期计数，不访问网络、数据库或界面。
 */
public struct QuotaSample: Equatable, Sendable, Codable {
    public var timestamp: Date
    public var usedPercent: Double?
    public var tokens: Int?

    public init(timestamp: Date, usedPercent: Double?, tokens: Int?) {
        self.timestamp = timestamp
        self.usedPercent = usedPercent
        self.tokens = tokens
    }
}

public struct BurnEstimate: Equatable, Sendable {
    public var recentPercentDelta: Double?
    public var recentTokensDelta: Int?
    public var percentPerHour: Double?
    public var estimatedTimeToFull: TimeInterval?
    public var willSurviveReset: Bool?

    public init(
        recentPercentDelta: Double?, recentTokensDelta: Int?, percentPerHour: Double?,
        estimatedTimeToFull: TimeInterval?, willSurviveReset: Bool?
    ) {
        self.recentPercentDelta = recentPercentDelta
        self.recentTokensDelta = recentTokensDelta
        self.percentPerHour = percentPerHour
        self.estimatedTimeToFull = estimatedTimeToFull
        self.willSurviveReset = willSurviveReset
    }
}

public struct BurnHistoryData: Equatable, Sendable, Codable {
    public var samples: [String: [QuotaSample]]
    public var dailyPeakTokens: [String: [String: Int]]

    public init(samples: [String: [QuotaSample]] = [:], dailyPeakTokens: [String: [String: Int]] = [:]) {
        self.samples = samples
        self.dailyPeakTokens = dailyPeakTokens
    }
}

/// UserDefaults 读写是线程安全的。这里只保存百分比和 Tokens 历史，不保存任何凭据。
public struct QuotaBurnStore: @unchecked Sendable {
    public static let key = "quotabar.burnHistory"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func load() -> BurnHistoryData {
        guard let data = defaults.data(forKey: Self.key),
              let decoded = try? JSONDecoder().decode(BurnHistoryData.self, from: data) else {
            return BurnHistoryData()
        }
        return decoded
    }

    public func save(_ history: BurnHistoryData) {
        guard let data = try? JSONEncoder().encode(history) else { return }
        defaults.set(data, forKey: Self.key)
    }
}

public enum QuotaBurnAnalyzer {
    private static let maxSamplesPerPool = 180
    private static let maxDailyDays = 14
    private static let resetDropThreshold: Double = 15.0
    private static let meaningfulPercentDelta: Double = 0.1
    private static let minimumSpanSeconds: TimeInterval = 60

    public static func record(
        history: inout BurnHistoryData, poolKey: String, usedPercent: Double?, tokens: Int?,
        now: Date, minSpacing: TimeInterval = 60, maxAge: TimeInterval = 3600 * 6
    ) {
        let validPercent = usedPercent.flatMap { $0.isFinite ? $0 : nil }
        let validTokens = tokens.flatMap { $0 >= 0 ? $0 : nil }
        let cutoff = now.addingTimeInterval(-max(0, maxAge))
        var list = (history.samples[poolKey] ?? [])
            .filter { $0.timestamp >= cutoff && $0.timestamp <= now }
            .sorted { $0.timestamp < $1.timestamp }

        guard validPercent != nil || validTokens != nil else {
            history.samples[poolKey] = list.isEmpty ? nil : list
            return
        }

        // 已用百分比骤降超过 15% 视为额度重置，清空旧采样以免污染新周期速率。
        if let currentPercent = validPercent,
           let previousPercent = list.last(where: { $0.usedPercent != nil })?.usedPercent,
           previousPercent - currentPercent > resetDropThreshold {
            list.removeAll()
        }

        let shouldAppend = list.last.map { last in
            now.timeIntervalSince(last.timestamp) >= minSpacing
                || hasMeaningfulChange(previous: last.usedPercent, current: validPercent)
                || last.tokens != validTokens
        } ?? true

        if shouldAppend {
            list.append(QuotaSample(timestamp: now, usedPercent: validPercent, tokens: validTokens))
        }
        if list.count > maxSamplesPerPool {
            list = Array(list.suffix(maxSamplesPerPool))
        }
        history.samples[poolKey] = list
    }

    public static func recordDailyTokens(
        history: inout BurnHistoryData, vendor: VendorID, todayTokens: Int,
        now: Date, calendar: Calendar = .current
    ) {
        guard todayTokens >= 0 else { return }
        let todayKey = dayKey(for: now, calendar: calendar)
        var peaks = history.dailyPeakTokens[vendor.rawValue] ?? [:]
        peaks[todayKey] = max(peaks[todayKey] ?? 0, todayTokens)

        if let cutoffDate = calendar.date(byAdding: .day, value: -(maxDailyDays - 1), to: now) {
            let cutoffKey = dayKey(for: cutoffDate, calendar: calendar)
            peaks = peaks.filter { $0.key >= cutoffKey }
        }
        if peaks.count > maxDailyDays {
            let kept = Set(peaks.keys.sorted().suffix(maxDailyDays))
            peaks = peaks.filter { kept.contains($0.key) }
        }
        history.dailyPeakTokens[vendor.rawValue] = peaks
    }

    public static func dailySeries(
        history: BurnHistoryData, vendor: VendorID, days: Int = 7,
        now: Date, calendar: Calendar = .current
    ) -> [(dayKey: String, tokens: Int)] {
        guard days > 0 else { return [] }
        let peaks = history.dailyPeakTokens[vendor.rawValue] ?? [:]
        return (-(days - 1)...0).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: now) else { return nil }
            let key = dayKey(for: date, calendar: calendar)
            return (dayKey: key, tokens: peaks[key] ?? 0)
        }
    }

    public static func estimate(
        samples: [QuotaSample], currentUsedPercent: Double?, resetAt: Date?,
        now: Date, lookback: TimeInterval = 3600
    ) -> BurnEstimate? {
        let cutoff = now.addingTimeInterval(-max(0, lookback))
        let recent = samples
            .filter { $0.timestamp >= cutoff && $0.timestamp <= now }
            .sorted { $0.timestamp < $1.timestamp }

        var recentPercentDelta: Double?
        var percentPerHour: Double?
        var estimatedTimeToFull: TimeInterval?
        var willSurviveReset: Bool?
        var hasPercentSpan = false

        let validCurrent = currentUsedPercent.flatMap { $0.isFinite ? $0 : nil }
        let endPoint: (Date, Double)? = validCurrent.map { (now, $0) }
            ?? recent.last(where: { $0.usedPercent?.isFinite == true }).map { ($0.timestamp, $0.usedPercent!) }

        if let start = recent.first(where: { $0.usedPercent?.isFinite == true }),
           let startPercent = start.usedPercent, let (endTime, endPercent) = endPoint,
           endTime.timeIntervalSince(start.timestamp) >= minimumSpanSeconds {
            hasPercentSpan = true
            let span = endTime.timeIntervalSince(start.timestamp)
            let positiveDelta = max(0, endPercent - startPercent)
            recentPercentDelta = positiveDelta > 0 ? positiveDelta : nil
            let rate = positiveDelta / (span / 3600.0)
            percentPerHour = rate

            let exhausted = QuotaDepletion.isExhausted(usedPercent: endPercent)
            if !exhausted && rate > 0 {
                estimatedTimeToFull = (max(0, 100.0 - endPercent) / rate) * 3600.0
            }
            if let resetAt, resetAt.timeIntervalSince(now) > 0 {
                if let eta = estimatedTimeToFull {
                    willSurviveReset = eta >= resetAt.timeIntervalSince(now)
                } else if rate == 0 && !exhausted {
                    willSurviveReset = true
                }
            }
        }

        var recentTokensDelta: Int?
        var hasTokensSpan = false
        if let firstTok = recent.first(where: { $0.tokens != nil }),
           let lastTok = recent.last(where: { $0.tokens != nil }),
           let startCount = firstTok.tokens, let endCount = lastTok.tokens,
           lastTok.timestamp.timeIntervalSince(firstTok.timestamp) >= minimumSpanSeconds {
            hasTokensSpan = true
            recentTokensDelta = endCount > startCount ? (endCount - startCount) : nil
        }

        guard hasPercentSpan || hasTokensSpan else { return nil }
        return BurnEstimate(
            recentPercentDelta: recentPercentDelta, recentTokensDelta: recentTokensDelta,
            percentPerHour: percentPerHour, estimatedTimeToFull: estimatedTimeToFull,
            willSurviveReset: willSurviveReset
        )
    }

    private static func hasMeaningfulChange(previous: Double?, current: Double?) -> Bool {
        switch (previous, current) {
        case let (prev?, curr?): return abs(curr - prev) >= meaningfulPercentDelta
        case (.none, .none): return false
        default: return true
        }
    }

    private static func dayKey(for date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
