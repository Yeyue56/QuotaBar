import Foundation

/**
 * 模块：Antigravity 配额归类
 * 职责：把响应里的窗口和模型收成 GM、CGM 两池。
 * 边界：不读登录，不访问网络。名称规则优先于接口分组。
 */

public struct RawQuotaBucket: Equatable, Sendable {
    public var duration: TimeInterval?
    public var windowName: String?
    public var resetAt: Date?
    public var remainingFraction: Double?
    public var usedPercent: Double?
    public var remainingAmount: String?
    public var modelKeys: [String]
    /// 汇总接口的池标识，例如 `gemini-5h`、`3p-weekly`。不是模型名。
    public var bucketID: String?
    /// 所在分组的名称，例如 “Gemini Models”。桶自己的窗口名不能拿来当分组。
    public var groupName: String?

    public init(
        duration: TimeInterval?,
        windowName: String?,
        resetAt: Date?,
        remainingFraction: Double?,
        usedPercent: Double?,
        remainingAmount: String?,
        modelKeys: [String],
        bucketID: String? = nil,
        groupName: String? = nil
    ) {
        self.duration = duration
        self.windowName = windowName
        self.resetAt = resetAt
        self.remainingFraction = remainingFraction
        self.usedPercent = usedPercent
        self.remainingAmount = remainingAmount
        self.modelKeys = modelKeys
        self.bucketID = bucketID
        self.groupName = groupName
    }
}

public struct RawModelUsage: Equatable, Sendable {
    public var key: String
    public var name: String
    public var usage: Int?

    public init(key: String, name: String, usage: Int?) {
        self.key = key
        self.name = name
        self.usage = usage
    }
}

public struct AntigravityModel: Equatable, Sendable, Codable {
    public var name: String
    public var usage: Int?
    public var key: String
    /// 该模型自己的已用比例，0 到 1。没有 Tokens 计数时，进度条用这个比例。
    public var usedFraction: Double?
    public var resetAt: Date?
    public var breakdown: TokenBreakdown?

    public init(
        name: String,
        usage: Int?,
        key: String = "",
        usedFraction: Double? = nil,
        resetAt: Date? = nil,
        breakdown: TokenBreakdown? = nil
    ) {
        self.name = name
        self.usage = usage
        self.key = key
        self.usedFraction = usedFraction
        self.resetAt = resetAt
        self.breakdown = breakdown
    }
}

public struct QuotaWindow: Equatable, Sendable, Codable {
    public var remainingFraction: Double?
    public var remainingAmount: String?
    public var resetAt: Date?

    public init(remainingFraction: Double?, remainingAmount: String?, resetAt: Date?) {
        self.remainingFraction = remainingFraction
        self.remainingAmount = remainingAmount
        self.resetAt = resetAt
    }
}

public struct AntigravityPool: Equatable, Sendable, Codable {
    public var usedPercent: Double?
    public var fiveHour: QuotaWindow?
    public var weekly: QuotaWindow?
    public var models: [AntigravityModel]
    public var periodTokens: Int?
    /// 本地日历今日、且落在本池每周窗口内的 Tokens。没有扫到本周用量时为空。
    public var todayTokens: Int?
    public var todayModels: [AntigravityModel]
    public var dailyTokens: [DailyTokenBucket]

    public init(
        usedPercent: Double?,
        fiveHour: QuotaWindow?,
        weekly: QuotaWindow?,
        models: [AntigravityModel],
        periodTokens: Int? = nil,
        todayTokens: Int? = nil,
        todayModels: [AntigravityModel] = [],
        dailyTokens: [DailyTokenBucket] = []
    ) {
        self.usedPercent = usedPercent
        self.fiveHour = fiveHour
        self.weekly = weekly
        self.models = models
        self.periodTokens = periodTokens
        self.todayTokens = todayTokens
        self.todayModels = todayModels
        self.dailyTokens = dailyTokens
    }

    private enum CodingKeys: String, CodingKey {
        case usedPercent, fiveHour, weekly, models, periodTokens, todayTokens, todayModels, dailyTokens
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        usedPercent = try c.decodeIfPresent(Double.self, forKey: .usedPercent)
        fiveHour = try c.decodeIfPresent(QuotaWindow.self, forKey: .fiveHour)
        weekly = try c.decodeIfPresent(QuotaWindow.self, forKey: .weekly)
        models = try c.decodeIfPresent([AntigravityModel].self, forKey: .models) ?? []
        periodTokens = try c.decodeIfPresent(Int.self, forKey: .periodTokens)
        todayTokens = try c.decodeIfPresent(Int.self, forKey: .todayTokens)
        todayModels = try c.decodeIfPresent([AntigravityModel].self, forKey: .todayModels) ?? []
        dailyTokens = try c.decodeIfPresent([DailyTokenBucket].self, forKey: .dailyTokens) ?? []
    }

