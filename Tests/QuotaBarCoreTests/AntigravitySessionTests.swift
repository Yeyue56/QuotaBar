import SQLite3
import XCTest
@testable import QuotaBarCore

/// 验证桌面登录优先、配额请求不写回，以及厂商选择的缺省值。
final class AntigravitySessionTests: XCTestCase {
    func testDesktopTokenReadsAccessTokenOnly() throws {
        let json = #"{"token":{"access_token":"desktop-token","refresh_token":"refresh","expiry":"2026-12-10T00:00:00Z"},"auth_method":"oauth"}"#
        let stored = AntigravityDesktopToken.prefix + Data(json.utf8).base64EncodedString()
        XCTAssertEqual(AntigravityDesktopToken.accessToken(from: stored), "desktop-token")
        XCTAssertNil(AntigravityDesktopToken.accessToken(from: "plain"))
        let parsed = try XCTUnwrap(AntigravityDesktopToken.credential(from: stored))
        XCTAssertEqual(parsed.refreshToken, "refresh")
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        XCTAssertEqual(parsed.expiry, formatter.date(from: "2026-12-10T00:00:00Z"))
    }

    func testDesktopLoginSkipsIDEAndMissingDesktopFallsBack() {
        var ideReads = 0
        let desktop = credential("desktop")
        let ide = credential("ide")
        let present = AntigravitySessionResolver.resolve(desktop: .token(desktop, .desktop)) {
            ideReads += 1
            return .token(ide, .ide)
        }
        XCTAssertEqual(present, .token(desktop, .desktop))
        XCTAssertEqual(ideReads, 0)

        let fallback = AntigravitySessionResolver.resolve(desktop: .missing) {
            .token(ide, .ide)
        }
        XCTAssertEqual(fallback, .token(ide, .ide))

        let sealed = AntigravitySessionResolver.resolve(desktop: .sealed) {
            .token(ide, .ide)
        }
        XCTAssertEqual(sealed, .sealed)
    }

    func testSummaryWithWindowDoesNotCallStatus() async throws {
        let http = ScriptedHTTP(responses: [
            HTTPResponse(statusCode: 200, data: summaryJSON),
            HTTPResponse(statusCode: 200, data: Data("{}".utf8)),
        ])
        let snapshot = try await client(http).fetch(
            credential: credential("token", refresh: "keep", expiry: Date(timeIntervalSince1970: 9_999_999_999)),
            source: .desktop,
            now: Date(timeIntervalSince1970: 50)
        )
        XCTAssertEqual(http.urls, [AntigravityAPI.dailySummary, AntigravityAPI.dailyModels])
        XCTAssertEqual(http.requests.first?.value(forHTTPHeaderField: "User-Agent"), "antigravity/test darwin/arm64")
        XCTAssertEqual(http.requests.first?.value(forHTTPHeaderField: "Authorization"), "Bearer token")
        XCTAssertEqual(snapshot.loginSource, .desktop)
        XCTAssertFalse(snapshot.stale)
        XCTAssertEqual(snapshot.boards.gemini.usedPercent.map(PercentText.format), "62.4%")
        XCTAssertEqual(snapshot.boards.other.models.map(\.name), ["Claude"])
    }

    func testUnauthorizedDoesNotRequestStatus() async {
        let http = ScriptedHTTP(responses: [
            HTTPResponse(statusCode: 401, data: Data()),
            HTTPResponse(statusCode: 401, data: Data()),
        ])
        do {
            _ = try await client(http).fetch(credential: credential("token"), source: .ide, now: Date())
            XCTFail("应当拒绝登录")
        } catch UsageClientError.unauthorized {
            XCTAssertEqual(http.urls, [AntigravityAPI.dailySummary, AntigravityAPI.summary])
        } catch {
            XCTFail("意外错误")
        }
    }

