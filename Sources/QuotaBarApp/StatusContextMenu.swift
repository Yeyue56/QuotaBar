import AppKit
import QuotaBarCore

/**
 * 模块：菜单栏右键快捷菜单
 * 职责：在用户右键状态栏图标时构建并弹出原生 NSMenu，提供厂商切换、多厂商显示、样式/频率、开机自启与退出等快捷操作。
 * 边界：只组装菜单并转发动作回调，不直接修改模型或持久化偏好。
 */
struct StatusContextMenuActions {
    var activeVendor: VendorID
    var vendorSummaries: [VendorID: String]
    var scope: MenuBarScope
    var percentMode: PercentDisplayMode
    var visualStyle: MenuBarVisualStyle
    var refreshInterval: RefreshIntervalOption
    var launchAtLogin: Bool
    var selectVendor: @MainActor (VendorID) -> Void
    var setScope: @MainActor (MenuBarScope) -> Void
    var togglePercentMode: @MainActor () -> Void
    var setVisualStyle: @MainActor (MenuBarVisualStyle) -> Void
    var setRefreshInterval: @MainActor (RefreshIntervalOption) -> Void
    var toggleLaunchAtLogin: @MainActor () -> Void
    var refreshNow: @MainActor () -> Void
    var openConsole: @MainActor () -> Void
    var quitApp: @MainActor () -> Void
}

@MainActor
final class StatusContextMenuController: NSObject {
    override init() {
        super.init()
    }

    func popUp(from button: NSStatusBarButton, actions: StatusContextMenuActions) {
        let menu = buildMenu(actions: actions)
        let origin = NSPoint(x: 0, y: button.bounds.height + 4)
        menu.popUp(positioning: nil, at: origin, in: button)
    }

    private func buildMenu(actions: StatusContextMenuActions) -> NSMenu {
        let menu = NSMenu()
        appendVendorItems(to: menu, actions: actions)
        menu.addItem(.separator())

        let nextScope: MenuBarScope = actions.scope == .allVendors ? .singleVendor : .allVendors
        menu.addItem(makeItem(
            title: L10n.text(.scopeAllVendors),
            checked: actions.scope == .allVendors
        ) {
            actions.setScope(nextScope)
        })
        menu.addItem(makeItem(
            title: L10n.text(.percentModeRemaining),
            checked: actions.percentMode == .remaining
        ) {
            actions.togglePercentMode()
        })

        let styleItem = NSMenuItem(title: L10n.text(.menuBarStyleLabel), action: nil, keyEquivalent: "")
        styleItem.submenu = buildStyleMenu(actions: actions)
        menu.addItem(styleItem)

        let intervalItem = NSMenuItem(title: L10n.text(.refreshIntervalLabel), action: nil, keyEquivalent: "")
        intervalItem.submenu = buildIntervalMenu(actions: actions)
        menu.addItem(intervalItem)

        menu.addItem(.separator())
        menu.addItem(makeItem(
            title: L10n.text(.launchAtLogin),
            checked: actions.launchAtLogin
        ) {
            actions.toggleLaunchAtLogin()
        })
        menu.addItem(makeItem(title: L10n.text(.refreshLogin)) {
            actions.refreshNow()
        })
        menu.addItem(makeItem(title: L10n.text(.openConsole)) {
            actions.openConsole()
        })

        menu.addItem(.separator())
        menu.addItem(makeItem(title: L10n.text(.quitApp)) {
            actions.quitApp()
        })
        return menu
    }

    private func appendVendorItems(to menu: NSMenu, actions: StatusContextMenuActions) {
        for vendor in VendorID.allCases {
            let name = Self.vendorTitle(vendor)
            let title: String
            if let summary = actions.vendorSummaries[vendor], !summary.isEmpty {
                title = "\(name)  ·  \(summary)"
            } else {
                title = name
            }
            menu.addItem(makeItem(title: title, checked: vendor == actions.activeVendor) {
                actions.selectVendor(vendor)
            })
        }
    }

    private func buildStyleMenu(actions: StatusContextMenuActions) -> NSMenu {
        let submenu = NSMenu()
        for style in MenuBarVisualStyle.allCases {
            submenu.addItem(makeItem(
                title: Self.styleTitle(style),
                checked: style == actions.visualStyle
            ) {
                actions.setVisualStyle(style)
            })
        }
        return submenu
    }

    private func buildIntervalMenu(actions: StatusContextMenuActions) -> NSMenu {
        let submenu = NSMenu()
        for interval in RefreshIntervalOption.allCases {
            submenu.addItem(makeItem(
                title: Self.intervalTitle(interval),
                checked: interval == actions.refreshInterval
            ) {
                actions.setRefreshInterval(interval)
            })
        }
        return submenu
    }

    private func makeItem(
        title: String,
        checked: Bool = false,
        action: @escaping @MainActor () -> Void
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(handleMenuItem(_:)), keyEquivalent: "")
        item.target = self
        item.state = checked ? .on : .off
        item.representedObject = MenuActionBox(action)
        return item
    }

    @objc private func handleMenuItem(_ sender: NSMenuItem) {
        guard let box = sender.representedObject as? MenuActionBox else { return }
        box.run()
    }

    private static func vendorTitle(_ vendor: VendorID) -> String {
        switch vendor {
        case .cursor: return "Cursor"
        case .antigravity: return "Antigravity"
        case .gpt: return "GPT"
        }
    }

    private static func styleTitle(_ style: MenuBarVisualStyle) -> String {
        switch style {
        case .monochrome: return L10n.text(.styleMonochrome)
        case .tinted: return L10n.text(.styleTinted)
        case .microBar: return L10n.text(.styleMicroBar)
        }
    }

    private static func intervalTitle(_ interval: RefreshIntervalOption) -> String {
        if interval.rawValue >= 60 {
            return L10n.format(.intervalMinutes, interval.rawValue / 60)
        }
        return L10n.format(.intervalSeconds, interval.rawValue)
    }
}

private final class MenuActionBox {
    let run: @MainActor () -> Void

    init(_ run: @escaping @MainActor () -> Void) {
        self.run = run
    }
}
