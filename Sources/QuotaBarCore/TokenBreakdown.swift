import Foundation

/**
 * 模块：Token 明细与按日聚合
 * 职责：提供 TokenBreakdown、DailyTokenBucket 模型、7 天按日合并及 Token 明细格式化。
 * 边界：纯数据与格式化逻辑，不访问磁盘或网络，不依赖本地化键值表。
 */

public struct TokenBreakdown: Equatable, Sendable, Codable {
    public var inputTokens: Int
    public var outputTokens: Int
    public var cacheWriteTokens: Int
    public var cacheReadTokens: Int

    public init(
        inputTokens: Int = 0,
        outputTokens: Int = 0,
        cacheWriteTokens: Int = 0,
        cacheReadTokens: Int = 0
    ) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cacheWriteTokens = cacheWriteTokens
        self.cacheReadTokens = cacheReadTokens
    }

    public var totalTokens: Int {
        inputTokens + outputTokens + cacheWriteTokens + cacheReadTokens
    }

    /// 缓存命中率，范围 0...1。输入与缓存读取均为 0 时返回 nil。
    public var cacheHitRate: Double? {
        let denominator = inputTokens + cacheReadTokens
        guard denominator > 0 else { return nil }
        return min(1, max(0, Double(cacheReadTokens) / Double(denominator)))
    }

    public var isEmpty: Bool {
        totalTokens == 0
    }

    public static let zero = TokenBreakdown(
        inputTokens: 0,
        outputTokens: 0,
        cacheWriteTokens: 0,
        cacheReadTokens: 0
    )

    public static func + (lhs: TokenBreakdown, rhs: TokenBreakdown) -> TokenBreakdown {
        TokenBreakdown(
            inputTokens: lhs.inputTokens + rhs.inputTokens,
            outputTokens: lhs.outputTokens + rhs.outputTokens,
            cacheWriteTokens: lhs.cacheWriteTokens + rhs.cacheWriteTokens,
            cacheReadTokens: lhs.cacheReadTokens + rhs.cacheReadTokens
        )
    }
}

public struct DailyTokenBucket: Equatable, Sendable, Codable {
    /// 本地日历日期键，格式为 yyyy-MM-dd。
    public var dayKey: String
    public var tokens: Int

    public init(dayKey: String, tokens: Int) {
        self.dayKey = dayKey
        self.tokens = tokens
    }
}

public enum DailyBucketMerge {
    /// 合并两组按日桶并按 dayKey 升序排列，最多保留最近的 maxDays 天。
    public static func merge(
        _ lhs: [DailyTokenBucket],
        _ rhs: [DailyTokenBucket],
        maxDays: Int = 7
    ) -> [DailyTokenBucket] {
        guard maxDays > 0 else { return [] }
        var totals: [String: Int] = [:]
        for bucket in lhs where !bucket.dayKey.isEmpty {
            totals[bucket.dayKey, default: 0] += bucket.tokens
        }
        for bucket in rhs where !bucket.dayKey.isEmpty {
            totals[bucket.dayKey, default: 0] += bucket.tokens
        }
        let sorted = totals
            .map { DailyTokenBucket(dayKey: $0.key, tokens: $0.value) }
            .sorted { $0.dayKey < $1.dayKey }
        if sorted.count <= maxDays {
            return sorted
        }
        return Array(sorted.suffix(maxDays))
    }

    /// 把时间戳按指定日历的时区格式化为公历 yyyy-MM-dd 键。
    public static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let comps = gregorian.dateComponents([.year, .month, .day], from: date)
        let year = comps.year ?? 0
        let month = comps.month ?? 0
        let day = comps.day ?? 0
        return String(format: "%04d-%02d-%02d", year, month, day)
    }
}

public enum TokenBreakdownFormatter {
    /// 返回格式化后的明细各段，供调用方按需本地化拼接。
    public static func summaryParts(
        _ breakdown: TokenBreakdown
    ) -> (input: String, output: String, cacheRead: String, hitRatePercent: String?) {
        (
            input: TokenQuantity.format(breakdown.inputTokens),
            output: TokenQuantity.format(breakdown.outputTokens),
            cacheRead: TokenQuantity.format(breakdown.cacheReadTokens),
            hitRatePercent: breakdown.cacheHitRate.map { PercentText.format($0 * 100) }
        )
    }

    public static func summaryText(_ breakdown: TokenBreakdown) -> String {
        let parts = summaryParts(breakdown)
        return "in \(parts.input) · out \(parts.output) · cache \(parts.cacheRead)"
    }
}
