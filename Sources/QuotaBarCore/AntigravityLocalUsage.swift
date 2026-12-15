import Foundation
import SQLite3

/**
 * 模块：Antigravity 本机对话用量读取
 * 职责：只读扫描本地 conversations 目录下的 .db 文件里的 protobuf 记录，按各池每周窗口统计模型 Tokens，并分开累计本地日历今日的部分。
 * 边界：不写回任何文件；Cloud Code 接口不提供单模型 Tokens，这里补齐具体用过的模型与用量。
 */

public struct AntigravityLocalTokens: Equatable, Sendable {
    public var gemini: [AntigravityModel]
    public var other: [AntigravityModel]
    public var geminiToday: Int
    public var otherToday: Int

    public init(gemini: [AntigravityModel], other: [AntigravityModel], geminiToday: Int = 0, otherToday: Int = 0) {
        self.gemini = gemini
        self.other = other
        self.geminiToday = geminiToday
        self.otherToday = otherToday
    }

    public static let empty = AntigravityLocalTokens(gemini: [], other: [])
}

public enum AntigravityLocalUsage {
    public static func defaultDirectories(home: String = FileManager.default.homeDirectoryForCurrentUser.path) -> [URL] {
        [
            URL(fileURLWithPath: home + "/.gemini/antigravity/conversations", isDirectory: true),
            URL(fileURLWithPath: home + "/.gemini/antigravity-cli/conversations", isDirectory: true),
            URL(fileURLWithPath: home + "/.gemini/antigravity-ide/conversations", isDirectory: true),
        ]
    }

    /// 一次只读扫描最近修改过的会话库。每周用量按各池起点累计，今日用量再要求不早于本地日历零点。
    public static func read(
        directories: [URL] = defaultDirectories(),
        geminiStart: Date,
        otherStart: Date,
        dayStart: Date? = nil
    ) -> AntigravityLocalTokens {
        var geminiTotals: [String: Int] = [:]
        var otherTotals: [String: Int] = [:]
        var geminiToday = 0
        var otherToday = 0
        let earliest = min(geminiStart, otherStart)
        let geminiUnix = geminiStart.timeIntervalSince1970
        let otherUnix = otherStart.timeIntervalSince1970
        let todayUnix = (dayStart ?? Calendar.current.startOfDay(for: Date())).timeIntervalSince1970
        let fm = FileManager.default

        for directory in directories {
            guard let files = try? fm.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }
            for file in files where file.pathExtension == "db" {
                if let modified = latestModificationDate(of: file), modified < earliest {
                    continue
                }
                scanDatabase(
                    at: file,
                    geminiUnix: geminiUnix,
                    otherUnix: otherUnix,
                    todayUnix: todayUnix,
                    geminiTotals: &geminiTotals,
                    otherTotals: &otherTotals,
                    geminiToday: &geminiToday,
                    otherToday: &otherToday
                )
            }
        }

