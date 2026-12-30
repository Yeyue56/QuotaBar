import QuotaBarCore
import SwiftUI

/**
 * 模块：Antigravity 套餐周期摘要卡
 * 职责：当 GM 与 CGM 每周重置相差超过 1 小时时，在摘要卡内分两行对齐显示两者倒计时，避免窄宽下被截断省略。
 * 边界：纯展示视图，外观与 SummaryMetricTile 保持一致，不计算重置逻辑。
 */
struct AntigravityCycleTile: View {
    var now: Date
    var geminiReset: Date?
    var otherReset: Date?

    var body: some View {
        let fullText = AntigravitySummaryCopy.cycleText(now: now, geminiReset: geminiReset, otherReset: otherReset)
        if let entries = AntigravitySummaryCopy.splitEntries(now: now, geminiReset: geminiReset, otherReset: otherReset) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.text(.planCycle))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(entries, id: \.code) { entry in
                        HStack(spacing: 4) {
                            Text(entry.code)
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 28, alignment: .leading)
                            Text(entry.text)
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.75)
            )
            .hoverTooltip(fullText)
        } else {
            SummaryMetricTile(label: L10n.text(.planCycle), value: fullText)
        }
    }
}
