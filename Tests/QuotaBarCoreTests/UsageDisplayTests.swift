import XCTest
@testable import QuotaBarCore

final class UsageDisplayTests: XCTestCase {
    func testSignedOutKeepsThreeAbbreviations() {
        let labels = MenuBarLabel.placeholders()
        XCTAssertEqual(DisplayUpdate.labels(for: .signedOut).map(\.abbreviation), labels.map(\.abbreviation))
        XCTAssertEqual(DisplayUpdate.labels(for: .signedOut).map(\.percentText), ["—", "—", "—"])
    }

    func testCursorFailureKeepsPreviousCursorAndNewGrok() {
        let previous = sample(cursor: 62, grok: 10, cursorStale: false, grokStale: false)
        var incoming = sample(cursor: 70, grok: 46, cursorStale: false, grokStale: false)
        incoming.cursorModels.percent = nil
        incoming.cursorStale = true
        let merged = DisplayUpdate.failure(previous: previous, incoming: incoming, failedPart: .cursorModels)
        guard case .ready(let snapshot) = merged else { return XCTFail("expected ready") }
        XCTAssertEqual(snapshot.cursorModels.percent, 62)
        XCTAssertTrue(snapshot.cursorStale)
        XCTAssertEqual(snapshot.grokBot.percent, 46)
        XCTAssertFalse(snapshot.grokStale)
    }

    func testUsageRejectionKeepsPreviousSnapshot() {
        let current = sample(cursor: 62, grok: 10, cursorStale: false, grokStale: false)
        let kept = DisplayUpdate.keepingLastSnapshot(current: .ready(current), cached: nil)
        guard case .ready(let snapshot) = kept else { return XCTFail("expected ready") }
        XCTAssertEqual(snapshot.cursorModels.percent, 62)
        XCTAssertTrue(snapshot.cursorStale)
        XCTAssertTrue(snapshot.grokStale)
    }

    func testUsageRejectionWithoutSnapshotIsUnavailable() {
        XCTAssertEqual(DisplayUpdate.keepingLastSnapshot(current: .signedOut, cached: nil), .unavailable)
    }

    func testMergeKeepsPreviousPoolsWhenIncomingHasNoNumbers() {
        let previous = sample(cursor: 62, grok: 10, cursorStale: false, grokStale: false)
        var incoming = sample(cursor: 0, grok: 10, cursorStale: false, grokStale: true)
        incoming.cursorModels = .empty
        incoming.otherModels = .empty
        incoming.periodEnd = Date(timeIntervalSince1970: 2_000)
        let merged = DisplayUpdate.merged(previous: previous, incoming: incoming)
        XCTAssertEqual(merged.cursorModels.percent, 62)
        XCTAssertTrue(merged.cursorStale)
        XCTAssertEqual(merged.grokBot.percent, 10)
        XCTAssertTrue(merged.grokStale)
        XCTAssertEqual(merged.periodEnd, Date(timeIntervalSince1970: 2_000))
    }

    func testMergeKeepsModelRowsWhenIncomingPercentHasNoTokens() {
        var previous = sample(cursor: 2, grok: 2, cursorStale: false, grokStale: false)
        previous.cursorModels.models = [ModelUsage(name: "grok-4.7-high", tokens: 82_523_255)]
        previous.cursorModels.periodTokens = 82_523_255
        previous.cursorModels.todayTokens = 800_000
        var incoming = sample(cursor: 5, grok: 2, cursorStale: false, grokStale: false)
        incoming.cursorModels = ModelPool(percent: 5.7, periodTokens: nil, todayTokens: nil, models: [])
        incoming.otherModels = ModelPool(percent: 0, periodTokens: nil, todayTokens: nil, models: [])
        incoming.periodEnd = Date(timeIntervalSince1970: 5_000)
        let merged = DisplayUpdate.merged(previous: previous, incoming: incoming)
        XCTAssertEqual(merged.cursorModels.percent, 5.7)
        XCTAssertEqual(merged.cursorModels.periodTokens, 82_523_255)
        XCTAssertEqual(merged.cursorModels.todayTokens, 800_000)
        XCTAssertEqual(merged.cursorModels.models.map(\.name), ["grok-4.7-high"])
        XCTAssertEqual(merged.otherModels.percent, 0)
        XCTAssertEqual(merged.otherModels.periodTokens, 500)
        XCTAssertFalse(merged.cursorStale)
    }

    func testMergeReplacesPoolsWhenRenewedPlanHasPercents() {
        let previous = sample(cursor: 62, grok: 10, cursorStale: true, grokStale: true)
        var incoming = sample(cursor: 4, grok: 8, cursorStale: false, grokStale: false)
        incoming.periodEnd = Date(timeIntervalSince1970: 5_000)
        let merged = DisplayUpdate.merged(previous: previous, incoming: incoming)
        XCTAssertEqual(merged.cursorModels.percent, 4)
        XCTAssertFalse(merged.cursorStale)
        XCTAssertEqual(merged.periodEnd, Date(timeIntervalSince1970: 5_000))
    }

    func testPanelRefreshWaitsThirtySeconds() {
        let now = Date(timeIntervalSince1970: 1_000)
        XCTAssertFalse(RefreshPolicy.shouldRefresh(lastSuccess: now.addingTimeInterval(-29), now: now, reason: .panelOpened))
        XCTAssertTrue(RefreshPolicy.shouldRefresh(lastSuccess: now.addingTimeInterval(-30), now: now, reason: .panelOpened))
        XCTAssertTrue(RefreshPolicy.shouldRefresh(lastSuccess: now.addingTimeInterval(-1), now: now, reason: .manual))
        XCTAssertEqual(RefreshPolicy.timerInterval, 300)
        XCTAssertEqual(RefreshPolicy.loginExpiredInterval, 15)
        XCTAssertEqual(RefreshPolicy.timerInterval(for: .loginExpired), 15)
        XCTAssertEqual(RefreshPolicy.timerInterval(for: .signedOut), 300)
        XCTAssertEqual(RefreshPolicy.timerInterval(for: .encryptedLogin), 300)
        XCTAssertEqual(DisplayUpdate.labels(for: .encryptedLogin).map(\.percentText), ["—", "—", "—"])
    }

    private func sample(cursor: Int, grok: Int, cursorStale: Bool, grokStale: Bool) -> UsageSnapshot {
        UsageSnapshot(
            cursorModels: ModelPool(percent: Double(cursor), periodTokens: 1000, todayTokens: 100, models: []),
            otherModels: ModelPool(percent: 20, periodTokens: 500, todayTokens: 50, models: []),
            grokBot: GrokBotUsage(allowance: .included, percent: Double(grok), resetAt: nil),
            fetchedAt: Date(timeIntervalSince1970: 10),
            cursorStale: cursorStale,
            grokStale: grokStale
        )
    }
}
