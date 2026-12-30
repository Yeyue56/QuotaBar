import QuotaBarCore
import SwiftUI

/**
 * 模块：模型分布单行视图
 * 职责：渲染单个模型的色点、省略名称、占比条、百分比与用量数字，并在具备 Token 构成明细时提供悬停提示。
 * 边界：纯展示行视图，不管理本期/今日切换状态，不计算汇总比例。
 */
struct ModelDistributionRowView: View {
    var row: ModelDistributionRow
    var barColor: Color
    var percentWidth: CGFloat

    var body: some View {
        let tooltip = row.breakdownDetailText.map { "\(row.name)\n\($0)" }
        HStack(spacing: 7) {
            Circle()
                .fill(barColor)
                .frame(width: 6, height: 6)
            ModelNameLabel(name: row.name)
            HStack(spacing: 7) {
                if tooltip != nil {
                    Image(systemName: "info.circle")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.tertiary)
                }
                if row.showsBar {
                    QuotaMeterBar(
                        fraction: row.fraction,
                        gradient: LinearGradient(
                            colors: [barColor.opacity(0.85), barColor],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        height: 6
                    )
                } else {
                    Spacer(minLength: 4)
                }
                Text(row.showsBar ? row.percentText : "—")
                    .lineLimit(1)
                    .frame(width: percentWidth, alignment: .trailing)
                    .foregroundStyle(.secondary)
                Text(row.amountText)
                    .lineLimit(1)
                    .frame(width: 54, alignment: .trailing)
            }
            .hoverTooltip(tooltip)
        }
        .font(.callout.monospacedDigit())
    }
}
