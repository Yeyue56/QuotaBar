import AppKit
import QuotaBarCore

/**
 * 模块：应用主菜单与快捷键
 * 职责：为 accessory 模式的 QuotaBar 安装最小主菜单，支持关闭窗口、复制/全选、手动刷新、切换百分比模式与厂商快捷键，并响应语言切换更新标题。
 * 边界：不直接持有业务状态，所有动作通过回调转发。
 */
@MainActor
final class AppMainMenuController: NSObject {
    private let onRefresh: @MainActor () -> Void
    private let onSelectVendor: @MainActor (VendorID) -> Void
    private let onTogglePercentMode: @MainActor () -> Void
    private let onQuit: @MainActor () -> Void

    private var quitItem: NSMenuItem?
    private var refreshItem: NSMenuItem?
    private var percentModeItem: NSMenuItem?

    init(
        onRefresh: @escaping @MainActor () -> Void,
        onSelectVendor: @escaping @MainActor (VendorID) -> Void,
        onTogglePercentMode: @escaping @MainActor () -> Void,
        onQuit: @escaping @MainActor () -> Void
    ) {
        self.onRefresh = onRefresh
        self.onSelectVendor = onSelectVendor
        self.onTogglePercentMode = onTogglePercentMode
        self.onQuit = onQuit
        super.init()
    }

    func install() {
        let mainMenu = NSMenu()
        mainMenu.addItem(makeAppMenuItem())
        mainMenu.addItem(makeFileMenuItem())
        mainMenu.addItem(makeEditMenuItem())
        mainMenu.addItem(makeQuotaMenuItem())
        NSApplication.shared.mainMenu = mainMenu
    }

    func refreshTitles() {
        quitItem?.title = L10n.text(.quitApp)
        refreshItem?.title = L10n.text(.refreshLogin)
        percentModeItem?.title = L10n.text(.percentModeLabel)
    }

    private func makeAppMenuItem() -> NSMenuItem {
        let root = NSMenuItem()
        let menu = NSMenu(title: "QuotaBar")
        let quit = makeActionItem(title: L10n.text(.quitApp), action: #selector(handleQuit), key: "q")
        quitItem = quit
        menu.addItem(quit)
        root.submenu = menu
        return root
    }

    private func makeFileMenuItem() -> NSMenuItem {
        let root = NSMenuItem()
        let menu = NSMenu(title: "File")
        menu.addItem(NSMenuItem(
            title: "Close Window",
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        ))
        root.submenu = menu
        return root
    }

    private func makeEditMenuItem() -> NSMenuItem {
        let root = NSMenuItem()
        let menu = NSMenu(title: "Edit")
        menu.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        menu.addItem(NSMenuItem(title: "Select All", action: #selector(NSResponder.selectAll(_:)), keyEquivalent: "a"))
        root.submenu = menu
        return root
    }

    private func makeQuotaMenuItem() -> NSMenuItem {
        let root = NSMenuItem()
        let menu = NSMenu(title: "Quota")
        let refresh = makeActionItem(title: L10n.text(.refreshLogin), action: #selector(handleRefresh), key: "r")
        let percentMode = makeActionItem(
            title: L10n.text(.percentModeLabel),
            action: #selector(handleTogglePercentMode),
            key: "m"
        )
        refreshItem = refresh
        percentModeItem = percentMode
        menu.addItem(refresh)
        menu.addItem(percentMode)
        menu.addItem(.separator())
        menu.addItem(makeActionItem(title: "Cursor", action: #selector(handleSelectCursor), key: "1"))
        menu.addItem(makeActionItem(title: "Antigravity", action: #selector(handleSelectAntigravity), key: "2"))
        menu.addItem(makeActionItem(title: "GPT", action: #selector(handleSelectGPT), key: "3"))
        root.submenu = menu
        return root
    }

    private func makeActionItem(title: String, action: Selector, key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func handleQuit() { onQuit() }
    @objc private func handleRefresh() { onRefresh() }
    @objc private func handleTogglePercentMode() { onTogglePercentMode() }
    @objc private func handleSelectCursor() { onSelectVendor(.cursor) }
    @objc private func handleSelectAntigravity() { onSelectVendor(.antigravity) }
    @objc private func handleSelectGPT() { onSelectVendor(.gpt) }
}
