import QuotaBarCore
import SwiftUI

/**
 * 模块：控制台底栏
 * 职责：在控制台底部固定展示悬停提示与当前应用版本号，悬停版本号时显示完整构建号。
 * 边界：不硬编码版本号，不触发刷新或导航。
 */
struct ConsoleFooterBar: View {
    var version: AppVersion?
    var language: AppLanguage

    var body: some View {
        let _ = language
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(L10n.text(.hoverHint))
                .font(.caption2)
                .foregroundStyle(.secondary.opacity(0.85))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 8)
            if let version {
                Text(version.badgeText)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .help(version.detailText)
                    .accessibilityLabel(version.detailText)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}
