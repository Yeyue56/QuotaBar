import QuotaBarCore
import SwiftUI

/**
 * 模块：额度恢复关注按钮
 * 职责：在单池卡片头部提供紧凑的铃铛切换按钮，用于订阅或取消该池额度重置后的单次回血提醒。
 * 边界：纯交互控件，不持久化订阅集合，也不直接发送系统通知。
 */
struct RecoveryBellButton: View {
    var isWatching: Bool
    var onToggle: () -> Void

    private var helpText: String {
        isWatching ? L10n.text(.watchingRecoveryHelp) : L10n.text(.watchRecoveryHelp)
    }

    var body: some View {
        Button(action: onToggle) {
            Image(systemName: isWatching ? "bell.badge.fill" : "bell")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(isWatching ? QuotaPalette.warningAmber : .secondary)
                .frame(width: 20, height: 20)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(isWatching ? QuotaPalette.warningAmber.opacity(0.14) : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .help(helpText)
        .accessibilityLabel(helpText)
    }
}
