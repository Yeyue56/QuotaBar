import XCTest
@testable import CGBarStatCore

/// 验证桌面登录优先、配额请求不写回，以及厂商选择的缺省值。
final class AntigravitySessionTests: XCTestCase {
    func testDesktopTokenReadsAccessTokenOnly() throws {
        let json = #"{"token":{"access_token":"desktop-token","refresh_token":"refresh"},"auth_method":"oauth"}"#
        let stored = AntigravityDesktopToken.prefix + Data(json.utf8).base64EncodedString()
        XCTAssertEqual(AntigravityDesktopToken.accessToken(from: stored), "desktop-token")
        XCTAssertNil(AntigravityDesktopToken.accessToken(from: "plain"))
    }

    func testDesktopLoginSkipsIDEAndMissingDesktopFallsBack() {
        var ideReads = 0
        let present = AntigravitySessionResolver.resolve(desktop: .token("desktop", .desktop)) {
            ideReads += 1
            return .token("ide", .ide)
        }
        XCTAssertEqual(present, .token("desktop", .desktop))
        XCTAssertEqual(ideReads, 0)

        let fallback = AntigravitySessionResolver.resolve(desktop: .missing) {
            .token("ide", .ide)
        }
        XCTAssertEqual(fallback, .token("ide", .ide))

        let sealed = AntigravitySessionResolver.resolve(desktop: .sealed) {
            .token("ide", .ide)
        }
        XCTAssertEqual(sealed, .sealed)
    }

    func testSummaryWithWindowDoesNotCallStatus() async throws {
        let http = ScriptedHTTP(responses: [
            HTTPResponse(statusCode: 200, data: summaryJSON),
        ])
        let client = AntigravityUsageClient(http: http)
        let snapshot = try await client.fetch(token: "token", source: .desktop, now: Date(timeIntervalSince1970: 50))
        XCTAssertEqual(http.urls, [AntigravityAPI.summary])
        XCTAssertEqual(snapshot.loginSource, .desktop)
        XCTAssertFalse(snapshot.stale)
        XCTAssertEqual(snapshot.boards.gemini.usedPercent.map(PercentText.format), "62.4%")
        XCTAssertEqual(snapshot.boards.other.models.map(\.name), ["Claude"])
    }

    func testUnauthorizedDoesNotRequestStatus() async {
        let http = ScriptedHTTP(responses: [
            HTTPResponse(statusCode: 401, data: Data()),
        ])
        let client = AntigravityUsageClient(http: http)
        do {
            _ = try await client.fetch(token: "token", source: .ide, now: Date())
            XCTFail("应当拒绝登录")
        } catch UsageClientError.unauthorized {
            XCTAssertEqual(http.urls, [AntigravityAPI.summary])
        } catch {
            XCTFail("意外错误")
        }
    }

    func testMissingWindowFallsBackToStatusOnce() async throws {
        let http = ScriptedHTTP(responses: [
            HTTPResponse(statusCode: 200, data: Data("{}".utf8)),
            HTTPResponse(statusCode: 200, data: summaryJSON),
        ])
        let client = AntigravityUsageClient(http: http)
        _ = try await client.fetch(token: "token", source: .ide, now: Date())
        XCTAssertEqual(http.urls, [AntigravityAPI.summary, AntigravityAPI.status])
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

    private var summaryJSON: Data {
        Data("""
        {"groups":[{"buckets":[{"remainingFraction":0.376,"duration":"18000s","modelIds":["gemini-3.5-flash"],"displayName":"Gemini 3.5 Flash"}],"models":[{"modelId":"claude","displayName":"Claude","usage":4}]}]}
        """.utf8)
    }
}

private final class ScriptedHTTP: HTTPSending, @unchecked Sendable {
    var urls: [URL] = []
    var responses: [HTTPResponse]

    init(responses: [HTTPResponse]) {
        self.responses = responses
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        urls.append(request.url!)
        return responses.removeFirst()
    }
}
