import XCTest
@testable import QuotaBarCore

/// 验证菜单栏卡片显示开关的默认开启、持久化、三端槽位过滤、全隐藏兜底与四语文案。
final class MenuBarVisibilityTests: XCTestCase {
    func testDefaultsToAllVisibleAndPersistsHiddenIDs() {
        let suite = "dev.quotabar.visibility-tests"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let store = MenuBarVisibilityStore(defaults: defaults)

        var visibility = store.load()
        XCTAssertTrue(visibility.hiddenIDs.isEmpty)
        XCTAssertTrue(visibility.isVisible(.cursorModels))
        XCTAssertTrue(visibility.isVisible(.otherModels))
        XCTAssertTrue(visibility.isVisible(.grokBot))
        XCTAssertTrue(visibility.isVisible("gpt:5H:5 小时"))

        visibility.setVisible(false, for: .grokBot)
        visibility.setVisible(false, for: "gpt:WK:每周")
        store.save(visibility)

        let reloaded = store.load()
        XCTAssertFalse(reloaded.isVisible(.grokBot))
        XCTAssertFalse(reloaded.isVisible("gpt:WK:每周"))
        XCTAssertTrue(reloaded.isVisible(.cursorModels))
        XCTAssertEqual(
            defaults.stringArray(forKey: MenuBarVisibilityStore.key),
            ["gpt:WK:每周", "grokBot"]
        )

        var restored = reloaded
        restored.setVisible(true, for: .grokBot)
        store.save(restored)
        XCTAssertTrue(store.load().isVisible(.grokBot))
    }

    func testGPTWindowKeysStayStableAndDeduplicateMatches() {
        let windows = [
            GPTWindow(code: "5H", title: "5 小时", usedPercent: 10, remainingText: "90%", usedText: "10%", resetAt: nil),
            GPTWindow(code: "WK", title: "每周", usedPercent: 40, remainingText: "60%", usedText: "40%", resetAt: nil),
            GPTWindow(code: "5H", title: "5 小时", usedPercent: 25, remainingText: "75%", usedText: "25%", resetAt: nil),
        ]
        XCTAssertEqual(
            GPTWindowKey.keys(for: windows),
            ["gpt:5H:5 小时", "gpt:WK:每周", "gpt:5H:5 小时#2"]
        )
    }

    func testCursorAndAntigravitySlotsFilterAndFallbackWhenAllHidden() {
        let cursorSnapshot = UsageSnapshot(
            cursorModels: ModelPool(percent: 40, periodTokens: nil, todayTokens: nil, models: []),
            otherModels: ModelPool(percent: 70, periodTokens: nil, todayTokens: nil, models: []),
            grokBot: GrokBotUsage(allowance: .included, percent: 20, resetAt: nil),
            fetchedAt: Date(timeIntervalSince1970: 10),
            cursorStale: false,
            grokStale: false
        )
        let agSnapshot = AntigravitySnapshot(
            boards: AntigravityBoards(
                gemini: AntigravityPool(usedPercent: 14, fiveHour: nil, weekly: nil, models: []),
                other: AntigravityPool(usedPercent: 30, fiveHour: nil, weekly: nil, models: [])
            ),
            fetchedAt: Date(timeIntervalSince1970: 10),
            stale: false,
            loginSource: .desktop
        )

        var visibility = MenuBarVisibility()
        visibility.setVisible(false, for: .grokBot)
        let cursorSlots = MenuBarSlotBuilder.slots(
            vendor: .cursor,
            cursor: .ready(cursorSnapshot),
            antigravity: .ready(agSnapshot),
            gpt: .signedOut,
            visibility: visibility,
            mode: .remaining
        )
        XCTAssertEqual(cursorSlots.map(\.kind), [.meter(.cursorModels), .meter(.otherModels)])
        XCTAssertEqual(cursorSlots.map(\.label.percentText), ["60.0%", "30.0%"])

        visibility.setVisible(false, for: .cursorModels)
        visibility.setVisible(false, for: .otherModels)
        let cursorHidden = MenuBarSlotBuilder.slots(
            vendor: .cursor,
            cursor: .ready(cursorSnapshot),
            antigravity: .ready(agSnapshot),
            gpt: .signedOut,
            visibility: visibility
        )
        XCTAssertEqual(cursorHidden.map(\.kind), [.hiddenFallback])
        XCTAssertEqual(cursorHidden.first?.width, 28)

        visibility.setVisible(false, for: .geminiModels)
        let agPartial = MenuBarSlotBuilder.slots(
            vendor: .antigravity,
            cursor: .signedOut,
            antigravity: .ready(agSnapshot),
            gpt: .signedOut,
            visibility: visibility
        )
        XCTAssertEqual(agPartial.map(\.kind), [.meter(.claudeGPTModels)])
        XCTAssertEqual(agPartial.first?.width, 56)

        visibility.setVisible(false, for: .claudeGPTModels)
        let agHidden = MenuBarSlotBuilder.slots(
            vendor: .antigravity,
            cursor: .signedOut,
            antigravity: .ready(agSnapshot),
            gpt: .signedOut,
            visibility: visibility
        )
        XCTAssertEqual(agHidden.map(\.kind), [.hiddenFallback])
    }

