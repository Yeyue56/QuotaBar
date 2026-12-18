import Foundation

/**
 * 模块：Antigravity 控制台摘要文案
 * 职责：把两个池的每周重置时间收成一条套餐周期。
 * 边界：不读取用量，不访问网络。Antigravity 没有订阅到期日，周期就是每周配额窗口。
 */
public enum AntigravitySummaryCopy {
    /// 两个重置相差不足 1 小时时显示较早的一次。相差更大时分列 GM 与 CGM。
    public static func cycleText(now: Date, geminiReset: Date?, otherReset: Date?) -> String {
        switch (geminiReset, otherReset) {
        case (nil, nil):
            return "—"
        case let (only?, nil), let (nil, only?):
            return resetLine(now: now, resetAt: only)
        case let (gemini?, other?):
            if abs(gemini.timeIntervalSince(other)) < 3600 {
                return resetLine(now: now, resetAt: min(gemini, other))
            }
            let geminiText = ResetCountdown.text(now: now, resetAt: gemini)
            let otherText = ResetCountdown.text(now: now, resetAt: other)
            return "GM \(geminiText) · CGM \(otherText)"
        }
    }

    private static func resetLine(now: Date, resetAt: Date) -> String {
        L10n.format(.afterReset, ResetCountdown.text(now: now, resetAt: resetAt))
    }
}
