import QuotaBarCore
import SwiftUI

/**
 * 模块：控制台百分比展示开关
 * 职责：在控制台顶部公共区提供 Cursor、Antigravity、GPT 共用的已用/剩余百分比切换控件。
 * 边界：不保存偏好，不请求用量；选中后交给 PercentModePreference 持久化与通知。
 */
struct ConsolePercentModeControl: View {
    var percentMode: PercentModePreference
    var language: AppLanguage

    var body: some View {
        let _ = language
        HStack(spacing: 10) {
            HStack(spacing: 5) {
                Image(systemName: "percent")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(L10n.text(.percentModeLabel))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 12)
            Picker(L10n.text(.percentModeLabel), selection: Binding(
                get: { percentMode.current },
                set: { percentMode.select($0) }
            )) {
                Text(L10n.text(.percentModeUsed)).tag(PercentDisplayMode.used)
                Text(L10n.text(.percentModeRemaining)).tag(PercentDisplayMode.remaining)
            }
            .pickerStyle(.segmented)
            .controlSize(.small)
            .labelsHidden()
            .focusEffectDisabled()
            .fixedSize()
        }
        .help(L10n.text(.percentModeHelp))
    }
}
