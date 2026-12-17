import QuotaBarCore
import SwiftUI

/**
 * 模块：GPT 菜单栏悬浮窗
 * 职责：预览当前供应商的用量窗口，或说明为什么还没有余量。
 * 边界：不读取登录，不发起请求。
 */
struct GPTMeterView: View {
    var display: GPTDisplay
    var now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let info = GPTPanelMessage.info(for: display) {
                EmptyStateCard(
                    symbol: info.symbol,
                    title: info.title,
                    message: info.message,
                    tint: info.tint
                )
            } else if case .ready(let snapshot) = display {
                ForEach(Array(snapshot.windows.enumerated()), id: \.offset) { _, window in
                    VStack(alignment: .leading, spacing: 6) {
                        PoolHeaderBar(
                            code: window.code,
                            title: window.title,
                            tint: QuotaTheme.usedColor(percent: window.usedPercent),
                            trailingText: snapshot.providerName
                        )
                        GPTWindowRows(window: window)
                        if let reset = window.resetAt {
                            Text(ResetCountdown.text(now: now, resetAt: reset) + "后重置")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 320, alignment: .leading)
    }
}
