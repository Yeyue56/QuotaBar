import Foundation

/**
 * 模块：电源与刷新调度策略
 * 职责：结合息屏、锁屏、低电量状态与菜单栏范围，计算实际轮询间隔、跳过休眠后台刷新并决定待刷新厂商顺序。
 * 边界：纯策略计算，不持有定时器或系统通知观察者，不依赖 AppKit 或 SwiftUI。
 */
public struct PowerState: Equatable, Sendable {
    public var isScreenAsleep: Bool
    public var isSessionLocked: Bool
    public var isLowPowerMode: Bool

    public var isPaused: Bool {
        isScreenAsleep || isSessionLocked
    }

    public init(
        isScreenAsleep: Bool = false,
        isSessionLocked: Bool = false,
        isLowPowerMode: Bool = false
    ) {
        self.isScreenAsleep = isScreenAsleep
        self.isSessionLocked = isSessionLocked
        self.isLowPowerMode = isLowPowerMode
    }
}

public enum PowerRefreshPolicy {
    private static let lowPowerMinimumInterval: TimeInterval = 30
    private static let lowPowerMaximumInterval: TimeInterval = 600

    /// 综合用户基础刷新频率、厂商退避间隔（如钥匙串等待 300s）与低电量倍率，计算下一次后台轮询间隔。
    public static func effectiveInterval(
        base: RefreshIntervalOption,
        vendorInterval: TimeInterval,
        power: PowerState
    ) -> TimeInterval {
        let baseSeconds = base.seconds
        let resolved: TimeInterval
        if vendorInterval.isFinite, vendorInterval >= RefreshPolicy.encryptedLoginInterval {
            resolved = max(baseSeconds, vendorInterval)
        } else if vendorInterval.isFinite, vendorInterval > baseSeconds {
            resolved = vendorInterval
        } else {
            resolved = baseSeconds
        }

        if power.isLowPowerMode {
            let doubled = min(lowPowerMaximumInterval, max(lowPowerMinimumInterval, resolved * 2))
            return max(resolved, doubled)
        }
        return resolved
    }

    /// 仅在息屏或锁屏时跳过定时轮询；启动、唤醒、手动、切厂商和打开面板始终继续执行。
    public static func shouldSkipBackgroundTick(reason: RefreshReason, power: PowerState) -> Bool {
        reason == .timer && power.isPaused
    }

    /// 按当前菜单栏范围与卡片可见性生成去重后的待刷新厂商列表，始终以当前厂商排在首位。
    public static func vendorsToRefresh(
        activeVendor: VendorID,
        scope: MenuBarScope,
        visibility: MenuBarVisibility,
        cursor: UsageDisplay,
        antigravity: AntigravityDisplay,
        gpt: GPTDisplay
    ) -> [VendorID] {
        switch scope {
        case .singleVendor:
            return [activeVendor]
        case .allVendors:
            var ordered: [VendorID] = [activeVendor]
            for vendor in VendorID.allCases where vendor != activeVendor {
                if hasVisibleOrDiscoverableItems(vendor: vendor, visibility: visibility, gpt: gpt) {
                    ordered.append(vendor)
                }
            }
            return ordered
        }
    }

    private static func hasVisibleOrDiscoverableItems(
        vendor: VendorID,
        visibility: MenuBarVisibility,
        gpt: GPTDisplay
    ) -> Bool {
        switch vendor {
        case .cursor, .antigravity:
            return !visibility.visibleMeters(for: vendor).isEmpty
        case .gpt:
            guard case .ready(let snapshot) = gpt,
                  snapshot.notice == nil,
                  !snapshot.windows.isEmpty else {
                // 尚未就绪或无已知窗口时保留刷新，确保多厂商模式下能够完成首次发现与恢复。
                return true
            }
            let keys = GPTWindowKey.keys(for: snapshot.windows)
            return keys.contains { visibility.isVisible($0) }
        }
    }
}
