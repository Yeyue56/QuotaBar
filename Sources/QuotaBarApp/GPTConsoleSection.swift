import QuotaBarCore
import SwiftUI

/**
 * 模块：GPT 控制台
 * 职责：展示当前供应商的余量、用量，或尚未打开用量查询时的说明。
 * 边界：不读取登录，不发起请求。刷新由外层按钮触发。
 */
struct GPTConsoleSection: View {
    var display: GPTDisplay
    var isRefreshing: Bool
    var now: Date
    var mode: PercentDisplayMode = .used
    var visibility: MenuBarVisibilityPreference
    var refresh: () -> Void

    var body: some View {
        if let info = GPTPanelMessage.info(for: display) {
            EmptyStateCard(
                symbol: info.symbol,
                title: info.title,
                message: info.message,
                tint: info.tint,
                actionTitle: L10n.text(.recheck),
                isBusy: isRefreshing,
                action: refresh
            )
        } else if case .ready(let snapshot) = display {
            ready(snapshot)
        }
    }

    @ViewBuilder
    private func ready(_ snapshot: GPTSnapshot) -> some View {
        HStack(spacing: 8) {
            SummaryMetricTile(label: L10n.text(.provider), value: L10n.providerName(snapshot.providerName))
            SummaryMetricTile(label: L10n.text(.credits), value: snapshot.creditsText ?? "—")
            SummaryMetricTile(
                label: L10n.text(.status),
                value: snapshot.stale ? L10n.text(.stale) : L10n.text(.updated)
            )
        }
        let keys = GPTWindowKey.keys(for: snapshot.windows)
        ForEach(Array(snapshot.windows.enumerated()), id: \.offset) { index, window in
            let key = keys[index]
            QuotaCard {
                CardVisibilityHeader(
                    code: window.code,
                    title: L10n.windowTitle(code: window.code, fallback: window.title),
                    tint: QuotaPercentStyle.color(usedPercent: window.usedPercent, mode: mode),
                    trailingText: window.resetAt.map { L10n.format(.afterReset, ResetCountdown.text(now: now, resetAt: $0)) },
                    isShownInMenuBar: visibility.isVisible(key),
                    onToggle: { visibility.setVisible($0, for: key) }
                )
                GPTWindowRows(window: window, mode: mode)
            }
        }
    }
}

struct GPTWindowRows: View {
    var window: GPTWindow
    var mode: PercentDisplayMode = .used

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let fraction = QuotaPercent.fraction(usedPercent: window.usedPercent, mode: mode) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(QuotaPercent.format(usedPercent: window.usedPercent, mode: mode))
                        .font(.system(size: 20, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(QuotaPercentStyle.color(usedPercent: window.usedPercent, mode: mode))
                    Text(QuotaPercent.quotaCaption(mode: mode))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                QuotaMeterBar(
                    fraction: fraction,
                    gradient: QuotaPercentStyle.gradient(usedPercent: window.usedPercent, mode: mode)
                )
            }
            HStack {
                if window.usedPercent != nil, mode == .remaining {
                    Text(L10n.format(.remainingValue, window.remainingText ?? "—"))
                        .fontWeight(.medium)
                        .foregroundStyle(.primary.opacity(0.82))
                    Spacer()
                    Text(L10n.format(.usedValue, window.usedText ?? "—"))
                } else if window.usedPercent != nil {
                    Text(L10n.format(.usedValue, window.usedText ?? "—"))
                        .fontWeight(.medium)
                        .foregroundStyle(.primary.opacity(0.82))
                    Spacer()
                    Text(L10n.format(.remainingValue, window.remainingText ?? "—"))
                } else {
                    Text(L10n.format(.usedValue, window.usedText ?? "—"))
                    Spacer()
                    Text(L10n.format(.remainingValue, window.remainingText ?? "—"))
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }
}

enum GPTConsoleStatus {
    static func text(display: GPTDisplay, now: Date) -> (ConnectionPill.Tone, String) {
        switch display {
        case .ready(let snapshot):
            let sync = QuotaTheme.syncTimeText(fetchedAt: snapshot.fetchedAt, now: now)
            let name = L10n.providerName(snapshot.providerName)
            if snapshot.notice != nil {
                return (.stale, name)
            }
            if snapshot.stale {
                return (.stale, L10n.format(.staleWithTime, sync))
            }
            return (.online, L10n.format(.joined, name, sync))
        case .signedOut, .loginExpired:
            return (.offline, L10n.text(.signedOut))
        case .unavailable:
            return (.stale, L10n.text(.temporarilyUnavailable))
        }
    }
}

enum GPTPanelMessage {
    static func info(for display: GPTDisplay) -> PanelMessageInfo? {
        switch display {
        case .signedOut:
            return card("person.crop.circle.badge.questionmark", L10n.text(.gptSignedOutTitle), display, .secondary)
        case .loginExpired:
            return card("key.slash", L10n.text(.gptRejectedTitle), display, QuotaPalette.offlineDot)
        case .unavailable:
            return card("wifi.exclamationmark", L10n.text(.usageUnavailableTitle), display, QuotaPalette.staleDot)
        case .ready(let snapshot) where snapshot.notice != nil:
            return card("questionmark.circle", L10n.text(.gptCannotShowTitle), display, QuotaPalette.staleDot)
        case .ready:
            return nil
        }
    }

    private static func card(_ symbol: String, _ title: String, _ display: GPTDisplay, _ tint: Color) -> PanelMessageInfo {
        PanelMessageInfo(
            symbol: symbol,
            title: title,
            message: GPTCopy.message(for: display) ?? title,
            tint: tint
        )
    }
}
