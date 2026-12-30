import QuotaBarCore
import SwiftUI

/**
 * 模块：近 7 天 Tokens 趋势卡片
 * 职责：以可折叠紧凑卡片展示近 7 天总 Tokens 及每日柱状分布，并在悬停单日柱条时显示完整日期与用量。
 * 边界：仅负责趋势展示与展开状态，不聚合原始快照或写入持久化记录。
 */
struct DailyTrendCard: View {
    var buckets: [DailyTokenBucket]
    var language: AppLanguage
    @State private var isExpanded: Bool = false

    private var totalTokens: Int {
        buckets.reduce(0) { $0 + max(0, $1.tokens) }
    }

    private var maxTokens: Int {
        buckets.map { max(0, $0.tokens) }.max() ?? 0
    }

    var body: some View {
        let _ = language
        VStack(alignment: .leading, spacing: 8) {
            headerButton
            if isExpanded {
                expandedBody
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
    }

    private var headerButton: some View {
        Button {
            withAnimation(.easeOut(duration: 0.16)) {
                isExpanded.toggle()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 10)
                Text(L10n.text(.sevenDayTrend))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Text(TokenQuantity.format(totalTokens))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.primary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    @ViewBuilder
    private var expandedBody: some View {
        if buckets.isEmpty || maxTokens <= 0 {
            Text(L10n.text(.noTrendData))
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.top, 2)
        } else {
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(buckets.enumerated()), id: \.offset) { index, bucket in
                    dayColumn(bucket: bucket, isLatest: index == buckets.count - 1)
                }
            }
            .padding(.top, 2)
        }
    }

    private func dayColumn(bucket: DailyTokenBucket, isLatest: Bool) -> some View {
        let count = max(0, bucket.tokens)
        let ratio = maxTokens > 0 ? min(1, Double(count) / Double(maxTokens)) : 0
        let barHeight: CGFloat = 46
        return VStack(spacing: 4) {
            ZStack(alignment: .bottom) {
                Capsule()
                    .fill(Color.primary.opacity(0.06))
                    .frame(width: 12, height: barHeight)
                if count > 0 {
                    Capsule()
                        .fill(isLatest ? QuotaPalette.usedBlue : QuotaPalette.usedBlue.opacity(0.42))
                        .frame(width: 12, height: max(5, barHeight * ratio))
                }
            }
            Text(String(bucket.dayKey.suffix(5)))
                .font(.system(size: 10).monospacedDigit())
                .foregroundStyle(isLatest ? .primary : .tertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
        .hoverTooltip("\(bucket.dayKey)  \(TokenQuantity.format(count))")
    }
}
