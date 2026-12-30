import QuotaBarCore
import SwiftUI

/**
 * 模块：控制台卡片状态栏开关头
 * 职责：在每张用量卡片顶部组合标准标题栏与右上角原生 macOS 迷你滑动开关，控制该项是否在状态栏显示。
 * 边界：仅用于控制台卡片，不改变悬浮窗标题栏，不直接操作 UserDefaults。
 */
struct CardVisibilityHeader: View {
    var code: String
    var title: String
    var tint: Color
    var trailingText: String? = nil
    var isShownInMenuBar: Bool
    var onToggle: (Bool) -> Void
    var isRecoveryWatching: Bool? = nil
    var onToggleRecoveryWatch: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 8) {
            PoolHeaderBar(
                code: code,
                title: title,
                tint: tint,
                trailingText: trailingText
            )
            if let isRecoveryWatching, let onToggleRecoveryWatch {
                RecoveryBellButton(isWatching: isRecoveryWatching, onToggle: onToggleRecoveryWatch)
            }
            Toggle("", isOn: Binding(get: { isShownInMenuBar }, set: { onToggle($0) }))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
                .focusEffectDisabled()
                .fixedSize()
                .help(isShownInMenuBar ? L10n.text(.menuBarShownHelp) : L10n.text(.menuBarHiddenHelp))
                .accessibilityLabel(L10n.format(.menuBarToggleLabel, title))
        }
    }
}
