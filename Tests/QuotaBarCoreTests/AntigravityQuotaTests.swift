import XCTest
@testable import QuotaBarCore

/// 验证 Antigravity 的名称归类、5 小时已用百分比、窗口取舍和模型占比。
final class AntigravityQuotaTests: XCTestCase {
    func testGeminiNamesGoToGeminiPoolAndTheRestGoToClaudeGPT() {
        let assembled = AntigravityQuota.assemble(
            buckets: [],
            models: [
                RawModelUsage(key: "gemini-3.5-flash", name: "Gemini 3.5 Flash", usage: 10),
                RawModelUsage(key: "GEMINI", name: "GEMINI", usage: 1),
                RawModelUsage(key: "claude-opus", name: "Claude", usage: 4),
                RawModelUsage(key: "gpt-4.1", name: "gpt-4.1", usage: 2),
                RawModelUsage(key: "default", name: "default", usage: 3),
            ]
        )
        XCTAssertEqual(assembled.gemini.models.map(\.name), ["Gemini 3.5 Flash", "GEMINI"])
        XCTAssertEqual(assembled.other.models.map(\.name), ["Claude", "default", "gpt-4.1"])
    }

    func testRemainingFractionBecomesUsedPercent() {
        let fiveHours = RawQuotaBucket(
            duration: 5 * 3600,
            windowName: nil,
            resetAt: nil,
            remainingFraction: 0.376,
            usedPercent: nil,
            remainingAmount: nil,
            modelKeys: ["gemini-3.5-flash"]
        )
        let small = RawQuotaBucket(
            duration: 5 * 3600,
            windowName: nil,
            resetAt: nil,
            remainingFraction: 0.924,
            usedPercent: nil,
            remainingAmount: nil,
            modelKeys: ["claude"]
        )
        let assembled = AntigravityQuota.assemble(buckets: [fiveHours, small], models: [])
        XCTAssertEqual(assembled.gemini.usedPercent.map(PercentText.format), "62.4%")
        XCTAssertEqual(assembled.other.usedPercent.map(PercentText.format), "7.60%")
    }

    func testIllegalFractionOmitsPercent() {
        let bucket = RawQuotaBucket(
            duration: 5 * 3600,
            windowName: nil,
            resetAt: nil,
            remainingFraction: 1.4,
            usedPercent: nil,
            remainingAmount: nil,
            modelKeys: ["gemini"]
        )
        let assembled = AntigravityQuota.assemble(buckets: [bucket], models: [])
        XCTAssertNil(assembled.gemini.usedPercent)
    }

    func testDurationAndNameChooseTheWindowAndResetAloneDoesNot() {
        let now = Date(timeIntervalSince1970: 1_000)
        let soon = RawQuotaBucket(
            duration: nil,
            windowName: nil,
            resetAt: now.addingTimeInterval(3600),
            remainingFraction: 0.5,
            usedPercent: nil,
            remainingAmount: nil,
            modelKeys: ["gemini"]
        )
        let weekly = RawQuotaBucket(
            duration: 7 * 24 * 3600,
            windowName: nil,
            resetAt: now.addingTimeInterval(3 * 24 * 3600),
            remainingFraction: 0.2,
            usedPercent: nil,
            remainingAmount: "12",
            modelKeys: ["gemini"]
        )
        let named = RawQuotaBucket(
            duration: nil,
            windowName: "5-hour",
            resetAt: now.addingTimeInterval(1000),
            remainingFraction: 0.1,
            usedPercent: nil,
            remainingAmount: nil,
            modelKeys: ["gemini"]
        )
        let assembled = AntigravityQuota.assemble(buckets: [soon, weekly, named], models: [])
        XCTAssertEqual(assembled.gemini.fiveHour?.remainingFraction, 0.1)
        XCTAssertEqual(assembled.gemini.weekly?.remainingFraction, 0.2)
        XCTAssertEqual(assembled.gemini.weekly?.remainingAmount, "12")
        XCTAssertNil(AntigravityQuota.window(of: soon))
    }

    func testTightestFiveHourBucketWinsAndAccountLevelFillsBothPools() {
        let low = RawQuotaBucket(
            duration: 5 * 3600,
            windowName: nil,
            resetAt: nil,
            remainingFraction: 0.8,
            usedPercent: nil,
            remainingAmount: nil,
            modelKeys: ["gemini-a"]
        )
        let high = RawQuotaBucket(
            duration: 5 * 3600,
            windowName: nil,
            resetAt: nil,
            remainingFraction: 0.2,
            usedPercent: nil,
            remainingAmount: nil,
            modelKeys: ["gemini-b"]
        )
        let mixed = RawQuotaBucket(
            duration: 5 * 3600,
            windowName: nil,
            resetAt: nil,
            remainingFraction: 0.01,
            usedPercent: nil,
            remainingAmount: nil,
            modelKeys: ["gemini-a", "claude"]
        )
        let account = RawQuotaBucket(
            duration: 5 * 3600,
            windowName: nil,
            resetAt: nil,
            remainingFraction: 0.5,
            usedPercent: nil,
            remainingAmount: nil,
            modelKeys: []
        )
        let split = AntigravityQuota.assemble(buckets: [low, high, mixed], models: [])
        XCTAssertEqual(split.gemini.usedPercent.map { Int($0.rounded()) }, 80)
        XCTAssertNil(split.other.usedPercent)

        let shared = AntigravityQuota.assemble(buckets: [account], models: [])
        XCTAssertEqual(shared.gemini.usedPercent, shared.other.usedPercent)
        XCTAssertEqual(shared.gemini.usedPercent.map { Int($0.rounded()) }, 50)
    }

    func testModelShareIgnoresMissingUsage() {
        let rows = AntigravityPanelCopy.modelRows(models: [
            AntigravityModel(name: "Gemini", usage: 30),
            AntigravityModel(name: "Gemini Tiny", usage: 10),
            AntigravityModel(name: "Unknown", usage: nil),
            AntigravityModel(name: "Zero", usage: 0),
        ])
        XCTAssertEqual(rows.map(\.name), ["Gemini", "Gemini Tiny"])
        XCTAssertEqual(rows[0].percentText, "75.0%")
        XCTAssertTrue(rows[0].showsBar)
        XCTAssertEqual(
            AntigravityPanelCopy.modelRows(models: [
                AntigravityModel(name: "Idle", usage: nil, usedFraction: 0),
                AntigravityModel(name: "tab_flash_lite_preview", usage: nil, key: "tab_flash_lite_preview", usedFraction: 0.2),
                AntigravityModel(name: "Gemini 3 Flash", usage: nil, usedFraction: 0.273),
                AntigravityModel(name: "Gemini Own", usage: nil, usedFraction: 0.5),
            ], sharedUsedPercent: 27.3).map(\.name),
            ["Gemini Own"]
        )
    }

    func testStaleResponseIsDroppedWhenTheVendorGenerationChanged() {
        XCTAssertFalse(RefreshGate.shouldApply(
            startedVendor: .cursor,
            currentVendor: .antigravity,
            startedGeneration: 1,
            currentGeneration: 2
        ))
        XCTAssertTrue(RefreshGate.shouldApply(
            startedVendor: .antigravity,
            currentVendor: .antigravity,
            startedGeneration: 3,
            currentGeneration: 3
        ))
    }
}
