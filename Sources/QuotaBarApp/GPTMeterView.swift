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
    var mode: PercentDisplayMode = .used
    var windowIndex: Int? = nil
    var burnHistory: BurnHistoryData = BurnHistoryData()
    var recoveryWatches: Set<String> = []
    var onToggleRecoveryWatch: ((String) -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let info = GPTPanelMessage.info(for: display) {
                HoverEmptyCard(
                    symbol: info.symbol,
                    title: info.title,
                    message: info.message,
                    tint: info.tint
                )
            } else if case .ready(let snapshot) = display {
                let keys = GPTWindowKey.keys(for: snapshot.windows)
                let indices = displayedIndices(from: snapshot)
                ForEach(Array(indices.enumerated()), id: \.offset) { offset, idx in
                    let window = snapshot.windows[idx]
                    let poolKey = QuotaPoolID.gptWindow(keys[idx])
                    let pacing = QuotaPacing.duration(forGPTWindowCode: window.code).flatMap {
                        QuotaPacing.evaluate(usedPercent: window.usedPercent, now: now, resetAt: window.resetAt, duration: $0)
                    }
                    let burn = QuotaBurnAnalyzer.estimate(samples: burnHistory.samples[poolKey] ?? [], currentUsedPercent: window.usedPercent, resetAt: window.resetAt, now: now)
                    if offset > 0 {
                        Divider()
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        PoolHeaderBar(
                            code: window.code,
                            title: L10n.windowTitle(code: window.code, fallback: window.title),
                            tint: QuotaPercentStyle.color(usedPercent: window.usedPercent, mode: mode),
                            trailingText: L10n.providerName(snapshot.providerName)
                        )
                        GPTWindowRows(window: window, mode: mode, pacing: pacing, burn: burn, now: now)
                        if let reset = window.resetAt {
                            Text(L10n.format(.afterReset, ResetCountdown.text(now: now, resetAt: reset)))
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                PopoverFooter(
                    fetchedAt: snapshot.fetchedAt,
                    now: now,
                    stale: snapshot.stale,
                    recoveryWatch: footerRecoveryWatch(snapshot: snapshot, keys: keys, indices: indices)
                )
            }
        }
        .padding(14)
        .frame(width: 320, alignment: .leading)
    }

    private func displayedIndices(from snapshot: GPTSnapshot) -> [Int] {
        if let windowIndex, snapshot.windows.indices.contains(windowIndex) {
            return [windowIndex]
        }
        return Array(snapshot.windows.indices)
    }

    private func footerRecoveryWatch(snapshot: GPTSnapshot, keys: [String], indices: [Int]) -> (isWatching: Bool, onToggle: () -> Void)? {
        guard indices.count == 1, let idx = indices.first, let onToggleRecoveryWatch else { return nil }
        let window = snapshot.windows[idx]
        let exhausted = QuotaDepletion.gptResetAt(windowAt: idx, in: snapshot.windows, now: now) != nil
            || QuotaDepletion.isExhausted(usedPercent: window.usedPercent)
        guard exhausted else { return nil }
        let poolKey = QuotaPoolID.gptWindow(keys[idx])
        return (recoveryWatches.contains(poolKey), { onToggleRecoveryWatch(poolKey) })
    }
}
