import Foundation

/**
 * 模块：当前厂商
 * 职责：记住菜单栏和控制台正在显示的厂商，并判断过期响应能否落地。
 * 边界：不读取登录，不发起网络请求。
 */
public enum VendorID: String, Codable, Sendable, CaseIterable {
    case cursor
    case antigravity
    case gpt
}

public enum RefreshGate {
    /// 请求发出后若已切换厂商，或又开始了新一轮刷新，这份响应不能覆盖界面和缓存。
    public static func shouldApply(
        startedVendor: VendorID,
        currentVendor: VendorID,
        startedGeneration: Int,
        currentGeneration: Int
    ) -> Bool {
        startedVendor == currentVendor && startedGeneration == currentGeneration
    }
}

/// UserDefaults 读写是线程安全的。这里没有令牌。
public struct VendorSelectionStore: @unchecked Sendable {
    public static let key = "quotabar.vendorID"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 没有记录时保持 Cursor，避免升级后菜单栏从 CM/OM/GB 换成 Antigravity。
    public func load() -> VendorID {
        guard let raw = defaults.string(forKey: Self.key), let vendor = VendorID(rawValue: raw) else {
            return .cursor
        }
        return vendor
    }

    public func save(_ vendor: VendorID) {
        defaults.set(vendor.rawValue, forKey: Self.key)
    }
}
