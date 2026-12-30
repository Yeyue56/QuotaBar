import Foundation

/**
 * 模块：工作流与菜单栏展示偏好
 * 职责：定义菜单栏范围、视觉样式、刷新间隔与工作流开关模型，并通过 UserDefaults 持久化读写。
 * 边界：只保存展示与刷新偏好，不存储任何凭据或令牌，不依赖 AppKit 或 SwiftUI。
 */
public enum MenuBarScope: String, CaseIterable, Equatable, Sendable, Codable {
    case singleVendor
    case allVendors
}

public enum MenuBarVisualStyle: String, CaseIterable, Equatable, Sendable, Codable {
    case monochrome
    case tinted
    case microBar
}

public enum RefreshIntervalOption: Int, CaseIterable, Equatable, Sendable, Codable {
    case s15 = 15
    case s30 = 30
    case s60 = 60
    case s300 = 300

    public var seconds: TimeInterval {
        TimeInterval(rawValue)
    }
}

public struct WorkflowSettings: Equatable, Sendable, Codable {
    public var scope: MenuBarScope
    public var visualStyle: MenuBarVisualStyle
    public var refreshInterval: RefreshIntervalOption
    public var autoFollowIDE: Bool
    public var statusExportEnabled: Bool

    public init(
        scope: MenuBarScope = .singleVendor,
        visualStyle: MenuBarVisualStyle = .monochrome,
        refreshInterval: RefreshIntervalOption = .s15,
        autoFollowIDE: Bool = false,
        statusExportEnabled: Bool = false
    ) {
        self.scope = scope
        self.visualStyle = visualStyle
        self.refreshInterval = refreshInterval
        self.autoFollowIDE = autoFollowIDE
        self.statusExportEnabled = statusExportEnabled
    }
}

/// UserDefaults 读写是线程安全的。这里只保存展示与刷新偏好，不保存凭据。
public struct WorkflowSettingsStore: @unchecked Sendable {
    public static let scopeKey = "quotabar.menuBarScope"
    public static let visualStyleKey = "quotabar.menuBarStyle"
    public static let refreshIntervalKey = "quotabar.refreshInterval"
    public static let autoFollowIDEKey = "quotabar.autoFollowIDE"
    public static let statusExportEnabledKey = "quotabar.statusExportEnabled"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> WorkflowSettings {
        let scope = defaults.string(forKey: Self.scopeKey)
            .flatMap(MenuBarScope.init(rawValue:)) ?? .singleVendor
        let visualStyle = defaults.string(forKey: Self.visualStyleKey)
            .flatMap(MenuBarVisualStyle.init(rawValue:)) ?? .monochrome
        let refreshInterval = RefreshIntervalOption(
            rawValue: defaults.integer(forKey: Self.refreshIntervalKey)
        ) ?? .s15
        let autoFollowIDE = defaults.bool(forKey: Self.autoFollowIDEKey)
        let statusExportEnabled = defaults.bool(forKey: Self.statusExportEnabledKey)

        return WorkflowSettings(
            scope: scope,
            visualStyle: visualStyle,
            refreshInterval: refreshInterval,
            autoFollowIDE: autoFollowIDE,
            statusExportEnabled: statusExportEnabled
        )
    }

    public func save(_ settings: WorkflowSettings) {
        defaults.set(settings.scope.rawValue, forKey: Self.scopeKey)
        defaults.set(settings.visualStyle.rawValue, forKey: Self.visualStyleKey)
        defaults.set(settings.refreshInterval.rawValue, forKey: Self.refreshIntervalKey)
        defaults.set(settings.autoFollowIDE, forKey: Self.autoFollowIDEKey)
        defaults.set(settings.statusExportEnabled, forKey: Self.statusExportEnabledKey)
    }
}
