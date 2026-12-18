import AppKit
import QuotaBarCore
import SwiftUI

/**
 * 模块：控制台语言按钮
 * 职责：用与“刷新登录”相同的按钮显示当前语言，并在按钮下方展开选项。
 * 边界：不保存选择。选中后交给语言偏好写回。
 */
struct ConsoleLanguageMenu: View {
    var languages: LanguagePreference
    @State private var menu = LanguageMenuController()

    var body: some View {
        Button(action: present) {
            HStack(spacing: 5) {
                Text(languages.current.nativeName)
                Image(systemName: "chevron.down")
                    .imageScale(.small)
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
        .focusEffectDisabled()
        .fixedSize()
        .help(L10n.text(.languageHelp))
        .accessibilityLabel(L10n.text(.languageHelp))
        .background(LanguageAnchor { menu.attachAnchor($0) })
        .onDisappear { menu.close() }
    }

    private func present() {
        let list = LanguageChoiceList(language: languages.current) { item in
            languages.select(item)
            menu.close()
        }
        menu.toggle(host: NSHostingView(rootView: list))
    }
}

/// 只用来取得按钮在窗口中的位置，不参与点击。
private struct LanguageAnchor: NSViewRepresentable {
    var attach: (NSView) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = PassThroughView()
        attach(view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        attach(nsView)
    }
}

private final class PassThroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