        return AntigravityLocalTokens(
            gemini: geminiTotals.map { AntigravityModel(name: $0.key, usage: $0.value, key: $0.key) },
            other: otherTotals.map { AntigravityModel(name: $0.key, usage: $0.value, key: $0.key) },
            geminiToday: geminiToday,
            otherToday: otherToday
        )
    }

    /// 把本机统计到的模型 Tokens 合并进 GM 与 CGM。不改动接口给出的 5 小时和每周配额窗口。
    public static func apply(_ local: AntigravityLocalTokens, to boards: AntigravityBoards) -> AntigravityBoards {
        var gemini = boards.gemini
        var other = boards.other
        applyPool(models: local.gemini, today: local.geminiToday, to: &gemini)
        applyPool(models: local.other, today: local.otherToday, to: &other)
        return AntigravityBoards(gemini: gemini, other: other)
    }

    private static func applyPool(models: [AntigravityModel], today: Int, to pool: inout AntigravityPool) {
        let positive = models.filter { ($0.usage ?? 0) > 0 }
        guard !positive.isEmpty else { return }
        pool.models = AntigravityQuota.sorted(positive)
        pool.periodTokens = positive.compactMap(\.usage).reduce(0, +)
        pool.todayTokens = today
    }

    /// 活跃会话可能把新记录写在 `-wal` 里，主库 mtime 会滞后。比较两者较新的修改时间。
    private static func latestModificationDate(of database: URL) -> Date? {
        let dbDate = try? database.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        let walURL = URL(fileURLWithPath: database.path + "-wal")
        let walDate = try? walURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        switch (dbDate, walDate) {
        case let (a?, b?):
            return max(a, b)
        case let (a?, nil):
            return a
        case let (nil, b?):
            return b
        case (nil, nil):
            return nil
        }
    }

    private static func scanDatabase(
        at url: URL,
        geminiUnix: TimeInterval,
        otherUnix: TimeInterval,
        todayUnix: TimeInterval,
        geminiTotals: inout [String: Int],
        otherTotals: inout [String: Int],
        geminiToday: inout Int,
        otherToday: inout Int
    ) {
        guard let db = openReadOnly(url) else { return }
        defer { sqlite3_close(db) }

        var responseModels: [String: String] = [:]
        var enumModels: [UInt64: String] = [:]
        queryBlobs(db, sql: "SELECT data FROM gen_metadata WHERE data IS NOT NULL;") { data in
            parseGenMetadata(data, responseModels: &responseModels, enumModels: &enumModels)
        }

        let earliestUnix = min(geminiUnix, otherUnix)
        var seenResponseIDs = Set<String>()
        queryBlobs(db, sql: "SELECT metadata FROM steps WHERE metadata IS NOT NULL;") { data in
            guard let record = parseStepMetadata(data),
                  record.createdUnix >= earliestUnix,
                  record.totalTokens > 0 else {
                return
            }
            if let responseID = record.responseID, !responseID.isEmpty {
                guard seenResponseIDs.insert(responseID).inserted else { return }
            }
            let modelName = record.responseID.flatMap { responseModels[$0] }
                ?? record.modelEnum.flatMap { enumModels[$0] }
                ?? record.modelEnum.map { "model-\($0)" }
            guard let modelName, !modelName.isEmpty else { return }
            if AntigravityQuota.isGemini(modelName) {
                if record.createdUnix >= geminiUnix {
                    geminiTotals[modelName, default: 0] += record.totalTokens
                    if record.createdUnix >= todayUnix {
                        geminiToday += record.totalTokens
                    }
                }
            } else if record.createdUnix >= otherUnix {
                otherTotals[modelName, default: 0] += record.totalTokens
                if record.createdUnix >= todayUnix {
                    otherToday += record.totalTokens
                }
            }
        }
    }

    /// 优先用 `mode=ro` 以读取 WAL；若目录不可写 `-shm` 则退回 `immutable=1`，始终不写盘。
    private static func openReadOnly(_ url: URL) -> OpaquePointer? {
        let encoded = url.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? url.path
        for query in ["mode=ro", "mode=ro&immutable=1"] {
            var db: OpaquePointer?
            let uri = "file:\(encoded)?\(query)"
            let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_NOMUTEX
            if sqlite3_open_v2(uri, &db, flags, nil) == SQLITE_OK, let db {
                sqlite3_busy_timeout(db, 200)
                // 实际探测一次读取，避免 WAL 模式下 open 成功但首次 SELECT 失败。
                var stmt: OpaquePointer?
                if sqlite3_prepare_v2(db, "SELECT 1 FROM sqlite_master LIMIT 1;", -1, &stmt, nil) == SQLITE_OK {
                    sqlite3_finalize(stmt)
                    return db
                }
                sqlite3_finalize(stmt)
                sqlite3_close(db)
            } else if let db {
                sqlite3_close(db)
            }
        }
        return nil
    }

    private static func queryBlobs(_ db: OpaquePointer, sql: String, body: (Data) -> Void) {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return }
        defer { sqlite3_finalize(stmt) }
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let bytes = sqlite3_column_blob(stmt, 0) else { continue }
            let count = Int(sqlite3_column_bytes(stmt, 0))
            guard count > 0 else { continue }
            body(Data(bytes: bytes, count: count))
        }
    }

    /// `gen_metadata.data` 的字段 1 含 `1.19`（模型名）和 `1.4`（含 `1` 模型枚举、`11` 响应 ID）。
    private static func parseGenMetadata(
        _ data: Data,
        responseModels: inout [String: String],
        enumModels: inout [UInt64: String]
    ) {
        for field in ProtobufLite.fields(in: data) where field.number == 1 {
            guard case .bytes(let inner) = field.value else { continue }
            var modelName: String?
            var responseID: String?
            var modelEnum: UInt64?
            for sub in ProtobufLite.fields(in: inner) {
                if sub.number == 19, case .bytes(let nameBytes) = sub.value {
                    modelName = String(data: nameBytes, encoding: .utf8)
                } else if sub.number == 4, case .bytes(let usageBytes) = sub.value {
                    for usageField in ProtobufLite.fields(in: usageBytes) {
                        if usageField.number == 1, case .varint(let value) = usageField.value {
                            modelEnum = value
                        } else if usageField.number == 11, case .bytes(let idBytes) = usageField.value {
                            responseID = String(data: idBytes, encoding: .utf8)
                        }
                    }
                }
            }
            guard let modelName, !modelName.isEmpty else { continue }
            if let responseID, !responseID.isEmpty {
                responseModels[responseID] = modelName
            }
            if let modelEnum {
                enumModels[modelEnum] = modelName
            }
        }
    }

    private struct StepUsageRecord {
        var createdUnix: TimeInterval
        var modelEnum: UInt64?
        var responseID: String?
        var totalTokens: Int
    }

    /// `steps.metadata` 的字段 1 是创建时间 `{1: seconds}`，字段 9 是当次调用用量（2 输入、3 输出、5 缓存读取、11 响应 ID）。
    private static func parseStepMetadata(_ data: Data) -> StepUsageRecord? {
        var createdSeconds: TimeInterval?
        var usageBytes: Data?
        for field in ProtobufLite.fields(in: data) {
            if field.number == 1, case .bytes(let tsBytes) = field.value {
                for tsField in ProtobufLite.fields(in: tsBytes) where tsField.number == 1 {
                    if case .varint(let seconds) = tsField.value {
                        createdSeconds = TimeInterval(seconds)
                    }
                }
            } else if field.number == 9, case .bytes(let bytes) = field.value {
                usageBytes = bytes
            }
        }
        guard let createdSeconds, let usageBytes else { return nil }
        var modelEnum: UInt64?
        var input: UInt64 = 0
        var output: UInt64 = 0
        var cacheRead: UInt64 = 0
        var responseID: String?
        for field in ProtobufLite.fields(in: usageBytes) {
            switch (field.number, field.value) {
            case (1, .varint(let v)): modelEnum = v
            case (2, .varint(let v)): input = v
            case (3, .varint(let v)): output = v
            case (5, .varint(let v)): cacheRead = v
            case (11, .bytes(let b)): responseID = String(data: b, encoding: .utf8)
            default: break
            }
        }
        let sum = input.addingReportingOverflow(output)
        guard !sum.overflow else { return nil }
        let total = sum.partialValue.addingReportingOverflow(cacheRead)
        guard !total.overflow, total.partialValue <= UInt64(Int.max) else { return nil }
        return StepUsageRecord(
            createdUnix: createdSeconds,
            modelEnum: modelEnum,
            responseID: responseID,
            totalTokens: Int(total.partialValue)
        )
    }
}

