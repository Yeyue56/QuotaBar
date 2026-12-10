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

    public init(
        duration: TimeInterval?,
        windowName: String?,
        resetAt: Date?,
        remainingFraction: Double?,
        usedPercent: Double?,
        remainingAmount: String?,
        modelKeys: [String]
    ) {
        self.duration = duration
        self.windowName = windowName
        self.resetAt = resetAt
        self.remainingFraction = remainingFraction
        self.usedPercent = usedPercent
        self.remainingAmount = remainingAmount
        self.modelKeys = modelKeys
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

    public init(name: String, usage: Int?) {
        self.name = name
        self.usage = usage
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

    public init(usedPercent: Double?, fiveHour: QuotaWindow?, weekly: QuotaWindow?, models: [AntigravityModel]) {
        self.usedPercent = usedPercent
        self.fiveHour = fiveHour
        self.weekly = weekly
        self.models = models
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
            switch pool(for: bucket.modelKeys) {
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
        guard let name = bucket.windowName?.lowercased() else { return nil }
        if name.contains("5-hour") || name.contains("5 hour") || name.contains("5h")
            || name.contains("five-hour") || name.contains("five hour") || name.contains("5小时") {
            return .fiveHour
        }
        if name.contains("week") || name.contains("每周") {
            return .weekly
        }
        return nil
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
            modelKeys: []
        )
    }

    static func sorted(_ models: [AntigravityModel]) -> [AntigravityModel] {
        let positive = models.filter { ($0.usage ?? -1) > 0 }.sorted { lhs, rhs in
            if lhs.usage != rhs.usage { return (lhs.usage ?? 0) > (rhs.usage ?? 0) }
            return lhs.name < rhs.name
        }
        let missing = models.filter { $0.usage == nil }.sorted { $0.name < $1.name }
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

    public init(name: String, fraction: Double, percentText: String, amountText: String, showsBar: Bool) {
        self.name = name
        self.fraction = fraction
        self.percentText = percentText
        self.amountText = amountText
        self.showsBar = showsBar
    }
}

public enum AntigravityPanelCopy {
    /// 占比分母只算用量大于 0 的模型。缺失用量保持「—」，不写成 0。
    public static func modelRows(models: [AntigravityModel]) -> [AntigravityModelRow] {
        let ordered = AntigravityQuota.sorted(models)
        let total = ordered.compactMap(\.usage).filter { $0 > 0 }.reduce(0, +)
        return ordered.map { model in
            let amount = model.usage.map(String.init) ?? "—"
            guard let usage = model.usage, usage > 0, total > 0 else {
                return AntigravityModelRow(
                    name: model.name,
                    fraction: 0,
                    percentText: "—",
                    amountText: amount,
                    showsBar: false
                )
            }
            let fraction = min(1, max(0, Double(usage) / Double(total)))
            return AntigravityModelRow(
                name: model.name,
                fraction: fraction,
                percentText: PercentText.format(Double(usage) / Double(total) * 100),
                amountText: amount,
                showsBar: true
            )
        }
    }

    public static func remainingText(fraction: Double?, amount: String?) -> String {
        let percent = fraction.flatMap { value -> String? in
            guard value.isFinite, (0...1).contains(value) else { return nil }
            return PercentText.format(value * 100)
        }
        switch (percent, amount?.nilIfEmpty) {
        case let (percent?, amount?):
            return "剩余 \(percent) \(amount)"
        case let (percent?, nil):
            return "剩余 \(percent)"
        case let (nil, amount?):
            return "剩余 \(amount)"
        case (nil, nil):
            return "剩余 —"
        }
    }

    public static func resetText(now: Date, resetAt: Date?) -> String {
        let countdown = ResetCountdown.text(now: now, resetAt: resetAt)
        guard resetAt != nil else { return countdown }
        return countdown + "后重置"
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
