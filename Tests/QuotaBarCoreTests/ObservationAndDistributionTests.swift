import Foundation
import XCTest
@testable import QuotaBarCore

final class ObservationAndDistributionTests: XCTestCase {
    override func tearDown() {
        AppLanguageContext.current = .zhHans
        super.tearDown()
    }

    func testModelDistributionCopySwitchesBetweenPeriodAndTodayAndFormatsBreakdown() {
        AppLanguageContext.current = .english
        let periodBreakdown = TokenBreakdown(inputTokens: 1_000, outputTokens: 500, cacheWriteTokens: 0, cacheReadTokens: 3_000)
        let todayBreakdown = TokenBreakdown(inputTokens: 200, outputTokens: 100, cacheWriteTokens: 0, cacheReadTokens: 800)
        let pool = ModelPool(
            percent: 42,
            periodTokens: 5_000,
            todayTokens: 1_100,
            models: [
                ModelUsage(name: "claude-sonnet", tokens: 4_500, breakdown: periodBreakdown),
                ModelUsage(name: "gpt-5", tokens: 500),
            ],
            todayModels: [
                ModelUsage(name: "claude-sonnet", tokens: 1_100, breakdown: todayBreakdown),
            ]
        )

        let periodRows = ModelDistributionCopy.cursorRows(pool: pool, scope: .period)
        XCTAssertEqual(periodRows.count, 2)
        XCTAssertEqual(periodRows[0].name, "claude-sonnet")
        XCTAssertEqual(periodRows[0].percentText, "90.0%")
        XCTAssertEqual(periodRows[0].breakdown, periodBreakdown)
        XCTAssertTrue(periodRows[0].breakdownDetailText?.contains("Cache hit 75.0%") == true)

        let todayRows = ModelDistributionCopy.cursorRows(pool: pool, scope: .today)
        XCTAssertEqual(todayRows.count, 1)
        XCTAssertEqual(todayRows[0].percentText, "100.0%")
        XCTAssertEqual(todayRows[0].breakdown, todayBreakdown)
    }

    func testDisplayUpdateMergedPreservesPeriodStartAndTodayModels() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let end = Date(timeIntervalSince1970: 1_702_592_000)
        let todayModel = ModelUsage(name: "composer-2", tokens: 1_200)
        let previous = UsageSnapshot(
            cursorModels: ModelPool(percent: 10, periodTokens: 10_000, todayTokens: 1_200, models: [todayModel], todayModels: [todayModel]),
            otherModels: .empty,
            grokBot: .unknown,
            fetchedAt: start,
            cursorStale: false,
            grokStale: false,
            periodEnd: end,
            periodStart: start
        )
        let incoming = UsageSnapshot(
            cursorModels: ModelPool(percent: 15, periodTokens: nil, todayTokens: nil, models: [], todayModels: []),
            otherModels: .empty,
            grokBot: .unknown,
            fetchedAt: start.addingTimeInterval(60),
            cursorStale: false,
            grokStale: false,
            periodEnd: nil,
            periodStart: nil
        )

        let merged = DisplayUpdate.merged(previous: previous, incoming: incoming)
        XCTAssertEqual(merged.periodStart, start)
        XCTAssertEqual(merged.periodEnd, end)
        XCTAssertEqual(merged.cursorModels.percent, 15)
        XCTAssertEqual(merged.cursorModels.todayModels, [todayModel])
    }

    func testQuotaObservationBuilderExtractsPoolsAndExpiredVendors() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let reset = now.addingTimeInterval(3_600)
        let cursor = UsageDisplay.ready(UsageSnapshot(
            cursorModels: ModelPool(percent: 99.6, periodTokens: 1_000, todayTokens: 100, models: []),
            otherModels: ModelPool(percent: 20, periodTokens: 500, todayTokens: 50, models: []),
            grokBot: GrokBotUsage(allowance: .notIncluded, percent: nil, resetAt: nil),
            fetchedAt: now,
            cursorStale: false,
            grokStale: false,
            periodEnd: reset
        ))
        let antigravity = AntigravityDisplay.loginExpired
        let gpt = GPTDisplay.ready(GPTSnapshot(
            providerID: "codex",
            providerName: "ChatGPT",
            windows: [GPTWindow(code: "5H", title: "5 Hours", usedPercent: 100, remainingText: "0%", usedText: "100%", resetAt: reset)],
            creditsText: nil,
            notice: nil,
            fetchedAt: now,
            stale: false
        ))

        let built = QuotaObservationBuilder.build(cursor: cursor, antigravity: antigravity, gpt: gpt, now: now)
        XCTAssertEqual(built.expiredVendors, [.antigravity])
        XCTAssertEqual(built.observations.count, 3)
        XCTAssertEqual(built.observations[0].poolKey, QuotaPoolID.cursorModels)
        XCTAssertTrue(built.observations[0].isExhausted)
        XCTAssertFalse(built.observations[1].isExhausted)
        XCTAssertTrue(built.observations[2].isExhausted)
    }

    func testQuotaPacingReferenceAndTooltipMatchUsedAndRemainingModes() {
        AppLanguageContext.current = .zhHans
        let info = QuotaPacingInfo(timeElapsedFraction: 0.6, usedFraction: 0.2, deltaPercent: -40, status: .comfortable)
        XCTAssertEqual(QuotaPacing.referenceText(info, mode: .used), "周期已过 60.0%")
        XCTAssertEqual(QuotaPacing.referenceText(info, mode: .remaining), "周期剩余 40.0%")
        XCTAssertEqual(QuotaPacing.tooltipText(info, mode: .used), "竖线为匀速参考：周期已过 60.0%，当前已用 20.0%")
        XCTAssertEqual(QuotaPacing.tooltipText(info, mode: .remaining), "竖线为匀速参考：周期剩余 40.0%，当前剩余 80.0%")
    }
}
