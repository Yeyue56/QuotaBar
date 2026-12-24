import Foundation

/**
 * 模块：状态栏耗尽自适应倒计时
 * 职责：在主额度或更长周期配额耗尽（已用 >= 99.5% 或剩余 <= 0.5%）时，计算最准确的恢复刷新时刻并格式化为紧凑倒计时。
 * 边界：只服务状态栏紧凑文案与无障碍读数，不改变悬浮窗与控制台内的完整百分比与窗口明细，不访问网络或 UI。
 */
public enum CompactCountdown {
    /// 超过刷新时刻 60 秒后仍未拿到新快照时视为过期缓存，回退百分比，避免长时间卡在 `0m`。
    public static let expiredGraceSeconds: TimeInterval = 60

    /// 按剩余时长自适应格式化为 `*d*h`、`*d`、`*h*m`、`*h` 或 `*m`。
    public static func text(now: Date, resetAt: Date?) -> String? {
        guard let resetAt else { return nil }
        let remaining = resetAt.timeIntervalSince(now)
        if remaining <= 0 {
            return now.timeIntervalSince(resetAt) <= expiredGraceSeconds ? "0m" : nil
        }
        let minutesTotal = max(1, Int((remaining / 60).rounded(.up)))
        if minutesTotal < 60 {
            return "\(minutesTotal)m"
        }
        if minutesTotal < 24 * 60 {
            let hours = minutesTotal / 60
            let minutes = minutesTotal % 60
            return minutes == 0 ? "\(hours)h" : "\(hours)h\(minutes)m"
        }
        let hoursTotal = max(Int(remaining / 3600), minutesTotal / 60)
        let days = hoursTotal / 24
        let hours = hoursTotal % 24
        return hours == 0 ? "\(days)d" : "\(days)d\(hours)h"
    }
}

public enum QuotaDepletion {
    public static let usedThreshold: Double = 99.5
    public static let remainingFractionThreshold: Double = 0.005
    private static let epsilon: Double = 1e-9
    private static let fiveHourSeconds: TimeInterval = 5 * 3600

    public static func isExhausted(usedPercent: Double?) -> Bool {
        guard let usedPercent, usedPercent.isFinite else { return false }
        return usedPercent >= usedThreshold - epsilon
    }

    public static func isExhausted(remainingFraction: Double?) -> Bool {
        guard let remainingFraction, remainingFraction.isFinite, (0...1).contains(remainingFraction) else {
            return false
        }
        return remainingFraction <= remainingFractionThreshold + epsilon
    }

    /// Cursor CM / OM：池耗尽时显示套餐周期刷新时间。
    public static func cursorResetAt(pool: ModelPool, periodEnd: Date?) -> Date? {
        guard isExhausted(usedPercent: pool.percent) else { return nil }
        return periodEnd
    }

    /// Cursor Grok Bot：有额度且耗尽时显示自身重置时间。
    public static func grokResetAt(usage: GrokBotUsage) -> Date? {
        guard usage.allowance != .notIncluded, isExhausted(usedPercent: usage.percent) else { return nil }
        return usage.resetAt
    }

    /// Antigravity 池：周配额耗尽优先阻塞 5 小时；仅 5 小时耗尽时在有效刷新时间中取最快的一次。
    public static func antigravityResetAt(pool: AntigravityPool, now: Date) -> Date? {
        let weeklyExhausted = isExhausted(remainingFraction: pool.weekly?.remainingFraction)
        if weeklyExhausted {
            return pool.weekly?.resetAt
        }
        let fiveHourExhausted: Bool
        if let fraction = pool.fiveHour?.remainingFraction, fraction.isFinite, (0...1).contains(fraction) {
            fiveHourExhausted = isExhausted(remainingFraction: fraction)
        } else {
            fiveHourExhausted = isExhausted(usedPercent: pool.usedPercent)
        }
        guard fiveHourExhausted else { return nil }
        return soonestReset(
            primary: pool.fiveHour?.resetAt,
            parentCandidates: [pool.weekly?.resetAt].compactMap { $0 },
            maxParentFallbackWindow: fiveHourSeconds,
            now: now
        )
    }

    /// GPT 窗口：支持 5H < DAY < WK 层级约束；若存在重复同级扩展限额，则各窗口独立判断避免误串。
    public static func gptResetAt(windowAt index: Int, in windows: [GPTWindow], now: Date) -> Date? {
        guard windows.indices.contains(index) else { return nil }
        let target = windows[index]
        guard let targetRank = windowRank(code: target.code), hasUniqueRanks(windows) else {
            return isExhausted(usedPercent: target.usedPercent) ? target.resetAt : nil
        }

        let longerWindows = windows.filter { ($0.code != target.code) && (windowRank(code: $0.code) ?? 0) > targetRank }
        let exhaustedLonger = longerWindows
            .filter { isExhausted(usedPercent: $0.usedPercent) }
            .sorted { (windowRank(code: $0.code) ?? 0) > (windowRank(code: $1.code) ?? 0) }
        if let blockingParent = exhaustedLonger.first {
            return blockingParent.resetAt
        }

        guard isExhausted(usedPercent: target.usedPercent) else { return nil }
        let maxFallback: TimeInterval = targetRank == 1 ? fiveHourSeconds : 24 * 3600
        return soonestReset(
            primary: target.resetAt,
            parentCandidates: longerWindows.compactMap(\.resetAt),
            maxParentFallbackWindow: maxFallback,
            now: now
        )
    }

    private static func soonestReset(
        primary: Date?,
        parentCandidates: [Date],
        maxParentFallbackWindow: TimeInterval,
        now: Date
    ) -> Date? {
        let futureParents = parentCandidates.filter { $0 > now }
        if let primary {
            if primary > now {
                return ([primary] + futureParents).min()
            }
            if now.timeIntervalSince(primary) <= CompactCountdown.expiredGraceSeconds {
                return primary
            }
        }
        // 主窗口缺失刷新时间时，仅当父窗口刷新就在主窗口周期以内才借用，避免用多天周期误导用户。
        return futureParents
            .filter { $0.timeIntervalSince(now) <= maxParentFallbackWindow }
            .min()
    }

    private static func windowRank(code: String) -> Int? {
        switch code {
        case "5H": return 1
        case "DAY": return 2
        case "WK": return 3
        default: return nil
        }
    }

    private static func hasUniqueRanks(_ windows: [GPTWindow]) -> Bool {
        let ranks = windows.compactMap { windowRank(code: $0.code) }
        return ranks.count == Set(ranks).count
    }
}

public enum AdaptiveMenuValue {
    /// 若耗尽且有可展示的刷新倒计时，替换状态栏下行文本与无障碍说明；否则保持原标签。
    public static func applying(
        resetAt: Date?,
        now: Date,
        itemName: String,
        fallback: StatusItemLabel
    ) -> StatusItemLabel {
        guard let countdown = CompactCountdown.text(now: now, resetAt: resetAt) else {
            return fallback
        }
        return StatusItemLabel(
            abbreviation: fallback.abbreviation,
            percentText: countdown,
            accessibilityText: "\(itemName) \(L10n.format(.afterReset, countdown))"
        )
    }
}
