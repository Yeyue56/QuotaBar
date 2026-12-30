import Foundation

/**
 * 模块：Antigravity 控制台摘要文案
 * 职责：把两个池的每周重置时间收成一条套餐周期。
 * 边界：不读取用量，不访问网络。Antigravity 没有订阅到期日，周期就是每周配额窗口。
 */
public struct AntigravityCycleEntry: Equatable, Sendable {
    public var code: String
    public var text: String

    public init(code: String, text: String) {
        self.code = code
        self.text = text
    }
}

public enum AntigravitySummaryCopy {
    /// 两个重置相差不足 1 小时时显示较早的一次。相差更大时分列 GM 与 CGM。
    public static func cycleText(now: Date, geminiReset: Date?, otherReset: Date?) -> String {
        if let entries = splitEntries(now: now, geminiReset: geminiReset, otherReset: otherReset) {
            return entries.map { "\($0.code) \($0.text)" }.joined(separator: " · ")
        }
        switch (geminiReset, otherReset) {
        case (nil, nil):
            return "—"
        case let (only?, nil), let (nil, only?):
            return resetLine(now: now, resetAt: only)
        case let (gemini?, other?):
            return resetLine(now: now, resetAt: min(gemini, other))
        }
    }

    /// 两个池的每周重置相差达到 1 小时及以上时拆成两项，便于摘要卡分两行完整展示而不省略。
    public static func splitEntries(now: Date, geminiReset: Date?, otherReset: Date?) -> [AntigravityCycleEntry]? {
        guard let geminiReset, let otherReset,
              abs(geminiReset.timeIntervalSince(otherReset)) >= 3600 else {
            return nil
        }
        return [
            AntigravityCycleEntry(code: "GM", text: ResetCountdown.text(now: now, resetAt: geminiReset)),
            AntigravityCycleEntry(code: "CGM", text: ResetCountdown.text(now: now, resetAt: otherReset)),
        ]
    }

    private static func resetLine(now: Date, resetAt: Date) -> String {
        L10n.format(.afterReset, ResetCountdown.text(now: now, resetAt: resetAt))
    }
}
