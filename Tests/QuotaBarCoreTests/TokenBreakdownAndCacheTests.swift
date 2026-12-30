import Foundation
import SQLite3
import XCTest
@testable import QuotaBarCore

final class TokenBreakdownAndCacheTests: XCTestCase {
    func testTokenBreakdownArithmeticTotalsHitRateAndFormatting() throws {
        XCTAssertEqual(TokenBreakdown.zero.totalTokens, 0)
        XCTAssertTrue(TokenBreakdown.zero.isEmpty)
        XCTAssertNil(TokenBreakdown.zero.cacheHitRate)

        let outputOnly = TokenBreakdown(inputTokens: 0, outputTokens: 250, cacheWriteTokens: 50, cacheReadTokens: 0)
        XCTAssertEqual(outputOnly.totalTokens, 300)
        XCTAssertFalse(outputOnly.isEmpty)
        XCTAssertNil(outputOnly.cacheHitRate)

        let noCacheHit = TokenBreakdown(inputTokens: 400, outputTokens: 100, cacheWriteTokens: 20, cacheReadTokens: 0)
        XCTAssertEqual(try XCTUnwrap(noCacheHit.cacheHitRate), 0.0, accuracy: 0.000_001)

        let fullCacheHit = TokenBreakdown(inputTokens: 0, outputTokens: 50, cacheWriteTokens: 0, cacheReadTokens: 600)
        XCTAssertEqual(try XCTUnwrap(fullCacheHit.cacheHitRate), 1.0, accuracy: 0.000_001)

        let lhs = TokenBreakdown(inputTokens: 100, outputTokens: 40, cacheWriteTokens: 10, cacheReadTokens: 300)
        let rhs = TokenBreakdown(inputTokens: 150, outputTokens: 60, cacheWriteTokens: 40, cacheReadTokens: 450)
        let combined = lhs + rhs
        XCTAssertEqual(
            combined,
            TokenBreakdown(inputTokens: 250, outputTokens: 100, cacheWriteTokens: 50, cacheReadTokens: 750)
        )
        XCTAssertEqual(combined.totalTokens, 1150)
        XCTAssertEqual(try XCTUnwrap(combined.cacheHitRate), 0.75, accuracy: 0.000_001)

        let formatted = TokenBreakdown(
            inputTokens: 1_200_000,
            outputTokens: 300_000,
            cacheWriteTokens: 10_000,
            cacheReadTokens: 4_500_000
        )
        let parts = TokenBreakdownFormatter.summaryParts(formatted)
        XCTAssertEqual(parts.input, "1.2M")
        XCTAssertEqual(parts.output, "300K")
        XCTAssertEqual(parts.cacheRead, "4.5M")
        XCTAssertEqual(parts.hitRatePercent, "78.9%")
        XCTAssertEqual(TokenBreakdownFormatter.summaryText(formatted), "in 1.2M · out 300K · cache 4.5M")
        XCTAssertNil(TokenBreakdownFormatter.summaryParts(.zero).hitRatePercent)
    }

