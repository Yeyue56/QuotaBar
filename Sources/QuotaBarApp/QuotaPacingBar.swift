import AppKit
import QuotaBarCore
import SwiftUI

/**
 * 模块：配额节奏进度条与速率说明
 * 职责：在标准渐变进度条上叠加窗口期望消耗刻度线，并在下方展示节奏分级与近期消耗速率/耗尽预测。
 * 边界：纯展示视图，不采样或写入历史记录，也不执行网络请求。
 */
struct QuotaPacingBar: View {
    var fraction: Double
    var gradient: LinearGradient
    var height: CGFloat = 7
    var pacing: QuotaPacingInfo? = nil
    var mode: PercentDisplayMode = .used

    var body: some View {
        QuotaMeterBar(fraction: fraction, gradient: gradient, height: height)
            .overlay {
                if let pacing {
                    pacingMarker(for: pacing)
                }
            }
            .hoverTooltip(pacing.map { QuotaPacing.tooltipText($0, mode: mode) }, verticalExpansion: 5)
    }

    private func pacingMarker(for pacing: QuotaPacingInfo) -> some View {
        GeometryReader { proxy in
            let marker = QuotaPacing.markerFraction(
                timeElapsedFraction: pacing.timeElapsedFraction,
                mode: mode
            )
            let width = proxy.size.width
            let inset = min(2.5, width / 2)
            let x = min(max(width * marker, inset), max(inset, width - inset))
            ZStack {
                Capsule()
                    .fill(Color(nsColor: .windowBackgroundColor).opacity(0.8))
                    .frame(width: 3.5, height: height + 6)
                Capsule()
                    .fill(Color.primary.opacity(0.65))
                    .frame(width: 1.5, height: height + 4)
            }
            .position(x: x, y: proxy.size.height / 2)
            .allowsHitTesting(false)
        }
    }
}

/// 节奏状态与近期速率/触顶预测单行说明；两者均无有效数据时不占位。
struct QuotaPacingCaption: View {
    var pacing: QuotaPacingInfo?
    var burn: BurnEstimate?
    var mode: PercentDisplayMode = .used
    var now: Date = Date()

    var body: some View {
        let trailing = trailingInfo
        if pacing != nil || trailing != nil {
            HStack(alignment: .center, spacing: 6) {
                if let pacing {
                    HStack(spacing: 5) {
                        paceBadge(for: pacing.status)
                        Text(QuotaPacing.referenceText(pacing, mode: mode))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .hoverTooltip(QuotaPacing.tooltipText(pacing, mode: mode))
                }
                Spacer(minLength: 4)
                if let trailing {
                    Text(trailing.text)
                        .foregroundStyle(trailing.isWarning ? QuotaPalette.warningAmber : .secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .font(.caption2.monospacedDigit())
        }
    }

    private func paceBadge(for status: PaceStatus) -> some View {
        let style = paceStyle(for: status)
        return Text(style.label)
            .fontWeight(.medium)
            .foregroundStyle(style.foreground)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(
                Capsule()
                    .fill(style.background)
            )
    }

    private func paceStyle(for status: PaceStatus) -> (label: String, foreground: Color, background: Color) {
        switch status {
        case .ahead:
            return (L10n.text(.paceAhead), QuotaPalette.warningAmber, QuotaPalette.warningAmber.opacity(0.13))
        case .onTrack:
            return (L10n.text(.paceOnTrack), .secondary, Color.primary.opacity(0.06))
        case .comfortable:
            return (L10n.text(.paceComfortable), QuotaPalette.remainingGreen, QuotaPalette.remainingGreen.opacity(0.13))
        }
    }

    private var trailingInfo: (text: String, isWarning: Bool)? {
        guard let burn else { return nil }
        if let eta = burn.estimatedTimeToFull, eta.isFinite, eta > 0 {
            if burn.willSurviveReset == true {
                return (L10n.text(.burnRateSafe), false)
            }
            if let countdown = CompactCountdown.text(now: now, resetAt: now.addingTimeInterval(eta)) {
                return (L10n.format(.burnRateETA, countdown), true)
            }
        }
        if let tokens = burn.recentTokensDelta, tokens > 0 {
            return (L10n.format(.lastHourDelta, TokenQuantity.format(tokens)), false)
        }
        if let percent = burn.recentPercentDelta, percent.isFinite, percent >= 0.5 {
            return (L10n.format(.lastHourDelta, PercentText.format(percent)), false)
        }
        return nil
    }
}