    func testExpiredAccessTokenRefreshesOnceBeforeQuota() async throws {
        let http = ScriptedHTTP(responses: [
            HTTPResponse(statusCode: 200, data: Data(#"{"access_token":"fresh","expires_in":3600}"#.utf8)),
            HTTPResponse(statusCode: 200, data: summaryJSON),
            HTTPResponse(statusCode: 200, data: Data("{}".utf8)),
        ])
        _ = try await client(http).fetch(
            credential: credential("stale", refresh: "stored-refresh", expiry: Date(timeIntervalSince1970: 0)),
            source: .desktop,
            now: Date(timeIntervalSince1970: 10_000)
        )
        XCTAssertEqual(http.urls, [AntigravityAPI.token, AntigravityAPI.dailySummary, AntigravityAPI.dailyModels])
        let body = String(data: http.requests[0].httpBody ?? Data(), encoding: .utf8) ?? ""
        XCTAssertTrue(body.contains("grant_type=refresh_token"))
        XCTAssertTrue(body.contains("refresh_token=stored-refresh"))
        XCTAssertEqual(http.requests[1].value(forHTTPHeaderField: "Authorization"), "Bearer fresh")
    }

    func testRejectedAccessTokenRefreshesOnce() async throws {
        let http = ScriptedHTTP(responses: [
            HTTPResponse(statusCode: 401, data: Data()),
            HTTPResponse(statusCode: 200, data: Data(#"{"access_token":"fresh","expires_in":3600}"#.utf8)),
            HTTPResponse(statusCode: 200, data: summaryJSON),
            HTTPResponse(statusCode: 200, data: Data("{}".utf8)),
        ])
        _ = try await client(http).fetch(
            credential: credential("old", refresh: "stored-refresh"),
            source: .desktop,
            now: Date()
        )
        XCTAssertEqual(http.urls, [AntigravityAPI.dailySummary, AntigravityAPI.token, AntigravityAPI.dailySummary, AntigravityAPI.dailyModels])
        XCTAssertEqual(http.requests[2].value(forHTTPHeaderField: "Authorization"), "Bearer fresh")
    }

    func testBucketIdentifiersSplitTheTwoPools() async throws {
        let json = Data("""
        {"groups":[{"buckets":[{"bucketId":"gemini-5h","displayName":"Five Hour Limit","remainingFraction":0.376,"resetTime":"2026-12-10T12:00:00Z"},{"bucketId":"gemini-weekly","displayName":"Weekly Limit","remainingFraction":0.9}]},{"buckets":[{"bucketId":"3p-5h","displayName":"Five Hour Limit","remainingFraction":0.5},{"bucketId":"3p-weekly","displayName":"Weekly Limit","remainingFraction":0.8}]}]}
        """.utf8)
        let http = ScriptedHTTP(responses: [
            HTTPResponse(statusCode: 200, data: json),
            HTTPResponse(statusCode: 200, data: Data("{}".utf8)),
        ])
        let snapshot = try await client(http).fetch(credential: credential("token"), source: .desktop, now: Date())
        XCTAssertEqual(snapshot.boards.gemini.usedPercent.map(PercentText.format), "62.4%")
        XCTAssertEqual(snapshot.boards.other.usedPercent.map(PercentText.format), "50.0%")
        XCTAssertEqual(snapshot.boards.gemini.weekly?.remainingFraction, 0.9)
        XCTAssertEqual(snapshot.boards.other.weekly?.remainingFraction, 0.8)
        XCTAssertTrue(snapshot.boards.gemini.models.isEmpty)
        XCTAssertTrue(snapshot.boards.other.models.isEmpty)
    }

    func testMissingWindowFallsBackToStatusOnce() async throws {
        let http = ScriptedHTTP(responses: [
            HTTPResponse(statusCode: 200, data: Data("{}".utf8)),
            HTTPResponse(statusCode: 200, data: summaryJSON),
            HTTPResponse(statusCode: 200, data: Data("{}".utf8)),
        ])
        _ = try await client(http).fetch(credential: credential("token"), source: .ide, now: Date())
        XCTAssertEqual(http.urls, [AntigravityAPI.dailySummary, AntigravityAPI.dailyStatus, AntigravityAPI.dailyModels])
    }

    func testHubUserAgentAndModelCatalogFillGemini() async throws {
        XCTAssertEqual(
            AntigravityClientStamp.userAgent(version: "2.39.0"),
            "antigravity/hub/2.39.0 (aidev_client; os_type=darwin; arch=arm64)"
        )
        let summary = Data("""
        {"groups":[{"displayName":"Claude and GPT models","buckets":[{"bucketId":"3p-5h","window":"5h","remainingFraction":0.5}]}]}
        """.utf8)
        let catalog = Data("""
        {"models":{"gemini-3-pro":{"displayName":"Gemini 3 Pro","quotaInfo":{"remainingFraction":0.376,"resetTime":"2026-12-10T12:00:00Z"},"totalTokenCount":1200},"claude-opus":{"displayName":"Claude Opus","quotaInfo":{"remainingFraction":0.2},"usage":300},"hidden":{"displayName":"Hidden","isInternal":true,"quotaInfo":{"remainingFraction":0.1}}}}
        """.utf8)
        let http = ScriptedHTTP(responses: [
            HTTPResponse(statusCode: 200, data: summary),
            HTTPResponse(statusCode: 200, data: catalog),
        ])
        let snapshot = try await client(http).fetch(credential: credential("token"), source: .desktop, now: Date())
        XCTAssertEqual(snapshot.boards.gemini.usedPercent.map(PercentText.format), "62.4%")
        XCTAssertEqual(snapshot.boards.other.usedPercent.map(PercentText.format), "50.0%")
        let gemini = AntigravityPanelCopy.modelRows(models: snapshot.boards.gemini.models)
        let other = AntigravityPanelCopy.modelRows(models: snapshot.boards.other.models)
        XCTAssertEqual(gemini.map(\.name), ["Gemini 3 Pro"])
        XCTAssertTrue(gemini[0].showsBar)
        XCTAssertEqual(gemini[0].amountText, "1.2K")
        XCTAssertEqual(other.map(\.name), ["Claude Opus"])
        XCTAssertEqual(other[0].amountText, "300")
        XCTAssertTrue(other[0].showsBar)
    }

    func testLocalConversationUsageReadsProtobufDeduplicatesAndSplitsPools() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ag-local-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let dbURL = dir.appendingPathComponent("conv.db")
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(dbURL.path, &db), SQLITE_OK)
        defer { sqlite3_close(db) }
        XCTAssertEqual(sqlite3_exec(db, "CREATE TABLE gen_metadata (idx INTEGER PRIMARY KEY, data BLOB);", nil, nil, nil), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, "CREATE TABLE steps (idx INTEGER PRIMARY KEY, metadata BLOB);", nil, nil, nil), SQLITE_OK)

        // gen_metadata: resp-1 -> gemini-4-neon (enum 10), resp-2 -> claude-opus (enum 20)
        try insertBlob(db!, sql: "INSERT INTO gen_metadata (idx, data) VALUES (0, ?);", data: makeGenMetadata(modelName: "gemini-4-neon", modelEnum: 10, responseID: "resp-1"))
        try insertBlob(db!, sql: "INSERT INTO gen_metadata (idx, data) VALUES (1, ?);", data: makeGenMetadata(modelName: "claude-opus", modelEnum: 20, responseID: "resp-2"))

        let geminiStart = Date(timeIntervalSince1970: 1_000_000)
        let otherStart = Date(timeIntervalSince1970: 1_500_000)
        // Before geminiStart: ignored
        try insertBlob(db!, sql: "INSERT INTO steps (idx, metadata) VALUES (0, ?);", data: makeStepMetadata(created: 900_000, modelEnum: 10, input: 999, output: 1, cacheRead: 0, responseID: "resp-old"))
        // Within GM weekly cycle: gemini-4-neon = 1000 + 200 + 300 = 1500
        try insertBlob(db!, sql: "INSERT INTO steps (idx, metadata) VALUES (1, ?);", data: makeStepMetadata(created: 1_200_000, modelEnum: 10, input: 1000, output: 200, cacheRead: 300, responseID: "resp-1"))
        // Duplicate step for same responseID: ignored
        try insertBlob(db!, sql: "INSERT INTO steps (idx, metadata) VALUES (2, ?);", data: makeStepMetadata(created: 1_200_005, modelEnum: 10, input: 1000, output: 200, cacheRead: 300, responseID: "resp-1"))
        // Before CGM weekly cycle (between geminiStart and otherStart): ignored for CGM
        try insertBlob(db!, sql: "INSERT INTO steps (idx, metadata) VALUES (3, ?);", data: makeStepMetadata(created: 1_300_000, modelEnum: 20, input: 888, output: 0, cacheRead: 0, responseID: "resp-2-old"))
        // Within CGM weekly cycle: claude-opus = 500 + 100 + 400 = 1000
        try insertBlob(db!, sql: "INSERT INTO steps (idx, metadata) VALUES (4, ?);", data: makeStepMetadata(created: 1_600_000, modelEnum: 20, input: 500, output: 100, cacheRead: 400, responseID: "resp-2"))

        let local = AntigravityLocalUsage.read(
            directories: [dir],
            geminiStart: geminiStart,
            otherStart: otherStart,
            dayStart: Date(timeIntervalSince1970: 1_500_000)
        )
        let merged = AntigravityLocalUsage.apply(local, to: AntigravityBoards(gemini: .empty, other: .empty))
        XCTAssertEqual(merged.gemini.periodTokens, 1500)
        XCTAssertEqual(merged.gemini.todayTokens, 0)
        XCTAssertEqual(merged.gemini.models.map(\.name), ["gemini-4-neon"])
        XCTAssertEqual(merged.other.periodTokens, 1000)
        XCTAssertEqual(merged.other.todayTokens, 1000)
        XCTAssertEqual(merged.other.models.map(\.name), ["claude-opus"])
        XCTAssertEqual(AntigravityPanelCopy.resetText(now: geminiStart, resetAt: nil, remainingFraction: 1.0), "未开始计时")
    }

    func testCycleTextCollapsesCloseWeeklyResets() {
        let now = Date(timeIntervalSince1970: 0)
        let sooner = Date(timeIntervalSince1970: 3600)
        let close = Date(timeIntervalSince1970: 4200)
        XCTAssertEqual(
            AntigravitySummaryCopy.cycleText(now: now, geminiReset: close, otherReset: sooner),
            "1小时0分钟后重置"
        )
        let distant = Date(timeIntervalSince1970: 3 * 86_400)
        XCTAssertEqual(
            AntigravitySummaryCopy.cycleText(now: now, geminiReset: sooner, otherReset: distant),
            "GM 1小时0分钟 · CGM 3天0小时"
        )
        XCTAssertNil(AntigravitySummaryCopy.splitEntries(now: now, geminiReset: close, otherReset: sooner))
        XCTAssertEqual(
            AntigravitySummaryCopy.splitEntries(now: now, geminiReset: sooner, otherReset: distant),
            [
                AntigravityCycleEntry(code: "GM", text: "1小时0分钟"),
                AntigravityCycleEntry(code: "CGM", text: "3天0小时"),
            ]
        )
        XCTAssertEqual(AntigravitySummaryCopy.cycleText(now: now, geminiReset: nil, otherReset: nil), "—")
    }

    func testVendorDefaultsToCursorAndCachedAntigravityIsStale() throws {
        let defaults = UserDefaults(suiteName: "AntigravitySessionTests")!
        defaults.removePersistentDomain(forName: "AntigravitySessionTests")
        XCTAssertEqual(VendorSelectionStore(defaults: defaults).load(), .cursor)
        VendorSelectionStore(defaults: defaults).save(.antigravity)
        XCTAssertEqual(VendorSelectionStore(defaults: defaults).load(), .antigravity)

        let snapshot = AntigravitySnapshot(
            boards: AntigravityBoards(gemini: .empty, other: .empty),
            fetchedAt: Date(timeIntervalSince1970: 10),
            stale: false,
            loginSource: .desktop
        )
        let store = AntigravitySnapshotStore(defaults: defaults)
        store.save(snapshot)
        let loaded = try XCTUnwrap(store.load())
        XCTAssertTrue(loaded.stale)
        XCTAssertEqual(loaded.loginSource, .desktop)
    }

    private func client(_ http: ScriptedHTTP) -> AntigravityUsageClient {
        AntigravityUsageClient(http: http, userAgent: "antigravity/test darwin/arm64")
    }

    func testRunningHubSuppliesQuotaWithoutCloud() async throws {
        let http = ScriptedHTTP(responses: [
            HTTPResponse(statusCode: 200, data: Data("""
            {"response":{"groups":[{"displayName":"Gemini Models","buckets":[{"bucketId":"gemini-5h","window":"5h","remainingFraction":0.5,"resetTime":"2026-12-16T00:00:00Z"}]}]}}
            """.utf8)),
        ])
        let endpoint = AntigravityHubEndpoint(
            url: URL(string: "http://127.0.0.1:9/exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary")!,
            csrfToken: "csrf-test"
        )
        let client = AntigravityUsageClient(http: http, userAgent: "test", hubLookup: { endpoint })
        let snapshot = try await client.fetch(credential: credential(""), source: .desktop, now: Date(timeIntervalSince1970: 0))
        XCTAssertEqual(http.urls.count, 1)
        XCTAssertEqual(http.requests[0].value(forHTTPHeaderField: "x-codeium-csrf-token"), "csrf-test")
        XCTAssertEqual(snapshot.boards.gemini.fiveHour?.remainingFraction, 0.5)
    }

    func testHubDiscoveryKeepsTheLiveServer() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("quotabar-hub-\(UUID().uuidString)", isDirectory: true)
        let daemon = root.appendingPathComponent(".gemini/antigravity/daemon", isDirectory: true)
        try FileManager.default.createDirectory(at: daemon, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let stale = daemon.appendingPathComponent("hub_1.json")
        let live = daemon.appendingPathComponent("hub_2.json")
        try Data(#"{"pid":999999,"httpPort":1,"csrfToken":"stale"}"#.utf8).write(to: stale)
        try Data(#"{"pid":\#(ProcessInfo.processInfo.processIdentifier),"httpPort":49636,"csrfToken":"live"}"#.utf8).write(to: live)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: stale.path)
        let endpoint = try XCTUnwrap(AntigravityHubDiscovery.current(home: root.path))
        XCTAssertEqual(endpoint.url.port, 49636)
        XCTAssertEqual(endpoint.csrfToken, "live")
    }

    private func credential(_ access: String, refresh: String? = nil, expiry: Date? = nil) -> AntigravityCredential {
        AntigravityCredential(accessToken: access, refreshToken: refresh, expiry: expiry)
    }

    private func insertBlob(_ db: OpaquePointer, sql: String, data: Data) throws {
        var stmt: OpaquePointer?
        XCTAssertEqual(sqlite3_prepare_v2(db, sql, -1, &stmt, nil), SQLITE_OK)
        defer { sqlite3_finalize(stmt) }
        _ = data.withUnsafeBytes { bytes in
            sqlite3_bind_blob(stmt, 1, bytes.baseAddress, Int32(data.count), unsafeBitCast(-1, to: sqlite3_destructor_type.self))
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

    private func makeStepMetadata(created: UInt64, modelEnum: UInt64, input: UInt64, output: UInt64, cacheRead: UInt64, responseID: String) -> Data {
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

    private var summaryJSON: Data {
        Data("""
        {"groups":[{"buckets":[{"remainingFraction":0.376,"duration":"18000s","modelIds":["gemini-3.5-flash"],"displayName":"Gemini 3.5 Flash"}],"models":[{"modelId":"claude","displayName":"Claude","usage":4}]}]}
        """.utf8)
    }
}

private final class ScriptedHTTP: HTTPSending, @unchecked Sendable {
    var urls: [URL] = []
    var requests: [URLRequest] = []
    var responses: [HTTPResponse]

    init(responses: [HTTPResponse]) {
        self.responses = responses
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        requests.append(request)
        urls.append(request.url!)
        return responses.removeFirst()
    }
}
