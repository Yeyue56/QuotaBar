import Foundation

/**
 * 模块：Antigravity 本机对话增量缓存与聚合
 * 职责：按主库与 WAL 文件指纹缓存已解析的轻量步骤记录，并把记录聚合为模型明细、今日明细与 7 天按日桶。
 * 边界：只读文件元信息并在内存中维护缓存，不打开 SQLite，不写磁盘。
 */

public struct ConversationFileFingerprint: Equatable, Sendable {
    public var dbMtime: TimeInterval?
    public var walMtime: TimeInterval?
    public var dbSize: Int64
    public var walSize: Int64

    public init(dbMtime: TimeInterval?, walMtime: TimeInterval?, dbSize: Int64, walSize: Int64) {
        self.dbMtime = dbMtime
        self.walMtime = walMtime
        self.dbSize = dbSize
        self.walSize = walSize
    }

    public var latestModificationUnix: TimeInterval? {
        switch (dbMtime, walMtime) {
        case let (a?, b?): return max(a, b)
        case let (a?, nil): return a
        case let (nil, b?): return b
        case (nil, nil): return nil
        }
    }

    public var latestModificationDate: Date? {
        latestModificationUnix.map(Date.init(timeIntervalSince1970:))
    }

    /// 读取主库和 `-wal` 的最新修改时间与大小，每次创建新 URL 避免属性缓存滞后。
    public static func capture(for databaseURL: URL) -> ConversationFileFingerprint {
        let db = fileStamp(atPath: databaseURL.path)
        let wal = fileStamp(atPath: databaseURL.path + "-wal")
        return ConversationFileFingerprint(dbMtime: db.mtime, walMtime: wal.mtime, dbSize: db.size, walSize: wal.size)
    }

    private static func fileStamp(atPath path: String) -> (mtime: TimeInterval?, size: Int64) {
        let url = URL(fileURLWithPath: path)
        guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]) else {
            return (nil, 0)
        }
        return (values.contentModificationDate?.timeIntervalSince1970, values.fileSize.map(Int64.init) ?? 0)
    }
}

public struct CachedStepSummary: Equatable, Sendable {
    public var createdUnix: TimeInterval
    public var modelName: String
    public var breakdown: TokenBreakdown

    public init(createdUnix: TimeInterval, modelName: String, breakdown: TokenBreakdown) {
        self.createdUnix = createdUnix
        self.modelName = modelName
        self.breakdown = breakdown
    }
}

public struct CachedConversationSteps: Equatable, Sendable {
    public var fingerprint: ConversationFileFingerprint
    public var steps: [CachedStepSummary]

    public init(fingerprint: ConversationFileFingerprint, steps: [CachedStepSummary]) {
        self.fingerprint = fingerprint
        self.steps = steps
    }
}

public struct AntigravityLocalCacheStats: Equatable, Sendable {
    public var hits: Int
    public var misses: Int
    public var entryCount: Int

    public init(hits: Int, misses: Int, entryCount: Int) {
        self.hits = hits
        self.misses = misses
        self.entryCount = entryCount
    }
}

public final class AntigravityLocalCache: @unchecked Sendable {
    public static let shared = AntigravityLocalCache()

    private let lock = NSLock()
    private var entries: [String: CachedConversationSteps] = [:]
    private var hits = 0
    private var misses = 0

    public init() {}

    public func steps(for path: String, fingerprint: ConversationFileFingerprint) -> [CachedStepSummary]? {
        lock.lock()
        defer { lock.unlock() }
        if let entry = entries[path], entry.fingerprint == fingerprint {
            hits += 1
            return entry.steps
        }
        misses += 1
        return nil
    }

    public func store(_ steps: [CachedStepSummary], for path: String, fingerprint: ConversationFileFingerprint) {
        lock.lock()
        defer { lock.unlock() }
        entries[path] = CachedConversationSteps(fingerprint: fingerprint, steps: steps)
    }