    func testDailyBucketMergeSortsCombinesAndTrimsToLatestDays() {
        let lhs = [
            DailyTokenBucket(dayKey: "2026-04-05", tokens: 500),
            DailyTokenBucket(dayKey: "2026-04-01", tokens: 100),
            DailyTokenBucket(dayKey: "2026-04-03", tokens: 300),
            DailyTokenBucket(dayKey: "2026-04-02", tokens: 200),
            DailyTokenBucket(dayKey: "", tokens: 999),
        ]
        let rhs = [
            DailyTokenBucket(dayKey: "2026-04-05", tokens: 250),
            DailyTokenBucket(dayKey: "2026-04-08", tokens: 800),
            DailyTokenBucket(dayKey: "2026-04-04", tokens: 400),
            DailyTokenBucket(dayKey: "2026-04-07", tokens: 700),
            DailyTokenBucket(dayKey: "2026-04-06", tokens: 600),
            DailyTokenBucket(dayKey: "2026-04-09", tokens: 900),
        ]

        let merged = DailyBucketMerge.merge(lhs, rhs)
        XCTAssertEqual(merged.map(\.dayKey), [
            "2026-04-03",
            "2026-04-04",
            "2026-04-05",
            "2026-04-06",
            "2026-04-07",
            "2026-04-08",
            "2026-04-09",
        ])
        XCTAssertEqual(merged.first { $0.dayKey == "2026-04-05" }?.tokens, 750)
        XCTAssertEqual(DailyBucketMerge.merge(lhs, rhs, maxDays: 2).map(\.dayKey), ["2026-04-08", "2026-04-09"])
        XCTAssertEqual(DailyBucketMerge.merge(lhs, rhs, maxDays: 0), [])

        let utc = utcCalendar()
        let date = utcDate(year: 2026, month: 4, day: 5, hour: 18)
        XCTAssertEqual(DailyBucketMerge.dayKey(for: date, calendar: utc), "2026-04-05")
    }

    func testLegacyUsageSnapshotDecodesWithoutNewFieldsAndRoundTripsWithThem() throws {
        let legacyJSON = """
        {
          "cursorModels": {
            "percent": 42.5,
            "periodTokens": 5000,
            "todayTokens": 1200,
            "models": [{"name": "composer-2.5", "tokens": 5000}]
          },
          "otherModels": {
            "percent": 10.0,
            "periodTokens": 800,
            "todayTokens": 0,
            "models": []
          },
          "grokBot": {"allowance": "included", "percent": 12.0},
          "fetchedAt": 750000000,
          "cursorStale": false,
          "grokStale": false,
          "periodEnd": 752000000
        }
        """
        let decoded = try JSONDecoder().decode(UsageSnapshot.self, from: Data(legacyJSON.utf8))
        XCTAssertNil(decoded.periodStart)
        XCTAssertEqual(decoded.cursorModels.percent, 42.5)
        XCTAssertEqual(decoded.cursorModels.todayModels, [])
        XCTAssertEqual(decoded.cursorModels.models.count, 1)
        XCTAssertNil(decoded.cursorModels.models[0].breakdown)
        XCTAssertEqual(decoded.otherModels.todayModels, [])

        let breakdown = TokenBreakdown(inputTokens: 300, outputTokens: 200, cacheWriteTokens: 50, cacheReadTokens: 450)
        let rich = UsageSnapshot(
            cursorModels: ModelPool(
                percent: 42.5,
                periodTokens: 1000,
                todayTokens: 1000,
                models: [ModelUsage(name: "composer-2.5", tokens: 1000, breakdown: breakdown)],
                todayModels: [ModelUsage(name: "composer-2.5", tokens: 1000, breakdown: breakdown)]
            ),
            otherModels: .empty,
            grokBot: .unknown,
            fetchedAt: Date(timeIntervalSinceReferenceDate: 750_000_000),
            cursorStale: false,
            grokStale: true,
            periodEnd: Date(timeIntervalSinceReferenceDate: 752_000_000),
            periodStart: Date(timeIntervalSinceReferenceDate: 749_400_000)
        )
        let encoded = try JSONEncoder().encode(rich)
        let roundTripped = try JSONDecoder().decode(UsageSnapshot.self, from: encoded)
        XCTAssertEqual(roundTripped, rich)
    }

