import AppKit
import QuotaBarCore
import SwiftUI

/**
 * 模块：模型分布区块视图
 * 职责：展示模型用量分布标题、可选的本期/今日胶囊切换器、模型计数及按行排布的模型分布列表。
 * 边界：仅管理本期/今日局部切换状态，单行渲染交给 ModelDistributionRowView，不计算原始 Token 汇总。
 */
struct ModelDistributionSection: View {
    var title: String
    var periodRows: [ModelDistributionRow]
    var todayRows: [ModelDistributionRow]
    var emptyPeriodText: String
    var allowTodayToggle: Bool = true
    @State private var scope: ModelDistributionScope = .period

    private var activeScope: ModelDistributionScope {
        allowTodayToggle ? scope : .period
    }

    private var activeRows: [ModelDistributionRow] {
        activeScope == .today ? todayRows : periodRows
    }

    /// “100.0%” 在当前正文字号下约 45pt，按字体动态测宽避免百分号换行。
    private var modelPercentWidth: CGFloat {
        let font = NSFont.preferredFont(forTextStyle: .callout)
        let digits = NSFont.monospacedDigitSystemFont(ofSize: font.pointSize, weight: .regular)
        let width = ("100.0%" as NSString).size(withAttributes: [.font: digits]).width
        return ceil(width) + 2
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if allowTodayToggle || !activeRows.isEmpty {
                headerBar
            }
            if activeRows.isEmpty {
                Text(activeScope == .today ? L10n.text(.noTodayModelUsage) : emptyPeriodText)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            } else {
                ForEach(Array(activeRows.enumerated()), id: \.offset) { index, row in
                    ModelDistributionRowView(
                        row: row,
                        barColor: QuotaTheme.modelColor(at: index),
                        percentWidth: modelPercentWidth
                    )
                }
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if allowTodayToggle {
                scopeToggle
            }
            Spacer(minLength: 4)
            if !activeRows.isEmpty {
                Text(L10n.format(.modelCount, activeRows.count))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
    }

    private var scopeToggle: some View {
        HStack(spacing: 1) {
            scopeButton(.period, title: L10n.text(.scopePeriod))
            scopeButton(.today, title: L10n.text(.scopeToday))
        }
        .padding(2)
        .background(
            Capsule()
                .fill(Color.primary.opacity(0.06))
        )
        .overlay(
            Capsule()
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
    }

    private func scopeButton(_ target: ModelDistributionScope, title: String) -> some View {
        let isSelected = activeScope == target
        return Button {
            withAnimation(.easeOut(duration: 0.14)) {
                scope = target
            }
        } label: {
            Text(title)
                .font(.caption2.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? .primary : .secondary)
                .lineLimit(1)
                .padding(.horizontal, 7)
                .padding(.vertical, 1.5)
                .background(
                    Capsule()
                        .fill(isSelected ? Color(nsColor: .controlBackgroundColor).opacity(0.88) : .clear)
                )
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }
}