    /// 清理已不存在或早于 earliest 的文件缓存。
    public func evict(keeping activePaths: Set<String>, earliest: Date) {
        let earliestUnix = earliest.timeIntervalSince1970
        lock.lock()
        defer { lock.unlock() }
        entries = entries.filter { path, entry in
            guard activePaths.contains(path) else { return false }
            if let modified = entry.fingerprint.latestModificationUnix, modified < earliestUnix {
                return false
            }
            return true
        }
    }

    public func removeAll() {
        lock.lock()
        defer { lock.unlock() }
        entries.removeAll()
        hits = 0
        misses = 0
    }

    public var stats: AntigravityLocalCacheStats {
        lock.lock()
        defer { lock.unlock() }
        return AntigravityLocalCacheStats(hits: hits, misses: misses, entryCount: entries.count)
    }
}

struct AntigravityLocalAggregator {
    private struct PoolAccumulator {
        var periodBreakdowns: [String: TokenBreakdown] = [:]
        var todayBreakdowns: [String: TokenBreakdown] = [:]
        var todayTotal = 0
        var dailyTotals: [String: Int] = [:]

        mutating func add(_ step: CachedStepSummary, todayUnix: TimeInterval, calendar: Calendar) {
            let total = step.breakdown.totalTokens
            periodBreakdowns[step.modelName] = (periodBreakdowns[step.modelName] ?? .zero) + step.breakdown
            let key = DailyBucketMerge.dayKey(for: Date(timeIntervalSince1970: step.createdUnix), calendar: calendar)
            dailyTotals[key, default: 0] += total
            if step.createdUnix >= todayUnix {
                todayTotal += total
                todayBreakdowns[step.modelName] = (todayBreakdowns[step.modelName] ?? .zero) + step.breakdown
            }
        }

        func models(from map: [String: TokenBreakdown]) -> [AntigravityModel] {
            AntigravityQuota.sorted(map.map { name, breakdown in
                AntigravityModel(
                    name: name,
                    usage: breakdown.totalTokens,
                    key: name,
                    breakdown: breakdown.isEmpty ? nil : breakdown
                )
            })
        }

        func dailyBuckets() -> [DailyTokenBucket] {
            let buckets = dailyTotals.map { DailyTokenBucket(dayKey: $0.key, tokens: $0.value) }
            return DailyBucketMerge.merge(buckets, [], maxDays: 7)
        }
    }

    private let geminiUnix: TimeInterval
    private let otherUnix: TimeInterval
    private let todayUnix: TimeInterval
    private let calendar: Calendar
    private var gemini = PoolAccumulator()
    private var other = PoolAccumulator()

    init(geminiUnix: TimeInterval, otherUnix: TimeInterval, todayUnix: TimeInterval, calendar: Calendar) {
        self.geminiUnix = geminiUnix
        self.otherUnix = otherUnix
        self.todayUnix = todayUnix
        self.calendar = calendar
    }

    mutating func add(_ steps: [CachedStepSummary]) {
        for step in steps {
            guard step.breakdown.totalTokens > 0, !step.modelName.isEmpty else { continue }
            if AntigravityQuota.isGemini(step.modelName) {
                guard step.createdUnix >= geminiUnix else { continue }
                gemini.add(step, todayUnix: todayUnix, calendar: calendar)
            } else {
                guard step.createdUnix >= otherUnix else { continue }
                other.add(step, todayUnix: todayUnix, calendar: calendar)
            }
        }
    }

    func build() -> AntigravityLocalTokens {
        AntigravityLocalTokens(
            gemini: gemini.models(from: gemini.periodBreakdowns),
            other: other.models(from: other.periodBreakdowns),
            geminiToday: gemini.todayTotal,
            otherToday: other.todayTotal,
            geminiTodayModels: gemini.models(from: gemini.todayBreakdowns),
            otherTodayModels: other.models(from: other.todayBreakdowns),
            geminiDaily: gemini.dailyBuckets(),
            otherDaily: other.dailyBuckets()
        )
    }
}
