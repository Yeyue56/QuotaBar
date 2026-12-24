import XCTest
@testable import QuotaBarCore

/// 验证状态栏在额度耗尽（已用 >= 99.5% 或剩余 <= 0.5%）时的紧凑倒计时格式与多窗口阻塞/最快刷新规则。
final class MenuBarResetDisplayTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testThresholdMatches99Point5UsedAnd0Point5Remaining() {
        XCTAssertFalse(QuotaDepletion.isExhausted(usedPercent: 99.49))
        XCTAssertTrue(QuotaDepletion.isExhausted(usedPercent: 99.5))
        XCTAssertTrue(QuotaDepletion.isExhausted(usedPercent: 100.3))
        XCTAssertFalse(QuotaDepletion.isExhausted(usedPercent: nil))
        XCTAssertFalse(QuotaDepletion.isExhausted(usedPercent: .nan))

        XCTAssertFalse(QuotaDepletion.isExhausted(remainingFraction: 0.0051))
        XCTAssertTrue(QuotaDepletion.isExhausted(remainingFraction: 0.005))
        XCTAssertTrue(QuotaDepletion.isExhausted(remainingFraction: 0.0))
        XCTAssertFalse(QuotaDepletion.isExhausted(remainingFraction: nil))
        XCTAssertFalse(QuotaDepletion.isExhausted(remainingFraction: -0.1))
    }

    func testCompactCountdownFormatsAdaptiveUnitsAndGraceWindow() {
        XCTAssertNil(CompactCountdown.text(now: now, resetAt: nil))
        XCTAssertEqual(CompactCountdown.text(now: now, resetAt: now.addingTimeInterval(1)), "1m")
        XCTAssertEqual(CompactCountdown.text(now: now, resetAt: now.addingTimeInterval(10 * 60)), "10m")
        XCTAssertEqual(CompactCountdown.text(now: now, resetAt: now.addingTimeInterval(59 * 60)), "59m")
        XCTAssertEqual(CompactCountdown.text(now: now, resetAt: now.addingTimeInterval(59 * 60 + 1)), "1h")
        XCTAssertEqual(CompactCountdown.text(now: now, resetAt: now.addingTimeInterval(3600)), "1h")
        XCTAssertEqual(CompactCountdown.text(now: now, resetAt: now.addingTimeInterval(90 * 60)), "1h30m")
        XCTAssertEqual(CompactCountdown.text(now: now, resetAt: now.addingTimeInterval(23 * 3600 + 59 * 60)), "23h59m")
        XCTAssertEqual(CompactCountdown.text(now: now, resetAt: now.addingTimeInterval(24 * 3600)), "1d")
        XCTAssertEqual(CompactCountdown.text(now: now, resetAt: now.addingTimeInterval(26 * 3600)), "1d2h")
        XCTAssertEqual(CompactCountdown.text(now: now, resetAt: now.addingTimeInterval((9 * 24 + 4) * 3600)), "9d4h")

        // 刚过刷新点 60 秒内显示 0m；超过 60 秒回退 nil，防止离线缓存卡死在 0m。
        XCTAssertEqual(CompactCountdown.text(now: now, resetAt: now.addingTimeInterval(-30)), "0m")
        XCTAssertNil(CompactCountdown.text(now: now, resetAt: now.addingTimeInterval(-61)))
    }

    func testAntigravityMultiWindowRulesCoverSoonestAndWeeklyBlocking() {
        // 1. 仅 5h 耗尽，5h 剩 1h、周刷新剩 10m -> 取最快刷新 10m
        let fasterWeekly = AntigravityPool(
            usedPercent: 100,
            fiveHour: QuotaWindow(remainingFraction: 0.0, remainingAmount: nil, resetAt: now.addingTimeInterval(3600)),
            weekly: QuotaWindow(remainingFraction: 0.4, remainingAmount: nil, resetAt: now.addingTimeInterval(10 * 60)),
            models: []
        )
        XCTAssertEqual(
            CompactCountdown.text(now: now, resetAt: QuotaDepletion.antigravityResetAt(pool: fasterWeekly, now: now)),
            "10m"
        )

        // 2. 仅 5h 耗尽，5h 剩 1h、周刷新剩 3d -> 取 1h
        let slowerWeekly = AntigravityPool(
            usedPercent: 99.6,
            fiveHour: QuotaWindow(remainingFraction: 0.004, remainingAmount: nil, resetAt: now.addingTimeInterval(3600)),
            weekly: QuotaWindow(remainingFraction: 0.4, remainingAmount: nil, resetAt: now.addingTimeInterval(3 * 86_400)),
            models: []
        )
        XCTAssertEqual(
            CompactCountdown.text(now: now, resetAt: QuotaDepletion.antigravityResetAt(pool: slowerWeekly, now: now)),
            "1h"
        )

        // 3. 周配额耗尽，即便 5h 剩 85% 仍无法使用 -> 显示周配额刷新时间 2d5h
        let weeklyBlocked = AntigravityPool(
            usedPercent: 15,
            fiveHour: QuotaWindow(remainingFraction: 0.85, remainingAmount: nil, resetAt: now.addingTimeInterval(3 * 3600)),
            weekly: QuotaWindow(remainingFraction: 0.004, remainingAmount: nil, resetAt: now.addingTimeInterval((2 * 24 + 5) * 3600)),
            models: []
        )
        XCTAssertEqual(
            CompactCountdown.text(now: now, resetAt: QuotaDepletion.antigravityResetAt(pool: weeklyBlocked, now: now)),
            "2d5h"
        )

        // 4. 5h 与周配额同时耗尽 -> 受周配额阻塞，显示周配额刷新时间
        let bothBlocked = AntigravityPool(
            usedPercent: 100,
            fiveHour: QuotaWindow(remainingFraction: 0, remainingAmount: nil, resetAt: now.addingTimeInterval(3600)),
            weekly: QuotaWindow(remainingFraction: 0, remainingAmount: nil, resetAt: now.addingTimeInterval((2 * 24 + 5) * 3600)),
            models: []
        )
        XCTAssertEqual(
            CompactCountdown.text(now: now, resetAt: QuotaDepletion.antigravityResetAt(pool: bothBlocked, now: now)),
            "2d5h"
        )

        // 5. 周时间戳已过期时忽略它，不覆盖有效的 5h 刷新时间
        let staleWeekly = AntigravityPool(
            usedPercent: 100,
            fiveHour: QuotaWindow(remainingFraction: 0, remainingAmount: nil, resetAt: now.addingTimeInterval(45 * 60)),
            weekly: QuotaWindow(remainingFraction: 0.5, remainingAmount: nil, resetAt: now.addingTimeInterval(-300)),
            models: []
        )
        XCTAssertEqual(
            CompactCountdown.text(now: now, resetAt: QuotaDepletion.antigravityResetAt(pool: staleWeekly, now: now)),
            "45m"
        )

        // 6. 5h 缺刷新时间且周刷新远在 6 天后 -> 不借用误导性的 6d，返回 nil 回退百分比
        let missingFiveHourReset = AntigravityPool(
            usedPercent: 100,
            fiveHour: QuotaWindow(remainingFraction: 0, remainingAmount: nil, resetAt: nil),
            weekly: QuotaWindow(remainingFraction: 0.5, remainingAmount: nil, resetAt: now.addingTimeInterval(6 * 86_400)),
            models: []
        )
        XCTAssertNil(QuotaDepletion.antigravityResetAt(pool: missingFiveHourReset, now: now))

        // 7. 5h 缺刷新时间但周刷新就在 10m 内 -> 可安全借用 10m
        let imminentWeekly = AntigravityPool(
            usedPercent: 100,
            fiveHour: QuotaWindow(remainingFraction: 0, remainingAmount: nil, resetAt: nil),
            weekly: QuotaWindow(remainingFraction: 0.5, remainingAmount: nil, resetAt: now.addingTimeInterval(10 * 60)),
            models: []
        )
        XCTAssertEqual(
            CompactCountdown.text(now: now, resetAt: QuotaDepletion.antigravityResetAt(pool: imminentWeekly, now: now)),
            "10m"
        )
    }

    func testCursorSlotsReplaceExhaustedPoolsWithCountdownInBothModes() {
        let snapshot = UsageSnapshot(
            cursorModels: ModelPool(percent: 40.4, periodTokens: nil, todayTokens: nil, models: []),
            otherModels: ModelPool(percent: 99.6, periodTokens: nil, todayTokens: nil, models: []),
            grokBot: GrokBotUsage(allowance: .included, percent: 100, resetAt: now.addingTimeInterval(23 * 3600 + 59 * 60)),
            fetchedAt: now,
            cursorStale: false,
            grokStale: false,
            periodEnd: now.addingTimeInterval((9 * 24 + 4) * 3600)
        )

        let usedSlots = MenuBarSlotBuilder.slots(
            vendor: .cursor,
            cursor: .ready(snapshot),
            antigravity: .signedOut,
            gpt: .signedOut,
            visibility: MenuBarVisibility(),
            mode: .used,
            now: now
        )
        XCTAssertEqual(usedSlots.map(\.label.percentText), ["40.4%", "9d4h", "23h59m"])
        XCTAssertEqual(usedSlots[2].width, 48)

        let remainingSlots = MenuBarSlotBuilder.slots(
            vendor: .cursor,
            cursor: .ready(snapshot),
            antigravity: .signedOut,
            gpt: .signedOut,
            visibility: MenuBarVisibility(),
            mode: .remaining,
            now: now
        )
        XCTAssertEqual(remainingSlots.map(\.label.percentText), ["59.6%", "9d4h", "23h59m"])
    }

    func testGPTMultiWindowBlockingAndIndependentDuplicateRanks() {
        // WK 用尽而 5H 仍剩 90%，即使隐藏 WK 卡片，5H 状态栏仍显示 WK 刷新时间 2d5h。
        let weeklyExhausted = GPTSnapshot(
            providerID: "official",
            providerName: "ChatGPT",
            windows: [
                GPTWindow(code: "5H", title: "5 小时", usedPercent: 10, remainingText: "90%", usedText: "10%", resetAt: now.addingTimeInterval(3 * 3600)),
                GPTWindow(code: "WK", title: "每周", usedPercent: 99.7, remainingText: "0.3%", usedText: "99.7%", resetAt: now.addingTimeInterval((2 * 24 + 5) * 3600)),
            ],
            creditsText: nil,
            notice: nil,
            fetchedAt: now,
            stale: false
        )
        var visibility = MenuBarVisibility()
        visibility.setVisible(false, for: "gpt:WK:每周")
        let onlyFiveHour = MenuBarSlotBuilder.slots(
            vendor: .gpt,
            cursor: .signedOut,
            antigravity: .signedOut,
            gpt: .ready(weeklyExhausted),
            visibility: visibility,
            mode: .remaining,
            now: now
        )
        XCTAssertEqual(onlyFiveHour.map(\.label.abbreviation), ["5H"])
        XCTAssertEqual(onlyFiveHour.map(\.label.percentText), ["2d5h"])

        // 仅 5H 耗尽（剩 1h），WK 未耗尽（剩 10m）-> 5H 显示最快刷新 10m，WK 正常显示百分比。
        let fastWeekly = GPTSnapshot(
            providerID: "official",
            providerName: "ChatGPT",
            windows: [
                GPTWindow(code: "5H", title: "5 小时", usedPercent: 100, remainingText: "0%", usedText: "100%", resetAt: now.addingTimeInterval(3600)),
                GPTWindow(code: "WK", title: "每周", usedPercent: 40, remainingText: "60%", usedText: "40%", resetAt: now.addingTimeInterval(10 * 60)),
            ],
            creditsText: nil,
            notice: nil,
            fetchedAt: now,
            stale: false
        )
        let fastSlots = MenuBarSlotBuilder.slots(
            vendor: .gpt,
            cursor: .signedOut,
            antigravity: .signedOut,
            gpt: .ready(fastWeekly),
            visibility: MenuBarVisibility(),
            mode: .used,
            now: now
        )
        XCTAssertEqual(fastSlots.map(\.label.percentText), ["10m", "40.0%"])

        // 存在多组重复同级窗口（如 additional_rate_limits）时各窗口独立判断，不跨组误阻塞。
        let duplicated = [
            GPTWindow(code: "5H", title: "5 小时", usedPercent: 10, remainingText: "90%", usedText: "10%", resetAt: now.addingTimeInterval(3600)),
            GPTWindow(code: "WK", title: "每周", usedPercent: 20, remainingText: "80%", usedText: "20%", resetAt: now.addingTimeInterval(86_400)),
            GPTWindow(code: "WK", title: "每周", usedPercent: 100, remainingText: "0%", usedText: "100%", resetAt: now.addingTimeInterval(2 * 86_400)),
        ]
        XCTAssertNil(QuotaDepletion.gptResetAt(windowAt: 0, in: duplicated, now: now))
        XCTAssertEqual(QuotaDepletion.gptResetAt(windowAt: 2, in: duplicated, now: now), now.addingTimeInterval(2 * 86_400))
    }
}