    public static let empty = AntigravityPool(usedPercent: nil, fiveHour: nil, weekly: nil, models: [])
}

public struct AntigravityBoards: Equatable, Sendable, Codable {
    public var gemini: AntigravityPool
    public var other: AntigravityPool

    public init(gemini: AntigravityPool, other: AntigravityPool) {
        self.gemini = gemini
        self.other = other
    }
}

public enum QuotaWindowKind: Equatable, Sendable {
    case fiveHour
    case weekly
}

public enum AntigravityQuota {
    public static func assemble(buckets: [RawQuotaBucket], models: [RawModelUsage]) -> AntigravityBoards {
        var geminiModels: [AntigravityModel] = []
        var otherModels: [AntigravityModel] = []
        var seen = Set<String>()
        func append(_ name: String, key: String, usage: Int?) {
            let identity = key.lowercased() + "\n" + name
            guard seen.insert(identity).inserted else { return }
            let model = AntigravityModel(name: name, usage: usage)
            if isGemini(key) || isGemini(name) {
                geminiModels.append(model)
            } else {
                otherModels.append(model)
            }
        }
        for model in models {
            append(model.name, key: model.key, usage: model.usage)
        }
        for bucket in buckets where !bucket.modelKeys.isEmpty {
            for key in bucket.modelKeys {
                append(key, key: key, usage: nil)
            }
        }

        var gemini = AntigravityPool.empty
        var other = AntigravityPool.empty
        gemini.models = sorted(geminiModels)
        other.models = sorted(otherModels)
        var accountFive: RawQuotaBucket?
        var accountWeek: RawQuotaBucket?

        for bucket in buckets {
            guard let kind = window(of: bucket) else { continue }
            switch target(of: bucket) {
            case .gemini:
                assign(bucket, kind: kind, to: &gemini)
            case .other:
                assign(bucket, kind: kind, to: &other)
            case .mixed:
                break
            case .account:
                switch kind {
                case .fiveHour:
                    if prefer(bucket, over: accountFive) { accountFive = bucket }
                case .weekly:
                    if prefer(bucket, over: accountWeek) { accountWeek = bucket }
                }
            }
        }
        if gemini.fiveHour == nil, let accountFive {
            gemini.fiveHour = windowValue(accountFive)
            gemini.usedPercent = usedPercent(of: accountFive)
        }
        if other.fiveHour == nil, let accountFive {
            other.fiveHour = windowValue(accountFive)
            other.usedPercent = usedPercent(of: accountFive)
        }
        if gemini.weekly == nil, let accountWeek {
            gemini.weekly = windowValue(accountWeek)
        }
        if other.weekly == nil, let accountWeek {
            other.weekly = windowValue(accountWeek)
        }
        return AntigravityBoards(gemini: gemini, other: other)
    }

    /// 只有时长或窗口名称能决定 5 小时还是每周。重置时刻可能很近，不能用来猜测。
    public static func window(of bucket: RawQuotaBucket) -> QuotaWindowKind? {
        if let duration = bucket.duration {
            if (4 * 3600)...(6 * 3600) ~= duration { return .fiveHour }
            if (6 * 86_400)...(8 * 86_400) ~= duration { return .weekly }
        }
        let names = [bucket.bucketID, bucket.windowName].compactMap { $0?.lowercased() }
        if names.contains(where: isFiveHourName) { return .fiveHour }
        if names.contains(where: isWeeklyName) { return .weekly }
        return nil
    }

    /// 先看全部名称里的 5 小时，避免带 `week` 的标识抢先归类。
    private static func isFiveHourName(_ name: String) -> Bool {
        name.contains("5-hour") || name.contains("5 hour") || name.contains("5h")
            || name.contains("five-hour") || name.contains("five hour") || name.contains("5小时")
    }

    private static func isWeeklyName(_ name: String) -> Bool {
        name.contains("week") || name.contains("每周")
    }

    public static func isGemini(_ value: String) -> Bool {
        value.range(of: "gemini", options: .caseInsensitive) != nil
    }

