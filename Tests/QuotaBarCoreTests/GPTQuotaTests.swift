import SQLite3
import XCTest
@testable import QuotaBarCore

/// 验证 GPT 在未打开用量查询、切换供应商和官方窗口解析时的行为。
final class GPTQuotaTests: XCTestCase {
    func testDisabledUsageQueryDoesNotCallTheNetwork() async {
        let directory = temporaryDirectory()
        defer { remove(directory) }
        let database = directory.appendingPathComponent("cc-switch.db")
        insertProvider(
            database: database,
            id: "relay-a",
            name: "Relay A",
            current: true,
            settings: thirdPartySettings(base: "https://example.com/v1"),
            meta: #"{"usage_script":{"enabled":false}}"#
        )
        let http = RecordingHTTP { _ in
            XCTFail("disabled usage query must not send a request")
            return HTTPResponse(statusCode: 500, data: Data())
        }
        let client = GPTUsageClient(http: http, reader: reader(directory: directory, database: database))
        let result = await client.fetch(now: Date(timeIntervalSince1970: 1_800_000_000))
        guard case .ready(let snapshot) = result.display else {
            return XCTFail("expected a notice")
        }
        XCTAssertEqual(snapshot.providerID, "relay-a")
        XCTAssertEqual(snapshot.notice, .usageQueryDisabled)
        XCTAssertTrue(snapshot.windows.isEmpty)
        XCTAssertTrue(http.requests.isEmpty)
    }

    func testSwitchingProviderReplacesThePreviousQuota() async {
        let directory = temporaryDirectory()
        defer { remove(directory) }
        let database = directory.appendingPathComponent("cc-switch.db")
        insertProvider(
            database: database,
            id: "relay-a",
            name: "Relay A",
            current: true,
            settings: thirdPartySettings(base: "https://example.com/v1"),
            meta: usageMeta(base: "https://example.com", path: "/v1/usage")
        )
        insertProvider(
            database: database,
            id: "relay-b",
            name: "Relay B",
            current: false,
            settings: thirdPartySettings(base: "https://example.org/v1"),
            meta: usageMeta(base: "https://example.org", path: "/v1/usage")
        )
        let http = RecordingHTTP { request in
            let host = request.url?.host
            let body = host == "example.org"
                ? #"{"data":{"available":{"amount":4},"currency":"CNY"}}"#
                : #"{"data":{"available":{"amount":80},"currency":"CNY"}}"#
            return HTTPResponse(statusCode: 200, data: Data(body.utf8))
        }
        let client = GPTUsageClient(http: http, reader: reader(directory: directory, database: database))
        let first = await client.fetch(now: Date(timeIntervalSince1970: 1_800_000_000))
        setCurrent(database: database, id: "relay-b")
        let second = await client.fetch(now: Date(timeIntervalSince1970: 1_800_000_100))
        guard case .ready(let before) = first.display, case .ready(let after) = second.display else {
            return XCTFail("expected both providers to load")
        }
        XCTAssertEqual(before.providerID, "relay-a")
        XCTAssertEqual(before.windows.first?.remainingText, "80.00 CNY")
        XCTAssertEqual(after.providerID, "relay-b")
        XCTAssertEqual(after.windows.first?.remainingText, "4.00 CNY")
        XCTAssertEqual(http.requests.map { $0.url?.host }, ["example.com", "example.org"])
        let kept = GPTDisplayUpdate.applying(
            previous: .ready(before),
            result: GPTFetchResult(providerID: "relay-b", display: .unavailable)
        )
        XCTAssertEqual(kept, .unavailable)
        let stale = GPTDisplayUpdate.applying(
            previous: .ready(before),
            result: GPTFetchResult(providerID: "relay-a", display: .unavailable)
        )
        guard case .ready(let staleSnapshot) = stale else {
            return XCTFail("same provider keeps the previous numbers")
        }
        XCTAssertTrue(staleSnapshot.stale)
        XCTAssertEqual(staleSnapshot.providerID, "relay-a")
    }

    func testOfficialWindowsKeepTheirDurations() {
        let body = """
        {"plan_type":"plus","rate_limit":{"primary_window":{"used_percent":9,"limit_window_seconds":18000,"reset_at":1800003600},"secondary_window":{"used_percent":40,"limit_window_seconds":604800,"reset_at":1800600000}},"credits":{"balance":"$4.20"}}
        """
        let snapshot = GPTQuotaParser.official(
            data: Data(body.utf8),
            now: Date(timeIntervalSince1970: 1_800_000_000),
            providerID: "official",
            providerName: "ChatGPT"
        )
        XCTAssertEqual(snapshot?.windows.map(\.code), ["5H", "WK"])
        XCTAssertEqual(snapshot?.windows.map(\.title), ["5 小时", "每周"])
        XCTAssertEqual(snapshot?.windows.first?.usedPercent, 9)
        XCTAssertEqual(snapshot?.windows.first?.remainingText, "91%")
        XCTAssertEqual(snapshot?.creditsText, "$4.20")
        XCTAssertEqual(GPTMenuLabel.menuCode(for: snapshot!), "WK")
        XCTAssertEqual(GPTMenuLabel.menuValue(for: snapshot!), "40.0%")
    }