    func testLegacyAntigravitySnapshotDecodesWithoutNewFieldsAndRoundTripsWithThem() throws {
        let legacyJSON = """
        {
          "boards": {
            "gemini": {
              "usedPercent": 35.0,
              "models": [{"name": "gemini-4-neon", "usage": 1500, "key": "gemini-4-neon"}],
              "periodTokens": 1500,
              "todayTokens": 500
            },
            "other": {
              "usedPercent": 20.0,
              "models": []
            }
          },
          "fetchedAt": 750000000,
          "stale": false,
          "loginSource": "desktop"
        }
        """
        let decoded = try JSONDecoder().decode(AntigravitySnapshot.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.boards.gemini.usedPercent, 35.0)
        XCTAssertEqual(decoded.boards.gemini.todayModels, [])
        XCTAssertEqual(decoded.boards.gemini.dailyTokens, [])
        XCTAssertNil(decoded.boards.gemini.models.first?.breakdown)
        XCTAssertEqual(decoded.boards.other.todayModels, [])
        XCTAssertEqual(decoded.boards.other.dailyTokens, [])

        let breakdown = TokenBreakdown(inputTokens: 100, outputTokens: 50, cacheWriteTokens: 0, cacheReadTokens: 350)
        let model = AntigravityModel(name: "gemini-4-neon", usage: 500, key: "gemini-4-neon", breakdown: breakdown)
        let rich = AntigravitySnapshot(
            boards: AntigravityBoards(
                gemini: AntigravityPool(
                    usedPercent: 35.0,
                    fiveHour: nil,
                    weekly: nil,
                    models: [model],
                    periodTokens: 500,
                    todayTokens: 500,
                    todayModels: [model],
                    dailyTokens: [DailyTokenBucket(dayKey: "2026-04-08", tokens: 500)]
                ),
                other: .empty
            ),
            fetchedAt: Date(timeIntervalSinceReferenceDate: 750_000_000),
            stale: false,
            loginSource: .desktop
        )
        let encoded = try JSONEncoder().encode(rich)
        let roundTripped = try JSONDecoder().decode(AntigravitySnapshot.self, from: encoded)
        XCTAssertEqual(roundTripped, rich)
    }

    func testAggregationParserBreakdownAndPoolAssemblerTodayModels() throws {
        let periodJSON = """
        {"aggregations":[
          {"modelIntent":"composer-2.5","inputTokens":"1000","outputTokens":"200","cacheWriteTokens":"50","cacheReadTokens":"750"},
          {"modelIntent":"composer-2.5","inputTokens":"500","outputTokens":"100"},
          {"modelIntent":"claude-sonnet","inputTokens":300,"outputTokens":200},
          {"modelIntent":"idle-model","inputTokens":0,"outputTokens":0}
        ]}
        """
        let todayJSON = """
        {"aggregations":[
          {"modelIntent":"composer-2.5","inputTokens":"200","outputTokens":"50","cacheReadTokens":"150"},
          {"modelIntent":"claude-sonnet","inputTokens":100,"outputTokens":50},
          {"modelIntent":"gpt-5","inputTokens":0}
        ]}
        """

        let periodModels = try AggregationParser.models(Data(periodJSON.utf8))
        let composer = try XCTUnwrap(periodModels.first { $0.name == "composer-2.5" })
        XCTAssertEqual(composer.tokens, 2600)
        XCTAssertEqual(
            composer.breakdown,
            TokenBreakdown(inputTokens: 1500, outputTokens: 300, cacheWriteTokens: 50, cacheReadTokens: 750)
        )
        let idle = try XCTUnwrap(periodModels.first { $0.name == "idle-model" })
        XCTAssertEqual(idle.tokens, 0)
        XCTAssertNil(idle.breakdown)

        let todayModels = try AggregationParser.models(Data(todayJSON.utf8))
        let pools = PoolAssembler.assemble(
            period: periodModels,
            today: todayModels,
            cursorPercent: 55,
            otherPercent: 12
        )
        XCTAssertEqual(pools.cursor.todayModels.map(\.name), ["composer-2.5"])
        XCTAssertEqual(
            pools.cursor.todayModels.first?.breakdown,
            TokenBreakdown(inputTokens: 200, outputTokens: 50, cacheWriteTokens: 0, cacheReadTokens: 150)
        )
        XCTAssertEqual(pools.other.todayModels.map(\.name), ["claude-sonnet"])
        XCTAssertEqual(
            pools.other.todayModels.first?.breakdown,
            TokenBreakdown(inputTokens: 100, outputTokens: 50, cacheWriteTokens: 0, cacheReadTokens: 0)
        )
    }