/// 最小 protobuf 线格式解码，只读 varint 与 length-delimited 字段。遇到未知或截断数据时安全停止。
enum ProtobufLite {
    enum Value {
        case varint(UInt64)
        case bytes(Data)
        case fixed
    }

    struct Field {
        var number: UInt64
        var value: Value
    }

    static func fields(in data: Data) -> [Field] {
        var result: [Field] = []
        var index = data.startIndex
        let end = data.endIndex
        while index < end {
            guard let tag = readVarint(in: data, index: &index) else { break }
            let number = tag >> 3
            let wire = tag & 7
            guard number > 0 else { break }
            switch wire {
            case 0:
                guard let value = readVarint(in: data, index: &index) else { return result }
                result.append(Field(number: number, value: .varint(value)))
            case 1:
                guard end - index >= 8 else { return result }
                index += 8
                result.append(Field(number: number, value: .fixed))
            case 2:
                guard let length = readVarint(in: data, index: &index),
                      length <= UInt64(end - index) else { return result }
                let sliceEnd = index + Int(length)
                result.append(Field(number: number, value: .bytes(data[index..<sliceEnd])))
                index = sliceEnd
            case 5:
                guard end - index >= 4 else { return result }
                index += 4
                result.append(Field(number: number, value: .fixed))
            default:
                return result
            }
        }
        return result
    }

    private static func readVarint(in data: Data, index: inout Data.Index) -> UInt64? {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while index < data.endIndex && shift < 64 {
            let byte = data[index]
            index += 1
            result |= UInt64(byte & 0x7F) << shift
            if (byte & 0x80) == 0 {
                return result
            }
            shift += 7
        }
        return nil
    }
}