    /// 剩余比例在 0 到 1 时换算已用百分比。超出范围时改用响应直接给出的已用百分比。
    public static func usedPercent(of bucket: RawQuotaBucket) -> Double? {
        if let fraction = bucket.remainingFraction, fraction.isFinite, (0...1).contains(fraction) {
            return (1 - fraction) * 100
        }
        if let used = bucket.usedPercent, used.isFinite {
            return used
        }
        return nil
    }

    private enum PoolTarget {
        case gemini
        case other
        case mixed
        case account
    }

    /// `gemini-` 与 `3p-` 是汇总接口的两池，没有模型名时也不能当成账户级配额灌进两边。
    private static func target(of bucket: RawQuotaBucket) -> PoolTarget {
        if let id = bucket.bucketID?.lowercased() {
            if id.hasPrefix("gemini-") { return .gemini }
            if id.hasPrefix("3p-") { return .other }
        }
        if let group = bucket.groupName?.lowercased() {
            if group.contains("gemini") { return .gemini }
            if group.contains("claude") || group.contains("gpt") { return .other }
        }
        return pool(for: bucket.modelKeys)
    }

    private static func pool(for keys: [String]) -> PoolTarget {
        guard !keys.isEmpty else { return .account }
        let gemini = keys.contains(where: isGemini)
        let other = keys.contains { !isGemini($0) }
        if gemini && other { return .mixed }
        return gemini ? .gemini : .other
    }

    private static func assign(_ bucket: RawQuotaBucket, kind: QuotaWindowKind, to pool: inout AntigravityPool) {
        switch kind {
        case .fiveHour:
            guard prefer(bucket, over: pool.fiveHour.map { raw(from: $0) }) else { return }
            pool.fiveHour = windowValue(bucket)
            pool.usedPercent = usedPercent(of: bucket)
        case .weekly:
            guard prefer(bucket, over: pool.weekly.map { raw(from: $0) }) else { return }
            pool.weekly = windowValue(bucket)
        }
    }

    /// 同一窗口有多条时保留已用百分比更高的一条。没有百分比的不替换已有百分比。
    private static func prefer(_ candidate: RawQuotaBucket, over current: RawQuotaBucket?) -> Bool {
        guard let current else { return true }
        switch (usedPercent(of: candidate), usedPercent(of: current)) {
        case let (next?, previous?):
            return next > previous
        case (.some, .none):
            return true
        case (.none, .some), (.none, .none):
            return false
        }
    }

    private static func windowValue(_ bucket: RawQuotaBucket) -> QuotaWindow {
        QuotaWindow(
            remainingFraction: bucket.remainingFraction,
            remainingAmount: bucket.remainingAmount,
            resetAt: bucket.resetAt
        )
    }

    /// prefer 需要和已选窗口比较已用百分比。已写入的窗口只保留剩余比例，反推已用。
    private static func raw(from window: QuotaWindow) -> RawQuotaBucket {
        RawQuotaBucket(
            duration: nil,
            windowName: nil,
            resetAt: window.resetAt,
            remainingFraction: window.remainingFraction,
            usedPercent: nil,
            remainingAmount: window.remainingAmount,
            modelKeys: [],
            bucketID: nil
        )
    }

    static func sorted(_ models: [AntigravityModel]) -> [AntigravityModel] {
        let positive = models.filter { ($0.usage ?? -1) > 0 }.sorted { lhs, rhs in
            if lhs.usage != rhs.usage { return (lhs.usage ?? 0) > (rhs.usage ?? 0) }
            return lhs.name < rhs.name
        }
        let missing = models.filter { $0.usage == nil }.sorted { lhs, rhs in
            let left = lhs.usedFraction ?? -1
            let right = rhs.usedFraction ?? -1
            if left != right { return left > right }
            return lhs.name < rhs.name
        }
        let zero = models.filter { $0.usage == 0 }.sorted { $0.name < $1.name }
        return positive + missing + zero
    }
}

public struct AntigravityModelRow: Equatable, Sendable {
    public var name: String
    public var fraction: Double
    public var percentText: String
    public var amountText: String
    public var showsBar: Bool
    public var breakdown: TokenBreakdown?

    public init(
        name: String,
        fraction: Double,
        percentText: String,
        amountText: String,
        showsBar: Bool,
        breakdown: TokenBreakdown? = nil
    ) {
        self.name = name
        self.fraction = fraction
        self.percentText = percentText
        self.amountText = amountText
        self.showsBar = showsBar
        self.breakdown = breakdown
    }
}