    func testThirdPartyBalanceKeepsTwoDecimalPlaces() {
        let body = #"{"data":{"available":{"amount":12.345},"currency":"CNY","today":{"cost":1.2}}}"#
        let snapshot = GPTQuotaParser.thirdParty(
            data: Data(body.utf8),
            now: Date(timeIntervalSince1970: 1_800_000_000),
            providerID: "relay-a",
            providerName: "Relay A"
        )
        XCTAssertEqual(snapshot?.windows.first?.remainingText, "12.35 CNY")
        XCTAssertEqual(snapshot?.windows.first?.usedText, "1.20 CNY")
        XCTAssertEqual(GPTAmount.balance(1000.1), "1000.10")
    }

    func testStaticUsageURLStaysOnTheProviderHost() {
        let base = URL(string: "https://example.com")!
        let script = #"({request:{url:"{{baseUrl}}/v1/usage",method:"GET"}})"#
        XCTAssertEqual(GPTUsageScript.resolve(code: script, base: base)?.absoluteString, "https://example.com/v1/usage")
        let foreign = #"({request:{url:"https://evil.example/v1/usage"}})"#
        XCTAssertNil(GPTUsageScript.resolve(code: foreign, base: base))
        XCTAssertNil(GPTProviderConfig.httpsURL("http://example.com/v1"))
    }

    func testCursorOrderIsUnchanged() {
        XCTAssertEqual(MeterOrder.visualOrder(for: .cursor), [.cursorModels, .otherModels, .grokBot])
        XCTAssertEqual(MeterOrder.visualOrder(for: .antigravity), [.geminiModels, .claudeGPTModels])
        XCTAssertEqual(MeterOrder.visualOrder(for: .gpt), [.gpt])
    }

    private func reader(directory: URL, database: URL) -> GPTSessionReader {
        GPTSessionReader(paths: GPTSessionPaths(
            database: database,
            codexAuth: directory.appendingPathComponent("missing-auth.json"),
            oauthAuth: directory.appendingPathComponent("missing-oauth.json"),
            loginStash: directory.appendingPathComponent("missing-stash.json")
        ))
    }

    private func thirdPartySettings(base: String) -> String {
        json([
            "auth": ["OPENAI_API_KEY": "test-api-key"],
            "config": "base_url = \"\(base)\"",
        ])
    }

    private func usageMeta(base: String, path: String) -> String {
        json([
            "usage_script": [
                "enabled": true,
                "baseUrl": base,
                "code": "url: \"{{baseUrl}}\(path)\"",
            ],
        ])
    }

    private func json(_ object: [String: Any]) -> String {
        let data = try! JSONSerialization.data(withJSONObject: object)
        return String(decoding: data, as: UTF8.self)
    }

    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    private func remove(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    private func insertProvider(
        database: URL,
        id: String,
        name: String,
        current: Bool,
        settings: String,
        meta: String
    ) {
        try? FileManager.default.createDirectory(at: database.deletingLastPathComponent(), withIntermediateDirectories: true)
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(database.path, &db), SQLITE_OK)
        defer { sqlite3_close(db) }
        let create = """
        CREATE TABLE IF NOT EXISTS providers (
          id TEXT, app_type TEXT, name TEXT, settings_config TEXT, category TEXT, meta TEXT, is_current INTEGER
        )
        """
        XCTAssertEqual(sqlite3_exec(db, create, nil, nil, nil), SQLITE_OK)
        let sql = """
        INSERT INTO providers (id, app_type, name, settings_config, category, meta, is_current)
        VALUES ('\(id)', 'codex', '\(name)', '\(settings.replacingOccurrences(of: "'", with: "''"))', NULL, '\(meta.replacingOccurrences(of: "'", with: "''"))', \(current ? 1 : 0))
        """
        XCTAssertEqual(sqlite3_exec(db, sql, nil, nil, nil), SQLITE_OK)
    }

    private func setCurrent(database: URL, id: String) {
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(database.path, &db), SQLITE_OK)
        defer { sqlite3_close(db) }
        XCTAssertEqual(sqlite3_exec(db, "UPDATE providers SET is_current = 0", nil, nil, nil), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, "UPDATE providers SET is_current = 1 WHERE id = '\(id)'", nil, nil, nil), SQLITE_OK)
    }
}

private final class RecordingHTTP: HTTPSending, @unchecked Sendable {
    var requests: [URLRequest] = []
    var handler: @Sendable (URLRequest) -> HTTPResponse
    init(handler: @escaping @Sendable (URLRequest) -> HTTPResponse) {
        self.handler = handler
    }
    func send(_ request: URLRequest) async throws -> HTTPResponse {
        requests.append(request)
        return handler(request)
    }
}
