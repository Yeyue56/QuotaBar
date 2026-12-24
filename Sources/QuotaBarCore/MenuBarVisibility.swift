import Foundation

/**
 * 模块：菜单栏显示项可见性
 * 职责：管理各厂商卡片在菜单栏上的显示开关状态、GPT 窗口稳定标识与 UserDefaults 持久化。
 * 边界：只记录用户主动关闭的卡片标识，默认全部开启；不涉及视图渲染、网络请求或凭据存储。
 */
public enum GPTWindowKey {
    /// 为 GPT 窗口列表生成稳定且唯一的持久化键；同名同代码窗口按出现顺序追加序号。
    public static func keys(for windows: [GPTWindow]) -> [String] {
        var counts: [String: Int] = [:]
        return windows.map { window in
            let base = "gpt:\(window.code):\(window.title)"
            let next = (counts[base] ?? 0) + 1
            counts[base] = next
            return next == 1 ? base : "\(base)#\(next)"
        }
    }
}

public struct MenuBarVisibility: Equatable, Sendable {
    /// 只保存用户手动关闭的项；未记录的项一律默认在状态栏显示。
    public private(set) var hiddenIDs: Set<String>

    public init(hiddenIDs: Set<String> = []) {
        self.hiddenIDs = hiddenIDs
    }

    public func isVisible(_ id: String) -> Bool {
        !hiddenIDs.contains(id)
    }

    public func isVisible(_ meter: Meter) -> Bool {
        isVisible(meter.rawValue)
    }

    public mutating func setVisible(_ visible: Bool, for id: String) {
        if visible {
            hiddenIDs.remove(id)
        } else {
            hiddenIDs.insert(id)
        }
    }

    public mutating func setVisible(_ visible: Bool, for meter: Meter) {
        setVisible(visible, for: meter.rawValue)
    }

    public func visibleMeters(for vendor: VendorID) -> [Meter] {
        MeterOrder.visualOrder(for: vendor).filter { isVisible($0) }
    }
}

/// UserDefaults 读写是线程安全的。这里只保存被隐藏的卡片标识，不保存凭据。
public struct MenuBarVisibilityStore: @unchecked Sendable {
    public static let key = "quotabar.hiddenMenuBarItems"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> MenuBarVisibility {
        let items = defaults.stringArray(forKey: Self.key) ?? []
        return MenuBarVisibility(hiddenIDs: Set(items))
    }

    public func save(_ visibility: MenuBarVisibility) {
        defaults.set(visibility.hiddenIDs.sorted(), forKey: Self.key)
    }
}
