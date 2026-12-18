import AppKit
import QuotaBarCore
import SwiftUI

/**
 * 模块：用量悬窗的控制台入口
 * 职责：在更新状态同一行的右侧放设置图标，点击后打开控制台。
 * 边界：不读取用量，不决定悬窗的显示和隐藏。
 */
private struct OpenConsoleKey: EnvironmentKey {
    static let defaultValue: @MainActor () -> Void = {}
}

extension EnvironmentValues {
    var openConsole: @MainActor () -> Void {
        get { self[OpenConsoleKey.self] }
        set { self[OpenConsoleKey.self] = newValue }
    }
}

struct HoverConsoleButton: View {
    var body: some View {
        GearButton()
            .frame(width: 22, height: 16)
            .fixedSize()
    }
}

/// 没有更新时间的提示卡，把设置图标放在卡片右上角，避免在卡片下面再占一行。
struct HoverEmptyCard: View {
    var symbol: String
    var title: String
    var message: String
    var tint: Color

    var body: some View {
        EmptyStateCard(symbol: symbol, title: title, message: message, tint: tint)
            .overlay(alignment: .topTrailing) {
                HoverConsoleButton()
                    .padding(.top, 14)
                    .padding(.trailing, 12)
            }
    }
}

@MainActor
private struct GearButton: NSViewRepresentable {
    @Environment(\.openConsole) private var openConsole

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> ConsoleGearButton {
        let button = ConsoleGearButton()
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        let symbol = NSImage(systemSymbolName: "gearshape", accessibilityDescription: L10n.text(.openConsole))
        symbol?.isTemplate = true
        button.image = symbol?.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 12, weight: .medium))
        button.contentTintColor = .secondaryLabelColor
        applyCaption(button)
        button.target = context.coordinator
        button.action = #selector(Coordinator.press)
        context.coordinator.action = openConsole
        return button
    }

    func updateNSView(_ button: ConsoleGearButton, context: Context) {
        context.coordinator.action = openConsole
        button.contentTintColor = .secondaryLabelColor
        applyCaption(button)
    }

    private func applyCaption(_ button: ConsoleGearButton) {
        let caption = L10n.text(.openConsole)
        button.toolTip = caption
        button.setAccessibilityLabel(caption)
    }

    @MainActor
    final class Coordinator: NSObject {
        var action: () -> Void = {}

        @objc func press() {
            action()
        }
    }
}

private final class ConsoleGearButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
