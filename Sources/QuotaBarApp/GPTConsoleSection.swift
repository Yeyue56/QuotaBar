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
    var refresh: () -> Void

    var body: some View {
        if let info = GPTPanelMessage.info(for: display) {
            EmptyStateCard(
                symbol: info.symbol,
                title: info.title,
                message: info.message,
                tint: info.tint,
                actionTitle: "重新检测",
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
            SummaryMetricTile(label: "供应商", value: snapshot.providerName)
            SummaryMetricTile(label: "Credits", value: snapshot.creditsText ?? "—")
            SummaryMetricTile(
                label: "状态",
                value: snapshot.stale ? "数据已过期" : "已更新"
            )
        }
        ForEach(Array(snapshot.windows.enumerated()), id: \.offset) { _, window in
            QuotaCard {
                PoolHeaderBar(
                    code: window.code,
                    title: window.title,
                    tint: QuotaTheme.usedColor(percent: window.usedPercent),
                    trailingText: window.resetAt.map { ResetCountdown.text(now: now, resetAt: $0) + "后重置" }
                )
                GPTWindowRows(window: window)
            }
        }
    }
}

struct GPTWindowRows: View {
    var window: GPTWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let used = window.usedPercent {
                QuotaMeterBar(
                    fraction: min(1, max(0, used / 100)),
                    gradient: QuotaTheme.usedGradient(percent: used)
                )
            }
            HStack {
                Text("已用 \(window.usedText ?? "—")")
                Spacer()
                Text("剩余 \(window.remainingText ?? "—")")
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
            if snapshot.notice != nil {
                return (.stale, snapshot.providerName)
            }
            if snapshot.stale {
                return (.stale, "数据已过期 · \(sync)")
            }
            return (.online, "\(snapshot.providerName) · \(sync)")
        case .signedOut, .loginExpired:
            return (.offline, "未登录")
        case .unavailable:
            return (.stale, "暂时不可用")
        }
    }
}

enum GPTPanelMessage {
    static func info(for display: GPTDisplay) -> PanelMessageInfo? {
        switch display {
        case .signedOut:
            return card("person.crop.circle.badge.questionmark", "未检测到 GPT 登录", display, .secondary)
        case .loginExpired:
            return card("key.slash", "登录或密钥已失效", display, Color(red: 0.95, green: 0.35, blue: 0.35))
        case .unavailable:
            return card("wifi.exclamationmark", "用量暂时无法更新", display, Color(red: 0.96, green: 0.64, blue: 0.16))
        case .ready(let snapshot) where snapshot.notice != nil:
            return card("questionmark.circle", "还不能显示余量", display, Color(red: 0.96, green: 0.64, blue: 0.16))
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