    func testGPTSlotsMapPerWindowFilterAndFallback() {
        let official = GPTSnapshot(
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

        var visibility = MenuBarVisibility()
        let both = MenuBarSlotBuilder.slots(
            vendor: .gpt,
            cursor: .signedOut,
            antigravity: .signedOut,
            gpt: .ready(official),
            visibility: visibility,
            mode: .used
        )
        XCTAssertEqual(both.map(\.label.abbreviation), ["5H", "WK"])
        XCTAssertEqual(both.map(\.label.percentText), ["9.00%", "40.0%"])

        visibility.setVisible(false, for: "gpt:5H:5 小时")
        let onlyWeekly = MenuBarSlotBuilder.slots(
            vendor: .gpt,
            cursor: .signedOut,
            antigravity: .signedOut,
            gpt: .ready(official),
            visibility: visibility,
            mode: .remaining
        )
        XCTAssertEqual(onlyWeekly.map(\.kind), [.gptWindow(key: "gpt:WK:每周", index: 1)])
        XCTAssertEqual(onlyWeekly.map(\.label.percentText), ["60.0%"])

        visibility.setVisible(false, for: "gpt:WK:每周")
        let allHidden = MenuBarSlotBuilder.slots(
            vendor: .gpt,
            cursor: .signedOut,
            antigravity: .signedOut,
            gpt: .ready(official),
            visibility: visibility
        )
        XCTAssertEqual(allHidden.map(\.kind), [.hiddenFallback])

        // 仅余额供应商自动扩展宽度，避免币种文字被裁切。
        let balance = GPTSnapshot(
            providerID: "relay-a",
            providerName: "Relay A",
            windows: [
                GPTWindow(code: "BAL", title: "余额", usedPercent: nil, remainingText: "12.35 CNY", usedText: nil, resetAt: nil),
            ],
            creditsText: nil,
            notice: nil,
            fetchedAt: Date(timeIntervalSince1970: 10),
            stale: false
        )
        let balanceSlots = MenuBarSlotBuilder.slots(
            vendor: .gpt,
            cursor: .signedOut,
            antigravity: .signedOut,
            gpt: .ready(balance),
            visibility: MenuBarVisibility()
        )
        XCTAssertEqual(balanceSlots.first?.label.percentText, "12.35 CNY")
        XCTAssertEqual(balanceSlots.first?.width, 68)
    }

    func testSlotFocusSwitchesAndPrunesHiddenSlots() {
        var phases: [MenuBarSlotKind: HoverPhase] = [:]
        phases = SlotFocus.apply(phases: phases, slot: .meter(.cursorModels), event: .clickItem)
        XCTAssertEqual(phases[.meter(.cursorModels)], .pinned)

        phases = SlotFocus.apply(phases: phases, slot: .meter(.grokBot), event: .clickItem)
        XCTAssertEqual(phases[.meter(.cursorModels)], .idle)
        XCTAssertEqual(phases[.meter(.grokBot)], .pinned)

        let pruned = SlotFocus.pruning(phases: phases, keeping: [.meter(.cursorModels)])
        XCTAssertNil(pruned[.meter(.grokBot)])
        XCTAssertEqual(pruned[.meter(.cursorModels)], .idle)
    }

    func testFourLanguagesCoverVisibilityCopy() {
        let previous = AppLanguageContext.current
        defer { AppLanguageContext.current = previous }

        for language in AppLanguage.allCases {
            AppLanguageContext.current = language
            XCTAssertFalse(L10n.text(.menuBarShownHelp).isEmpty)
            XCTAssertFalse(L10n.text(.menuBarHiddenHelp).isEmpty)
            XCTAssertTrue(L10n.format(.menuBarToggleLabel, "Cursor Models").contains("Cursor Models"))
            XCTAssertFalse(L10n.text(.allHiddenTitle).isEmpty)
            XCTAssertFalse(L10n.text(.allHiddenMessage).isEmpty)
        }
    }
}