    func testPeriodUsageClientSetsPeriodStartAndModelRowsPropagateBreakdown() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let http = MockHTTP { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("GetCurrentPeriodUsage") {
                let body = #"{"billingCycleStart":"2026-04-02T00:00:00Z","billingCycleEnd":"2026-05-02T00:00:00Z","planUsage":{"autoPercentUsed":30,"apiPercentUsed":10}}"#
                return HTTPResponse(statusCode: 200, data: Data(body.utf8))
            }
            if path.hasSuffix("GetAggregatedUsageEvents") {
                let body = #"{"aggregations":[{"modelIntent":"composer-2.5","inputTokens":"400","outputTokens":"100","cacheReadTokens":"500"}]}"#
                return HTTPResponse(statusCode: 200, data: Data(body.utf8))
            }
            return HTTPResponse(statusCode: 200, data: Data(#"{"usagePercent":5,"hasNonZeroIncludedLimit":true}"#.utf8))
        }
        let snapshot = try await PeriodUsageClient(http: http, now: { now }).fetch(
            token: "fake-token",
            now: now,
            calendar: utcCalendar()
        )
        let expectedStart = ISO8601DateFormatter().date(from: "2026-04-02T00:00:00Z")
        XCTAssertEqual(snapshot.periodStart, expectedStart)
        XCTAssertEqual(
            snapshot.cursorModels.todayModels.first?.breakdown,
            TokenBreakdown(inputTokens: 400, outputTokens: 100, cacheWriteTokens: 0, cacheReadTokens: 500)
        )

        let agBreakdown = TokenBreakdown(inputTokens: 200, outputTokens: 50, cacheWriteTokens: 0, cacheReadTokens: 750)
        let rows = AntigravityPanelCopy.modelRows(models: [
            AntigravityModel(name: "gemini-4-neon", usage: 1000, key: "gemini-4-neon", breakdown: agBreakdown)
        ])
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].breakdown, agBreakdown)
    }

    func testAntigravityLocalCacheHitMissAndEviction() {
        let cache = AntigravityLocalCache()
        let baseFP = ConversationFileFingerprint(dbMtime: 1000, walMtime: 1005, dbSize: 4096, walSize: 512)
        let sampleSteps = [
            CachedStepSummary(
                createdUnix: 1000,
                modelName: "gemini-4-neon",
                breakdown: TokenBreakdown(inputTokens: 10, outputTokens: 20, cacheWriteTokens: 0, cacheReadTokens: 30)
            )
        ]

        XCTAssertNil(cache.steps(for: "/tmp/a.db", fingerprint: baseFP))
        XCTAssertEqual(cache.stats, AntigravityLocalCacheStats(hits: 0, misses: 1, entryCount: 0))

        cache.store(sampleSteps, for: "/tmp/a.db", fingerprint: baseFP)
        XCTAssertEqual(cache.steps(for: "/tmp/a.db", fingerprint: baseFP), sampleSteps)
        XCTAssertEqual(cache.stats, AntigravityLocalCacheStats(hits: 1, misses: 1, entryCount: 1))

        let dbMtimeChanged = ConversationFileFingerprint(dbMtime: 1001, walMtime: 1005, dbSize: 4096, walSize: 512)
        let walMtimeChanged = ConversationFileFingerprint(dbMtime: 1000, walMtime: 1006, dbSize: 4096, walSize: 512)
        let dbSizeChanged = ConversationFileFingerprint(dbMtime: 1000, walMtime: 1005, dbSize: 8192, walSize: 512)
        let walSizeChanged = ConversationFileFingerprint(dbMtime: 1000, walMtime: 1005, dbSize: 4096, walSize: 1024)
        XCTAssertNil(cache.steps(for: "/tmp/a.db", fingerprint: dbMtimeChanged))
        XCTAssertNil(cache.steps(for: "/tmp/a.db", fingerprint: walMtimeChanged))
        XCTAssertNil(cache.steps(for: "/tmp/a.db", fingerprint: dbSizeChanged))
        XCTAssertNil(cache.steps(for: "/tmp/a.db", fingerprint: walSizeChanged))
        XCTAssertEqual(cache.stats.misses, 5)

        let oldFP = ConversationFileFingerprint(dbMtime: 500, walMtime: nil, dbSize: 4096, walSize: 0)
        cache.store(sampleSteps, for: "/tmp/old.db", fingerprint: oldFP)
        cache.store(sampleSteps, for: "/tmp/deleted.db", fingerprint: baseFP)
        XCTAssertEqual(cache.stats.entryCount, 3)

        cache.evict(keeping: ["/tmp/a.db", "/tmp/old.db"], earliest: Date(timeIntervalSince1970: 900))
        XCTAssertEqual(cache.stats.entryCount, 1)
        XCTAssertEqual(cache.steps(for: "/tmp/a.db", fingerprint: baseFP), sampleSteps)
        XCTAssertNil(cache.steps(for: "/tmp/old.db", fingerprint: oldFP))
        XCTAssertNil(cache.steps(for: "/tmp/deleted.db", fingerprint: baseFP))
    }

    func testAntigravityLocalUsageExtractsBreakdownTodayModelsDailyAndCachesWAL() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ag-cache-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let dbURL = dir.appendingPathComponent("conv.db")
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(dbURL.path, &db), SQLITE_OK)
        defer {
            if let openDB = db {
                sqlite3_close(openDB)
            }
        }
        XCTAssertEqual(sqlite3_exec(db, "PRAGMA journal_mode=WAL;", nil, nil, nil), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, "PRAGMA wal_autocheckpoint=0;", nil, nil, nil), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, "CREATE TABLE gen_metadata (idx INTEGER PRIMARY KEY, data BLOB);", nil, nil, nil), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, "CREATE TABLE steps (idx INTEGER PRIMARY KEY, metadata BLOB);", nil, nil, nil), SQLITE_OK)

        try insertBlob(db!, sql: "INSERT INTO gen_metadata (idx, data) VALUES (0, ?);", data: makeGenMetadata(modelName: "gemini-4-neon", modelEnum: 10, responseID: "g-1"))
        try insertBlob(db!, sql: "INSERT INTO gen_metadata (idx, data) VALUES (1, ?);", data: makeGenMetadata(modelName: "claude-opus", modelEnum: 20, responseID: "c-1"))

        let utc = utcCalendar()
        let geminiStart = utcDate(year: 2025, month: 4, day: 1, hour: 0)
        let otherStart = utcDate(year: 2025, month: 4, day: 7, hour: 0)
        let dayStart = utcDate(year: 2025, month: 4, day: 8, hour: 0)

        // 8 distinct days for Gemini (April 1..8) -> 7-day dailyTokens should keep April 2..8.
        for day in 1...8 {
            let ts = UInt64(utcDate(year: 2025, month: 4, day: day, hour: 12).timeIntervalSince1970)
            try insertBlob(
                db!,
                sql: "INSERT INTO steps (idx, metadata) VALUES (\(day), ?);",
                data: makeStepMetadata(
                    created: ts,
                    modelEnum: 10,
                    input: UInt64(day * 100),
                    output: UInt64(day * 10),
                    cacheRead: UInt64(day * 50),
                    responseID: "g-\(day)"
                )
            )
        }
        // Claude on April 7 (yesterday) and April 8 (today)
        let claudeDay7 = UInt64(utcDate(year: 2025, month: 4, day: 7, hour: 15).timeIntervalSince1970)
        let claudeDay8 = UInt64(utcDate(year: 2025, month: 4, day: 8, hour: 9).timeIntervalSince1970)
        try insertBlob(
            db!,
            sql: "INSERT INTO steps (idx, metadata) VALUES (100, ?);",
            data: makeStepMetadata(created: claudeDay7, modelEnum: 20, input: 200, output: 50, cacheRead: 150, responseID: "c-7")
        )
        try insertBlob(
            db!,
            sql: "INSERT INTO steps (idx, metadata) VALUES (101, ?);",
            data: makeStepMetadata(created: claudeDay8, modelEnum: 20, input: 300, output: 100, cacheRead: 600, responseID: "c-8")
        )

        let cache = AntigravityLocalCache()
        let first = AntigravityLocalUsage.read(
            directories: [dir],
            geminiStart: geminiStart,
            otherStart: otherStart,
            dayStart: dayStart,
            calendar: utc,
            cache: cache
        )
        XCTAssertEqual(cache.stats, AntigravityLocalCacheStats(hits: 0, misses: 1, entryCount: 1))

        // Sum(1...8) = 36 -> input 3600, output 360, cacheRead 1800, total 5760
        let geminiModel = try XCTUnwrap(first.gemini.first { $0.name == "gemini-4-neon" })
        XCTAssertEqual(geminiModel.usage, 5760)
        XCTAssertEqual(
            geminiModel.breakdown,
            TokenBreakdown(inputTokens: 3600, outputTokens: 360, cacheWriteTokens: 0, cacheReadTokens: 1800)
        )
        // Day 8 only: input 800, output 80, cacheRead 400 -> total 1280
        XCTAssertEqual(first.geminiToday, 1280)
        XCTAssertEqual(first.geminiTodayModels.count, 1)
        XCTAssertEqual(
            first.geminiTodayModels[0].breakdown,
            TokenBreakdown(inputTokens: 800, outputTokens: 80, cacheWriteTokens: 0, cacheReadTokens: 400)
        )
        XCTAssertEqual(first.geminiDaily.map(\.dayKey), [
            "2025-04-02", "2025-04-03", "2025-04-04", "2025-04-05", "2025-04-06", "2025-04-07", "2025-04-08",
        ])
        XCTAssertEqual(first.geminiDaily.last?.tokens, 1280)

        XCTAssertEqual(first.otherToday, 1000)
        XCTAssertEqual(first.otherTodayModels.map(\.name), ["claude-opus"])
        XCTAssertEqual(
            first.otherTodayModels.first?.breakdown,
            TokenBreakdown(inputTokens: 300, outputTokens: 100, cacheWriteTokens: 0, cacheReadTokens: 600)
        )
        XCTAssertEqual(first.otherDaily, [
            DailyTokenBucket(dayKey: "2025-04-07", tokens: 400),
            DailyTokenBucket(dayKey: "2025-04-08", tokens: 1000),
        ])

        let boards = AntigravityLocalUsage.apply(first, to: AntigravityBoards(gemini: .empty, other: .empty))
        XCTAssertEqual(boards.gemini.todayModels.map(\.name), ["gemini-4-neon"])
        XCTAssertEqual(boards.gemini.dailyTokens.count, 7)
        XCTAssertEqual(boards.other.todayModels.map(\.name), ["claude-opus"])
        XCTAssertEqual(boards.other.dailyTokens, first.otherDaily)

        // Second read without file changes hits cache.
        let second = AntigravityLocalUsage.read(
            directories: [dir],
            geminiStart: geminiStart,
            otherStart: otherStart,
            dayStart: dayStart,
            calendar: utc,
            cache: cache
        )
        XCTAssertEqual(second, first)
        XCTAssertEqual(cache.stats, AntigravityLocalCacheStats(hits: 1, misses: 1, entryCount: 1))

        // Appending a new step in WAL mode updates -wal size/mtime and invalidates the cache.
        let newTodayTS = UInt64(utcDate(year: 2025, month: 4, day: 8, hour: 16).timeIntervalSince1970)
        try insertBlob(
            db!,
            sql: "INSERT INTO steps (idx, metadata) VALUES (200, ?);",
            data: makeStepMetadata(created: newTodayTS, modelEnum: 10, input: 100, output: 20, cacheRead: 80, responseID: "g-9")
        )
        let third = AntigravityLocalUsage.read(
            directories: [dir],
            geminiStart: geminiStart,
            otherStart: otherStart,
            dayStart: dayStart,
            calendar: utc,
            cache: cache
        )
        XCTAssertEqual(cache.stats, AntigravityLocalCacheStats(hits: 1, misses: 2, entryCount: 1))
        XCTAssertEqual(third.geminiToday, 1480)
        XCTAssertEqual(third.geminiDaily.last?.tokens, 1480)

        // Removing the database file evicts it from the cache on the next scan.
        sqlite3_close(db)
        db = nil
        try FileManager.default.removeItem(at: dbURL)
        let fourth = AntigravityLocalUsage.read(
            directories: [dir],
            geminiStart: geminiStart,
            otherStart: otherStart,
            dayStart: dayStart,
            calendar: utc,
            cache: cache
        )
        XCTAssertEqual(fourth, .empty)
        XCTAssertEqual(cache.stats.entryCount, 0)
    }

    private func utcCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private func utcDate(year: Int, month: Int, day: Int, hour: Int) -> Date {
        let components = DateComponents(
            calendar: utcCalendar(),
            timeZone: TimeZone(secondsFromGMT: 0),
            year: year,
            month: month,
            day: day,
            hour: hour
        )
        return components.date!
    }

    private func insertBlob(_ db: OpaquePointer, sql: String, data: Data) throws {
        var stmt: OpaquePointer?
        XCTAssertEqual(sqlite3_prepare_v2(db, sql, -1, &stmt, nil), SQLITE_OK)
        defer { sqlite3_finalize(stmt) }
        _ = data.withUnsafeBytes { bytes in
            sqlite3_bind_blob(
                stmt,
                1,
                bytes.baseAddress,
                Int32(data.count),
                unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            )
        }
        XCTAssertEqual(sqlite3_step(stmt), SQLITE_DONE)
    }

    private func makeGenMetadata(modelName: String, modelEnum: UInt64, responseID: String) -> Data {
        var usage = Data()
        appendVarintField(1, value: modelEnum, to: &usage)
        appendBytesField(11, data: Data(responseID.utf8), to: &usage)
        var inner = Data()
        appendBytesField(4, data: usage, to: &inner)
        appendBytesField(19, data: Data(modelName.utf8), to: &inner)
        var outer = Data()
        appendBytesField(1, data: inner, to: &outer)
        return outer
    }

    private func makeStepMetadata(
        created: UInt64,
        modelEnum: UInt64,
        input: UInt64,
        output: UInt64,
        cacheRead: UInt64,
        responseID: String
    ) -> Data {
        var ts = Data()
        appendVarintField(1, value: created, to: &ts)
        var usage = Data()
        appendVarintField(1, value: modelEnum, to: &usage)
        appendVarintField(2, value: input, to: &usage)
        appendVarintField(3, value: output, to: &usage)
        appendVarintField(5, value: cacheRead, to: &usage)
        appendBytesField(11, data: Data(responseID.utf8), to: &usage)
        var outer = Data()
        appendBytesField(1, data: ts, to: &outer)
        appendBytesField(9, data: usage, to: &outer)
        return outer
    }

    private func appendVarintField(_ number: UInt64, value: UInt64, to data: inout Data) {
        appendVarint((number << 3) | 0, to: &data)
        appendVarint(value, to: &data)
    }

    private func appendBytesField(_ number: UInt64, data bytes: Data, to out: inout Data) {
        appendVarint((number << 3) | 2, to: &out)
        appendVarint(UInt64(bytes.count), to: &out)
        out.append(bytes)
    }

    private func appendVarint(_ value: UInt64, to data: inout Data) {
        var v = value
        while v >= 0x80 {
            data.append(UInt8((v & 0x7F) | 0x80))
            v >>= 7
        }
        data.append(UInt8(v))
    }
}

private struct MockHTTP: HTTPSending {
    var handler: @Sendable (URLRequest) throws -> HTTPResponse
    func send(_ request: URLRequest) async throws -> HTTPResponse {
        try handler(request)
    }
}