public enum AntigravityPanelCopy {
    /// 只列出有用量的模型。和 5 小时窗口同一百分比的目录项是共用配额，不是这个模型自己用过。
    public static func modelRows(models: [AntigravityModel], sharedUsedPercent: Double? = nil) -> [AntigravityModelRow] {
        let ordered = AntigravityQuota.sorted(models)
        let total = ordered.compactMap(\.usage).filter { $0 > 0 }.reduce(0, +)
        return ordered.compactMap { model in
            if isCatalogOnly(model) { return nil }
            if echoesSharedWindow(model, sharedUsedPercent: sharedUsedPercent) { return nil }
            if let usage = model.usage, usage > 0, total > 0 {
                let fraction = min(1, max(0, Double(usage) / Double(total)))
                return AntigravityModelRow(
                    name: model.name,
                    fraction: fraction,
                    percentText: PercentText.format(Double(usage) / Double(total) * 100),
                    amountText: TokenQuantity.format(usage),
                    showsBar: true,
                    breakdown: model.breakdown
                )
            }
            if let used = model.usedFraction, used.isFinite, (0...1).contains(used), used > 0 {
                return AntigravityModelRow(
                    name: model.name,
                    fraction: used,
                    percentText: PercentText.format(used * 100),
                    amountText: "—",
                    showsBar: true,
                    breakdown: model.breakdown
                )
            }
            return nil
        }
    }

    /// 目录把整池的已用比例抄到每个已开通模型上。没有单独计数时，这不能表示该模型被使用过。
    private static func echoesSharedWindow(_ model: AntigravityModel, sharedUsedPercent: Double?) -> Bool {
        guard model.usage == nil || model.usage == 0 else { return false }
        guard let sharedUsedPercent, let used = model.usedFraction, used.isFinite else { return false }
        return abs(used * 100 - sharedUsedPercent) < 0.15
    }

    /// 补全和内部对话模型不是用户可选的用量行。
    private static func isCatalogOnly(_ model: AntigravityModel) -> Bool {
        let key = model.key.lowercased()
        let name = model.name.lowercased()
        return key.hasPrefix("tab_") || key.hasPrefix("chat_") || name.hasPrefix("tab_") || name.hasPrefix("chat_")
    }

    /// 汇总没有 Gemini 的 5 小时窗口时，用模型配额里已用比例最高的一条补上，避免 GM 空白。
    public static func applying(models: [AntigravityModel], to boards: AntigravityBoards) -> AntigravityBoards {
        var gemini = boards.gemini
        var other = boards.other
        for model in models {
            if AntigravityQuota.isGemini(model.key) || AntigravityQuota.isGemini(model.name) {
                gemini.models.append(model)
            } else {
                other.models.append(model)
            }
        }
        gemini.models = AntigravityQuota.sorted(gemini.models)
        other.models = AntigravityQuota.sorted(other.models)
        fillFiveHourIfNeeded(&gemini)
        fillFiveHourIfNeeded(&other)
        return AntigravityBoards(gemini: gemini, other: other)
    }

    private static func fillFiveHourIfNeeded(_ pool: inout AntigravityPool) {
        guard pool.fiveHour == nil else { return }
        let tightest = pool.models.compactMap { model -> (Double, Date?)? in
            guard let used = model.usedFraction, used.isFinite, (0...1).contains(used) else { return nil }
            return (used, model.resetAt)
        }.max { $0.0 < $1.0 }
        guard let tightest else { return }
        pool.usedPercent = tightest.0 * 100
        pool.fiveHour = QuotaWindow(remainingFraction: 1 - tightest.0, remainingAmount: nil, resetAt: tightest.1)
    }

    public static func remainingText(fraction: Double?, amount: String?) -> String {
        let percent = fraction.flatMap { value -> String? in
            guard value.isFinite, (0...1).contains(value) else { return nil }
            return PercentText.format(value * 100)
        }
        switch (percent, amount?.nilIfEmpty) {
        case let (percent?, amount?):
            return L10n.format(.remainingPair, percent, amount)
        case let (percent?, nil):
            return L10n.format(.remainingValue, percent)
        case let (nil, amount?):
            return L10n.format(.remainingValue, amount)
        case (nil, nil):
            return L10n.text(.remainingDash)
        }
    }

    public static func resetText(now: Date, resetAt: Date?, remainingFraction: Double? = nil) -> String {
        if resetAt == nil, let remainingFraction, remainingFraction >= 0.9999 {
            return L10n.text(.notStarted)
        }
        let countdown = ResetCountdown.text(now: now, resetAt: resetAt)
        guard resetAt != nil else { return countdown }
        return L10n.format(.afterReset, countdown)
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
