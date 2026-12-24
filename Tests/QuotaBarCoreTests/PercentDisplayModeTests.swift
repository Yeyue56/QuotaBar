import XCTest
@testable import QuotaBarCore

/// 验证主额度百分比展示模式的持久化、换算边界、三端标签、消费结构占比不变性与四语文案。
final class PercentDisplayModeTests: XCTestCase {
    func testStoreDefaultsToUsedAndPersistsSelection() {
        let suite = "dev.quotabar.percent-mode-tests"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let store = PercentDisplayStore(defaults: defaults)

        XCTAssertEqual(store.load(), .used)
        store.save(.remaining)
        XCTAssertEqual(store.load(), .remaining)
        XCTAssertEqual(defaults.string(forKey: PercentDisplayStore.key), "remaining")

        store.save(.used)
        XCTAssertEqual(store.load(), .used)

        defaults.set("unexpected", forKey: PercentDisplayStore.key)
        XCTAssertEqual(store.load(), .used)
    }

    func testQuotaPercentConversionFormattingAndBounds() {
        XCTAssertEqual(QuotaPercent.format(usedPercent: 62.4, mode: .used), "62.4%")
        XCTAssertEqual(QuotaPercent.format(usedPercent: 62.4, mode: .remaining), "37.6%")
        XCTAssertEqual(QuotaPercent.format(usedPercent: 92.4, mode: .remaining), "7.60%")
        XCTAssertEqual(QuotaPercent.format(usedPercent: 0, mode: .used), "0.00%")
        XCTAssertEqual(QuotaPercent.format(usedPercent: 0, mode: .remaining), "100.0%")
        XCTAssertEqual(QuotaPercent.format(usedPercent: 100, mode: .remaining), "0.00%")

        // 超额时剩余限制为 0%，不出现负剩余；已用保留真实超额数字。
        XCTAssertEqual(QuotaPercent.format(usedPercent: 100.26, mode: .used), "100.3%")
        XCTAssertEqual(QuotaPercent.format(usedPercent: 100.26, mode: .remaining), "0.00%")
        XCTAssertEqual(QuotaPercent.fraction(usedPercent: 100.26, mode: .used) ?? -1, 1.0, accuracy: 0.0001)
        XCTAssertEqual(QuotaPercent.fraction(usedPercent: 100.26, mode: .remaining) ?? -1, 0.0, accuracy: 0.0001)

        // 负值在剩余模式下限制在 100%。
        XCTAssertEqual(QuotaPercent.format(usedPercent: -2, mode: .remaining), "100.0%")
        XCTAssertEqual(QuotaPercent.fraction(usedPercent: -2, mode: .remaining) ?? -1, 1.0, accuracy: 0.0001)

        // 缺失或非有限值统一回退占位。
        XCTAssertNil(QuotaPercent.displayValue(usedPercent: nil, mode: .remaining))
        XCTAssertNil(QuotaPercent.fraction(usedPercent: .nan, mode: .remaining))
        XCTAssertEqual(QuotaPercent.format(usedPercent: .infinity, mode: .remaining), "—")
        XCTAssertEqual(QuotaPercent.format(usedPercent: nil, mode: .used), "—")
    }

    func testAllAgentsMenuBarLabelsFollowMode() {
        let cursorSnapshot = UsageSnapshot(
            cursorModels: ModelPool(percent: 62.4, periodTokens: nil, todayTokens: nil, models: []),
            otherModels: ModelPool(percent: 92.4, periodTokens: nil, todayTokens: nil, models: []),
            grokBot: GrokBotUsage(allowance: .included, percent: 46, resetAt: nil),
            fetchedAt: Date(timeIntervalSince1970: 10),
            cursorStale: false,
            grokStale: false
        )
        let cursorRemaining = DisplayUpdate.labels(for: .ready(cursorSnapshot), mode: .remaining)
        XCTAssertEqual(cursorRemaining.map(\.abbreviation), ["CM", "OM", "GB"])
        XCTAssertEqual(cursorRemaining.map(\.percentText), ["37.6%", "7.60%", "54.0%"])
        XCTAssertEqual(cursorRemaining[0].accessibilityText, "Cursor Models 37.6%")
        XCTAssertEqual(DisplayUpdate.labels(for: .signedOut, mode: .remaining).map(\.percentText), ["—", "—", "—"])

        let gm = AntigravityPool(usedPercent: 14.0, fiveHour: nil, weekly: nil, models: [])
        let cgm = AntigravityPool(usedPercent: 95.5, fiveHour: nil, weekly: nil, models: [])
        XCTAssertEqual(MenuBarLabel.gemini(gm, mode: .used).percentText, "14.0%")
        XCTAssertEqual(MenuBarLabel.gemini(gm, mode: .remaining).percentText, "86.0%")
        XCTAssertEqual(MenuBarLabel.claudeAndGPT(cgm, mode: .remaining).percentText, "4.50%")

        let gptOfficial = GPTSnapshot(
            providerID: "official",
            providerName: "ChatGPT",
            windows: [
                GPTWindow(code: "5H", title: "5 小时", usedPercent: 9, remainingText: "91%", usedText: "9%", resetAt: nil),
                GPTWindow(code: "WK", title: "每周", usedPercent: 40, remainingText: "60%", usedText: "40%", resetAt: nil),
            ],
            creditsText: nil,
            notice: nil,
            fetchedAt: Date(timeIntervalSince1970: 10),
            stale: false
        )
        XCTAssertEqual(GPTMenuLabel.labels(for: .ready(gptOfficial), mode: .used).first?.percentText, "40.0%")
        XCTAssertEqual(GPTMenuLabel.labels(for: .ready(gptOfficial), mode: .remaining).first?.abbreviation, "WK")
        XCTAssertEqual(GPTMenuLabel.labels(for: .ready(gptOfficial), mode: .remaining).first?.percentText, "60.0%")

        // 仅余额的第三方供应商不受百分比模式影响，仍显示余额。
        let gptBalance = GPTSnapshot(
            providerID: "relay-a",
            providerName: "Relay A",
            windows: [
                GPTWindow(code: "BAL", title: "余额", usedPercent: nil, remainingText: "12.35 CNY", usedText: "1.20 CNY", resetAt: nil),
            ],
            creditsText: nil,
            notice: nil,
            fetchedAt: Date(timeIntervalSince1970: 10),
            stale: false
        )
        XCTAssertEqual(GPTMenuLabel.menuValue(for: gptBalance, mode: .used), "12.35 CNY")
        XCTAssertEqual(GPTMenuLabel.menuValue(for: gptBalance, mode: .remaining), "12.35 CNY")
    }

    func testRemainingModeLeavesConsumptionBreakdownUnchanged() {
        let previous = AppLanguageContext.current
        AppLanguageContext.current = .zhHans
        defer { AppLanguageContext.current = previous }

        let pool = ModelPool(
            percent: 62,
            periodTokens: 10_000,
            todayTokens: 2_500,
            models: [
                ModelUsage(name: "claude-sonnet", tokens: 7_500),
                ModelUsage(name: "gpt-5", tokens: 2_500),
            ]
        )
        let panel = PoolPanelCopy.make(pool: pool, isStale: false, mode: .remaining)
        XCTAssertEqual(panel.percentText, "38.0%")
        XCTAssertEqual(panel.todayShareText, "今日 25.0%")
        XCTAssertEqual(panel.rows.map(\.percentText), ["75.0%", "25.0%"])
        XCTAssertEqual(panel.rows[0].fraction, 0.75, accuracy: 0.001)

        let grok = GrokBotUsage(allowance: .included, percent: 46, resetAt: nil)
        XCTAssertEqual(GrokPanelCopy.make(usage: grok, now: Date(), isStale: false, mode: .remaining).percentText, "54.0%")

        let noGrok = GrokBotUsage(allowance: .notIncluded, percent: 46, resetAt: nil)
        XCTAssertEqual(GrokPanelCopy.make(usage: noGrok, now: Date(), isStale: false, mode: .remaining).percentText, "—")
    }

    func testFourLanguagesCoverPercentModeAndCaptions() {
        let previous = AppLanguageContext.current
        defer { AppLanguageContext.current = previous }

        AppLanguageContext.current = .zhHans
        XCTAssertEqual(L10n.text(.percentModeLabel), "百分比显示")
        XCTAssertEqual(L10n.text(.percentModeUsed), "已用百分比")
        XCTAssertEqual(L10n.text(.percentModeRemaining), "剩余百分比")
        XCTAssertEqual(QuotaPercent.periodCaption(mode: .remaining), "本期剩余额度")
        XCTAssertEqual(QuotaPercent.quotaCaption(mode: .remaining), "剩余额度")
        XCTAssertEqual(QuotaPercent.fiveHourCaption(mode: .remaining), "5 小时剩余")

        AppLanguageContext.current = .zhHant
        XCTAssertEqual(L10n.text(.percentModeLabel), "百分比顯示")
        XCTAssertEqual(L10n.text(.percentModeUsed), "已用百分比")
        XCTAssertEqual(L10n.text(.percentModeRemaining), "剩餘百分比")
        XCTAssertEqual(QuotaPercent.periodCaption(mode: .remaining), "本期剩餘額度")
        XCTAssertEqual(QuotaPercent.quotaCaption(mode: .remaining), "剩餘額度")
        XCTAssertEqual(QuotaPercent.fiveHourCaption(mode: .remaining), "5 小時剩餘")

        AppLanguageContext.current = .english
        XCTAssertEqual(L10n.text(.percentModeLabel), "Percentage")
        XCTAssertEqual(L10n.text(.percentModeUsed), "Used")
        XCTAssertEqual(L10n.text(.percentModeRemaining), "Remaining")
        XCTAssertEqual(QuotaPercent.periodCaption(mode: .remaining), "Remaining this period")
        XCTAssertEqual(QuotaPercent.quotaCaption(mode: .remaining), "Remaining")
        XCTAssertEqual(QuotaPercent.fiveHourCaption(mode: .remaining), "Remaining in 5 hours")

        AppLanguageContext.current = .japanese
        XCTAssertEqual(L10n.text(.percentModeLabel), "パーセント表示")
        XCTAssertEqual(L10n.text(.percentModeUsed), "使用済み")
        XCTAssertEqual(L10n.text(.percentModeRemaining), "残り")
        XCTAssertEqual(QuotaPercent.periodCaption(mode: .remaining), "今期の残量")
        XCTAssertEqual(QuotaPercent.quotaCaption(mode: .remaining), "残量")
        XCTAssertEqual(QuotaPercent.fiveHourCaption(mode: .remaining), "5 時間の残量")

        for language in AppLanguage.allCases {
            AppLanguageContext.current = language
            XCTAssertFalse(L10n.text(.percentModeHelp).isEmpty)
        }
    }
}
