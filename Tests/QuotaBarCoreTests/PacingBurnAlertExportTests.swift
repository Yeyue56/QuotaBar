import XCTest
@testable import QuotaBarCore

/// 覆盖配额节奏评估、消耗速率与 7 日趋势、阈值/耗尽/回血/登录失效提醒引擎，以及状态 JSON 导出与诊断报告。
final class PacingBurnAlertExportTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    // MARK: - QuotaPacing

    func testPacingEvaluatesStatusThresholdsAndClamping() throws {
        let start = now.addingTimeInterval(-3600)
        let end = now.addingTimeInterval(3600) // 50% elapsed

        let ahead = try XCTUnwrap(QuotaPacing.evaluate(usedPercent: 62, now: now, windowStart: start, windowEnd: end))
        XCTAssertEqual(ahead.timeElapsedFraction, 0.5, accuracy: 1e-9)
        XCTAssertEqual(ahead.usedFraction, 0.62, accuracy: 1e-9)
        XCTAssertEqual(ahead.deltaPercent, 12.0, accuracy: 1e-9)
        XCTAssertEqual(ahead.status, .ahead)

        let nearAhead = try XCTUnwrap(QuotaPacing.evaluate(usedPercent: 61.9, now: now, windowStart: start, windowEnd: end))
        XCTAssertEqual(nearAhead.status, .onTrack)

        let onTrack = try XCTUnwrap(QuotaPacing.evaluate(usedPercent: 50, now: now, windowStart: start, windowEnd: end))
        XCTAssertEqual(onTrack.deltaPercent, 0.0, accuracy: 1e-9)
        XCTAssertEqual(onTrack.status, .onTrack)

        let nearComfortable = try XCTUnwrap(QuotaPacing.evaluate(usedPercent: 38.1, now: now, windowStart: start, windowEnd: end))
        XCTAssertEqual(nearComfortable.status, .onTrack)

        let comfortable = try XCTUnwrap(QuotaPacing.evaluate(usedPercent: 38, now: now, windowStart: start, windowEnd: end))
        XCTAssertEqual(comfortable.deltaPercent, -12.0, accuracy: 1e-9)
        XCTAssertEqual(comfortable.status, .comfortable)

        let clampedHigh = try XCTUnwrap(QuotaPacing.evaluate(usedPercent: 130, now: now, windowStart: start, windowEnd: end))
        XCTAssertEqual(clampedHigh.usedFraction, 1.0, accuracy: 1e-9)
        XCTAssertEqual(clampedHigh.deltaPercent, 50.0, accuracy: 1e-9)

        let clampedLow = try XCTUnwrap(QuotaPacing.evaluate(usedPercent: -15, now: now, windowStart: start, windowEnd: end))
        XCTAssertEqual(clampedLow.usedFraction, 0.0, accuracy: 1e-9)
        XCTAssertEqual(clampedLow.deltaPercent, -50.0, accuracy: 1e-9)
    }

    func testPacingRejectsInvalidWindowsAndNonFiniteValues() {
        let start = now.addingTimeInterval(-3600)
        let end = now.addingTimeInterval(3600)

        XCTAssertNil(QuotaPacing.evaluate(usedPercent: nil, now: now, windowStart: start, windowEnd: end))
        XCTAssertNil(QuotaPacing.evaluate(usedPercent: .nan, now: now, windowStart: start, windowEnd: end))
        XCTAssertNil(QuotaPacing.evaluate(usedPercent: .infinity, now: now, windowStart: start, windowEnd: end))
        XCTAssertNil(QuotaPacing.evaluate(usedPercent: 40, now: now, windowStart: nil, windowEnd: end))
        XCTAssertNil(QuotaPacing.evaluate(usedPercent: 40, now: now, windowStart: start, windowEnd: nil))
        XCTAssertNil(QuotaPacing.evaluate(usedPercent: 40, now: now, windowStart: end, windowEnd: start))
        XCTAssertNil(QuotaPacing.evaluate(usedPercent: 40, now: now, windowStart: now, windowEnd: end))
        XCTAssertNil(QuotaPacing.evaluate(usedPercent: 40, now: now, windowStart: now.addingTimeInterval(10), windowEnd: end))
        XCTAssertNil(QuotaPacing.evaluate(usedPercent: 40, now: now, windowStart: start, windowEnd: now))
        XCTAssertNil(QuotaPacing.evaluate(usedPercent: 40, now: now, windowStart: start, windowEnd: now.addingTimeInterval(-10)))
    }

    func testPacingResetAtOverloadGPTDurationsAndMarkerFraction() throws {
        let resetAt = now.addingTimeInterval(2.5 * 3600)
        let info = try XCTUnwrap(
            QuotaPacing.evaluate(usedPercent: 40, now: now, resetAt: resetAt, duration: QuotaPacing.fiveHourDuration)
        )
        XCTAssertEqual(info.timeElapsedFraction, 0.5, accuracy: 1e-9)
        XCTAssertEqual(info.deltaPercent, -10.0, accuracy: 1e-9)
        XCTAssertEqual(info.status, .onTrack)

        XCTAssertNil(QuotaPacing.evaluate(usedPercent: 40, now: now, resetAt: nil, duration: QuotaPacing.fiveHourDuration))
        XCTAssertNil(QuotaPacing.evaluate(usedPercent: 40, now: now, resetAt: resetAt, duration: 0))
        XCTAssertNil(QuotaPacing.evaluate(usedPercent: 40, now: now, resetAt: resetAt, duration: -60))

        XCTAssertEqual(QuotaPacing.duration(forGPTWindowCode: "5H"), QuotaPacing.fiveHourDuration)
        XCTAssertEqual(QuotaPacing.duration(forGPTWindowCode: "DAY"), QuotaPacing.dayDuration)
        XCTAssertEqual(QuotaPacing.duration(forGPTWindowCode: "WK"), QuotaPacing.weekDuration)
        XCTAssertNil(QuotaPacing.duration(forGPTWindowCode: "MON"))
        XCTAssertEqual(QuotaPacing.defaultMonthDuration, 30 * 24 * 3600)

        XCTAssertEqual(QuotaPacing.markerFraction(timeElapsedFraction: 0.35, mode: .used), 0.35, accuracy: 1e-9)
        XCTAssertEqual(QuotaPacing.markerFraction(timeElapsedFraction: 0.35, mode: .remaining), 0.65, accuracy: 1e-9)
        XCTAssertEqual(QuotaPacing.markerFraction(timeElapsedFraction: 1.4, mode: .remaining), 0.0, accuracy: 1e-9)
        XCTAssertEqual(QuotaPacing.markerFraction(timeElapsedFraction: -0.2, mode: .used), 0.0, accuracy: 1e-9)
    }

    // MARK: - QuotaBurnTracker

    func testBurnRecordSpacingMeaningfulChangeResetClearPruningAndCap() {
        var history = BurnHistoryData()
        let key = "cursor.cm"

        // 1. 首次记录 + 间隔内微小变化忽略 + 显著变化立即记录 + Tokens 变化立即记录 + 达间隔记录
        QuotaBurnAnalyzer.record(history: &history, poolKey: key, usedPercent: 20.0, tokens: 1000, now: now)
        QuotaBurnAnalyzer.record(history: &history, poolKey: key, usedPercent: 20.05, tokens: 1000, now: now.addingTimeInterval(20))
        XCTAssertEqual(history.samples[key]?.count, 1)

        QuotaBurnAnalyzer.record(history: &history, poolKey: key, usedPercent: 20.2, tokens: 1000, now: now.addingTimeInterval(25))
        XCTAssertEqual(history.samples[key]?.count, 2)

        QuotaBurnAnalyzer.record(history: &history, poolKey: key, usedPercent: 20.2, tokens: 1200, now: now.addingTimeInterval(35))
        XCTAssertEqual(history.samples[key]?.count, 3)

        QuotaBurnAnalyzer.record(history: &history, poolKey: key, usedPercent: 20.2, tokens: 1200, now: now.addingTimeInterval(100))
        XCTAssertEqual(history.samples[key]?.count, 4)

        // 2. 下跌恰好 15% 不清空；下跌超过 15% 视为额度重置并清空旧样本
        QuotaBurnAnalyzer.record(history: &history, poolKey: key, usedPercent: 5.2, tokens: 1200, now: now.addingTimeInterval(170))
        XCTAssertEqual(history.samples[key]?.count, 5)

        QuotaBurnAnalyzer.record(history: &history, poolKey: key, usedPercent: 80.0, tokens: 5000, now: now.addingTimeInterval(240))
        QuotaBurnAnalyzer.record(history: &history, poolKey: key, usedPercent: 10.0, tokens: 100, now: now.addingTimeInterval(300))
        XCTAssertEqual(history.samples[key]?.count, 1)
        XCTAssertEqual(history.samples[key]?.first?.usedPercent, 10.0)

        // 3. 超过 maxAge 清理 + 单池上限 180 条
        var capped = BurnHistoryData()
        for idx in 0..<200 {
            let t = now.addingTimeInterval(Double(idx) * 60)
            QuotaBurnAnalyzer.record(history: &capped, poolKey: "gpt.5H", usedPercent: Double(idx) * 0.2, tokens: idx * 10, now: t)
        }
        XCTAssertEqual(capped.samples["gpt.5H"]?.count, 180)
        XCTAssertEqual(capped.samples["gpt.5H"]?.first?.tokens, 200)

        // 推进 7 小时后旧样本应被 maxAge (6h) 清理，只留新样本
        QuotaBurnAnalyzer.record(
            history: &capped,
            poolKey: "gpt.5H",
            usedPercent: 45.0,
            tokens: 9000,
            now: now.addingTimeInterval(200 * 60 + 7 * 3600)
        )
        XCTAssertEqual(capped.samples["gpt.5H"]?.count, 1)
    }

    func testDailyTokensPeakTrim14DaysAndDailySeries() {
        var history = BurnHistoryData()
        let cal = utcCalendar
        let baseDay = cal.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 12))!

        for offset in 0..<20 {
            let day = cal.date(byAdding: .day, value: offset, to: baseDay)!
            QuotaBurnAnalyzer.recordDailyTokens(history: &history, vendor: .cursor, todayTokens: (offset + 1) * 100, now: day, calendar: cal)
        }
        let lastDay = cal.date(byAdding: .day, value: 19, to: baseDay)!
        // 同一天记录更低值不覆盖峰值，更高值覆盖峰值
        QuotaBurnAnalyzer.recordDailyTokens(history: &history, vendor: .cursor, todayTokens: 500, now: lastDay, calendar: cal)
        QuotaBurnAnalyzer.recordDailyTokens(history: &history, vendor: .cursor, todayTokens: 3500, now: lastDay, calendar: cal)

        let stored = history.dailyPeakTokens[VendorID.cursor.rawValue] ?? [:]
        XCTAssertEqual(stored.count, 14)
        XCTAssertEqual(stored["2026-06-20"], 3500)
        XCTAssertNil(stored["2026-06-06"])
        XCTAssertEqual(stored["2026-06-07"], 700)

        let series = QuotaBurnAnalyzer.dailySeries(history: history, vendor: .cursor, days: 7, now: lastDay, calendar: cal)
        XCTAssertEqual(series.count, 7)
        XCTAssertEqual(series.first?.dayKey, "2026-06-14")
        XCTAssertEqual(series.first?.tokens, 1400)
        XCTAssertEqual(series.last?.dayKey, "2026-06-20")
        XCTAssertEqual(series.last?.tokens, 3500)

        // 未记录过的厂商返回补零的 7 天序列
        let emptySeries = QuotaBurnAnalyzer.dailySeries(history: history, vendor: .gpt, days: 7, now: lastDay, calendar: cal)
        XCTAssertEqual(emptySeries.count, 7)
        XCTAssertTrue(emptySeries.allSatisfy { $0.tokens == 0 })
    }

    func testBurnEstimateRatesETASurvivalFlatExhaustedAndMinSpan() throws {
        // 跨度不足 60 秒 -> nil
        let tooShort = [
            QuotaSample(timestamp: now.addingTimeInterval(-45), usedPercent: 20, tokens: 1000),
            QuotaSample(timestamp: now, usedPercent: 25, tokens: 1500),
        ]
        XCTAssertNil(QuotaBurnAnalyzer.estimate(samples: tooShort, currentUsedPercent: 25, resetAt: now.addingTimeInterval(3600), now: now))

        // 正常燃烧：30 分钟涨 20% -> 40%/h，剩余 60% 需 1.5h (5400s)
        let burning = [
            QuotaSample(timestamp: now.addingTimeInterval(-7200), usedPercent: 0, tokens: 0), // 超过 1h lookback 忽略
            QuotaSample(timestamp: now.addingTimeInterval(-1800), usedPercent: 20, tokens: 1000),
            QuotaSample(timestamp: now, usedPercent: 40, tokens: 4500),
        ]
        let survive = try XCTUnwrap(
            QuotaBurnAnalyzer.estimate(samples: burning, currentUsedPercent: 40, resetAt: now.addingTimeInterval(3600), now: now)
        )
        XCTAssertEqual(survive.recentPercentDelta ?? -1, 20.0, accuracy: 1e-6)
        XCTAssertEqual(survive.recentTokensDelta, 3500)
        XCTAssertEqual(survive.percentPerHour ?? -1, 40.0, accuracy: 1e-6)
        XCTAssertEqual(survive.estimatedTimeToFull ?? -1, 5400.0, accuracy: 1e-6)
        XCTAssertEqual(survive.willSurviveReset, true)

        let willRunOut = try XCTUnwrap(
            QuotaBurnAnalyzer.estimate(samples: burning, currentUsedPercent: 40, resetAt: now.addingTimeInterval(7200), now: now)
        )
        XCTAssertEqual(willRunOut.willSurviveReset, false)

        // 零燃烧速率且未耗尽 -> ETA nil，但能撑到重置
        let flat = [
            QuotaSample(timestamp: now.addingTimeInterval(-1800), usedPercent: 40, tokens: 2000),
            QuotaSample(timestamp: now, usedPercent: 40, tokens: 2000),
        ]
        let flatEst = try XCTUnwrap(
            QuotaBurnAnalyzer.estimate(samples: flat, currentUsedPercent: 40, resetAt: now.addingTimeInterval(3600), now: now)
        )
        XCTAssertNil(flatEst.recentPercentDelta)
        XCTAssertNil(flatEst.recentTokensDelta)
        XCTAssertEqual(flatEst.percentPerHour ?? -1, 0.0, accuracy: 1e-6)
        XCTAssertNil(flatEst.estimatedTimeToFull)
        XCTAssertEqual(flatEst.willSurviveReset, true)

        // 已耗尽 (>= 99.5%) -> ETA nil，willSurviveReset nil
        let exhausted = [
            QuotaSample(timestamp: now.addingTimeInterval(-1800), usedPercent: 80, tokens: 2000),
            QuotaSample(timestamp: now, usedPercent: 99.6, tokens: 3000),
        ]
        let exhaustedEst = try XCTUnwrap(
            QuotaBurnAnalyzer.estimate(samples: exhausted, currentUsedPercent: 99.6, resetAt: now.addingTimeInterval(3600), now: now)
        )
        XCTAssertNil(exhaustedEst.estimatedTimeToFull)
        XCTAssertNil(exhaustedEst.willSurviveReset)
    }

    func testBurnStorePersistenceRoundTrip() {
        let suite = "quotabar.burn-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let store = QuotaBurnStore(defaults: defaults)

        var history = BurnHistoryData()
        QuotaBurnAnalyzer.record(history: &history, poolKey: "antigravity.gm", usedPercent: 33.5, tokens: 2500, now: now)
        QuotaBurnAnalyzer.recordDailyTokens(history: &history, vendor: .antigravity, todayTokens: 2500, now: now, calendar: utcCalendar)
        store.save(history)

        let reloaded = store.load()
        XCTAssertEqual(reloaded, history)
    }

    // MARK: - QuotaAlertEngine

    func testAlertThresholdDedupeClockJitterAndNewWindow() {
        var state = QuotaAlertState()
        var settings = QuotaAlertSettings(threshold: .p80, autoNotifyOnRecovery: false, notifyOnLoginExpired: false)
        let resetAt = Date(timeIntervalSince1970: 1_800_000_000)

        let obs1 = QuotaPoolObservation(poolKey: "gpt.5H", displayName: "GPT 5H", usedPercent: 82, isExhausted: false, resetAt: resetAt)
        let events1 = QuotaAlertEvaluator.evaluate(observations: [obs1], expiredVendors: [], settings: settings, state: &state)
        XCTAssertEqual(events1, [.thresholdReached(poolKey: "gpt.5H", displayName: "GPT 5H", usedPercent: 82, threshold: 80)])

        // 同一周期内服务端时钟抖动 +45s / -40s（同属 10 分钟桶）不重复触发
        let jitter1 = QuotaPoolObservation(poolKey: "gpt.5H", displayName: "GPT 5H", usedPercent: 85, isExhausted: false, resetAt: resetAt.addingTimeInterval(45))
        let jitter2 = QuotaPoolObservation(poolKey: "gpt.5H", displayName: "GPT 5H", usedPercent: 88, isExhausted: false, resetAt: resetAt.addingTimeInterval(-40))
        XCTAssertTrue(QuotaAlertEvaluator.evaluate(observations: [jitter1], expiredVendors: [], settings: settings, state: &state).isEmpty)
        XCTAssertTrue(QuotaAlertEvaluator.evaluate(observations: [jitter2], expiredVendors: [], settings: settings, state: &state).isEmpty)

        // 切换阈值到 90% 后达到 92% 触发新阈值
        settings.threshold = .p90
        let obs90 = QuotaPoolObservation(poolKey: "gpt.5H", displayName: "GPT 5H", usedPercent: 92, isExhausted: false, resetAt: resetAt)
        let events90 = QuotaAlertEvaluator.evaluate(observations: [obs90], expiredVendors: [], settings: settings, state: &state)
        XCTAssertEqual(events90, [.thresholdReached(poolKey: "gpt.5H", displayName: "GPT 5H", usedPercent: 92, threshold: 90)])

        // 耗尽时只触发 exhausted，不再同时触发 thresholdReached
        let exhausted = QuotaPoolObservation(poolKey: "gpt.5H", displayName: "GPT 5H", usedPercent: 99.8, isExhausted: true, resetAt: resetAt)
        let eventsEx = QuotaAlertEvaluator.evaluate(observations: [exhausted], expiredVendors: [], settings: settings, state: &state)
        XCTAssertEqual(eventsEx, [.exhausted(poolKey: "gpt.5H", displayName: "GPT 5H", resetAt: resetAt)])

        // 耗尽时钟抖动不重复触发
        let exhaustedJitter = QuotaPoolObservation(poolKey: "gpt.5H", displayName: "GPT 5H", usedPercent: 100, isExhausted: true, resetAt: resetAt.addingTimeInterval(30))
        XCTAssertTrue(QuotaAlertEvaluator.evaluate(observations: [exhaustedJitter], expiredVendors: [], settings: settings, state: &state).isEmpty)

        // 下一个 5 小时窗口触发新提醒
        let nextWindow = QuotaPoolObservation(poolKey: "gpt.5H", displayName: "GPT 5H", usedPercent: 91, isExhausted: false, resetAt: resetAt.addingTimeInterval(5 * 3600))
        let eventsNext = QuotaAlertEvaluator.evaluate(observations: [nextWindow], expiredVendors: [], settings: settings, state: &state)
        XCTAssertEqual(eventsNext, [.thresholdReached(poolKey: "gpt.5H", displayName: "GPT 5H", usedPercent: 91, threshold: 90)])
    }

    func testAlertRecoveryOneShotWatchAutoClearsAndRespects50PercentGuard() {
        var state = QuotaAlertState()
        let quietSettings = QuotaAlertSettings(threshold: .off, autoNotifyOnRecovery: false, notifyOnLoginExpired: false)

        // 阈值与自动回血均关闭时，耗尽不发通知，但记录 exhaustedPools
        let exhausted = QuotaPoolObservation(poolKey: "cursor.cm", displayName: "CM", usedPercent: 100, isExhausted: true, resetAt: nil)
        XCTAssertTrue(QuotaAlertEvaluator.evaluate(observations: [exhausted], expiredVendors: [], settings: quietSettings, state: &state).isEmpty)
        XCTAssertTrue(state.exhaustedPools.contains("cursor.cm"))

        // 用户开启单次回血关注
        state.recoveryWatches.insert("cursor.cm")

        // 轻微波动到 99.0% 或缺失百分比都不触发回血
        let flicker = QuotaPoolObservation(poolKey: "cursor.cm", displayName: "CM", usedPercent: 99.0, isExhausted: false, resetAt: nil)
        let missing = QuotaPoolObservation(poolKey: "cursor.cm", displayName: "CM", usedPercent: nil, isExhausted: false, resetAt: nil)
        XCTAssertTrue(QuotaAlertEvaluator.evaluate(observations: [flicker], expiredVendors: [], settings: quietSettings, state: &state).isEmpty)
        XCTAssertTrue(QuotaAlertEvaluator.evaluate(observations: [missing], expiredVendors: [], settings: quietSettings, state: &state).isEmpty)
        XCTAssertTrue(state.recoveryWatches.contains("cursor.cm"))

        // 真正回血到 5.0% -> 触发一次 recovered 并自动清除单次关注
        let recovered = QuotaPoolObservation(poolKey: "cursor.cm", displayName: "CM", usedPercent: 5.0, isExhausted: false, resetAt: nil)
        let events = QuotaAlertEvaluator.evaluate(observations: [recovered], expiredVendors: [], settings: quietSettings, state: &state)
        XCTAssertEqual(events, [.recovered(poolKey: "cursor.cm", displayName: "CM")])
        XCTAssertFalse(state.recoveryWatches.contains("cursor.cm"))
        XCTAssertFalse(state.exhaustedPools.contains("cursor.cm"))

        // 下一次耗尽再回血不再触发（未开启 autoNotifyOnRecovery 且单次关注已清除）
        _ = QuotaAlertEvaluator.evaluate(observations: [exhausted], expiredVendors: [], settings: quietSettings, state: &state)
        XCTAssertTrue(QuotaAlertEvaluator.evaluate(observations: [recovered], expiredVendors: [], settings: quietSettings, state: &state).isEmpty)

        // 开启 autoNotifyOnRecovery 后：耗尽触发 exhausted，回血自动触发 recovered
        let autoSettings = QuotaAlertSettings(threshold: .off, autoNotifyOnRecovery: true, notifyOnLoginExpired: false)
        let exEvents = QuotaAlertEvaluator.evaluate(observations: [exhausted], expiredVendors: [], settings: autoSettings, state: &state)
        XCTAssertEqual(exEvents, [.exhausted(poolKey: "cursor.cm", displayName: "CM", resetAt: nil)])
        let recEvents = QuotaAlertEvaluator.evaluate(observations: [recovered], expiredVendors: [], settings: autoSettings, state: &state)
        XCTAssertEqual(recEvents, [.recovered(poolKey: "cursor.cm", displayName: "CM")])
    }

    func testAlertLoginExpiredDedupeAndResetAndStorePersistence() {
        var state = QuotaAlertState()
        let disabled = QuotaAlertSettings(threshold: .off, autoNotifyOnRecovery: false, notifyOnLoginExpired: false)
        XCTAssertTrue(QuotaAlertEvaluator.evaluate(observations: [], expiredVendors: [.cursor], settings: disabled, state: &state).isEmpty)

        let enabled = QuotaAlertSettings(threshold: .off, autoNotifyOnRecovery: false, notifyOnLoginExpired: true)
        let first = QuotaAlertEvaluator.evaluate(observations: [], expiredVendors: [.cursor, .gpt], settings: enabled, state: &state)
        XCTAssertEqual(first, [.loginExpired(vendor: .cursor), .loginExpired(vendor: .gpt)])

        // 持续失效不重复触发
        XCTAssertTrue(QuotaAlertEvaluator.evaluate(observations: [], expiredVendors: [.cursor, .gpt], settings: enabled, state: &state).isEmpty)

        // Cursor 恢复登录后再失效，应重新触发一次
        XCTAssertTrue(QuotaAlertEvaluator.evaluate(observations: [], expiredVendors: [.gpt], settings: enabled, state: &state).isEmpty)
        let reexpired = QuotaAlertEvaluator.evaluate(observations: [], expiredVendors: [.cursor, .gpt], settings: enabled, state: &state)
        XCTAssertEqual(reexpired, [.loginExpired(vendor: .cursor)])

        // Store 持久化
        let suite = "quotabar.alert-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let store = QuotaAlertSettingsStore(defaults: defaults)

        let custom = QuotaAlertSettings(threshold: .p95, autoNotifyOnRecovery: true, notifyOnLoginExpired: true)
        store.saveSettings(custom)
        store.saveWatches(["cursor.cm", "gpt.5H"])
        XCTAssertEqual(store.loadSettings(), custom)
        XCTAssertEqual(store.loadWatches(), ["cursor.cm", "gpt.5H"])
    }

    // MARK: - StatusExport & DiagnosticReportBuilder

    func testStatusExporterJSONEncodingSanitizationAndRoundTrip() throws {
        let cursorSnapshot = UsageSnapshot(
            cursorModels: ModelPool(percent: 42.5, periodTokens: 120_000, todayTokens: 15_000, models: []),
            otherModels: ModelPool(percent: .nan, periodTokens: 1000, todayTokens: nil, models: []),
            grokBot: GrokBotUsage(allowance: .included, percent: 18.0, resetAt: now.addingTimeInterval(3600)),
            fetchedAt: now,
            cursorStale: false,
            grokStale: false,
            periodEnd: now.addingTimeInterval(5 * 86_400)
        )
        let agSnapshot = AntigravitySnapshot(
            boards: AntigravityBoards(
                gemini: AntigravityPool(
                    usedPercent: 25.0,
                    fiveHour: QuotaWindow(remainingFraction: 0.75, remainingAmount: nil, resetAt: now.addingTimeInterval(7200)),
                    weekly: QuotaWindow(remainingFraction: 0.6, remainingAmount: nil, resetAt: now.addingTimeInterval(3 * 86_400)),
                    models: [],
                    periodTokens: 80_000,
                    todayTokens: 5_000
                ),
                other: AntigravityPool.empty
            ),
            fetchedAt: now,
            stale: false,
            loginSource: .desktop
        )
        let gptSnapshot = GPTSnapshot(
            providerID: "internal-id-not-exported",
            providerName: "Official",
            windows: [
                GPTWindow(code: "5H", title: "5 小时", usedPercent: 30.0, remainingText: "70%", usedText: "30%", resetAt: now.addingTimeInterval(5400)),
            ],
            creditsText: "$12.00",
            notice: .customScript,
            fetchedAt: now,
            stale: true
        )

        let payload = StatusExporter.makePayload(
            vendor: .antigravity,
            mode: .remaining,
            cursor: .ready(cursorSnapshot),
            antigravity: .ready(agSnapshot),
            gpt: .ready(gptSnapshot),
            now: now
        )
        let data = try StatusExporter.encodeJSON(payload)
        let jsonText = String(decoding: data, as: UTF8.self)

        // Pretty-printed、ISO8601 且不包含敏感凭据或内部 ID
        XCTAssertTrue(jsonText.contains("\n"))
        XCTAssertTrue(jsonText.contains("Z\""))
        XCTAssertFalse(jsonText.contains("internal-id-not-exported"))
        XCTAssertFalse(jsonText.contains("Bearer"))
        XCTAssertFalse(jsonText.contains("/Users/"))
        XCTAssertFalse(jsonText.contains("https://"))

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(StatusExportPayload.self, from: data)
        XCTAssertEqual(decoded, payload)
        XCTAssertEqual(decoded.version, 1)
        XCTAssertEqual(decoded.activeVendor, "antigravity")
        XCTAssertEqual(decoded.mode, "remaining")
        XCTAssertNil(decoded.cursor.otherModels?.usedPercent)
        XCTAssertEqual(decoded.antigravity.loginSource, "desktop")
        XCTAssertEqual(decoded.antigravity.gemini?.weeklyRemainingPercent ?? -1, 60.0, accuracy: 1e-6)
        XCTAssertEqual(decoded.gpt.providerName, "Official")
        XCTAssertEqual(decoded.gpt.notice, "customScript")
    }

    func testDiagnosticReportBuilderCoversReadyAndNonReadyStates() {
        let version = AppVersion(infoDictionary: [
            "CFBundleShortVersionString": "0.5.0",
            "CFBundleVersion": "12",
        ])
        let agSnapshot = AntigravitySnapshot(
            boards: AntigravityBoards(
                gemini: AntigravityPool(
                    usedPercent: 20.0,
                    fiveHour: QuotaWindow(remainingFraction: 0.8, remainingAmount: nil, resetAt: now.addingTimeInterval(90 * 60)),
                    weekly: QuotaWindow(remainingFraction: 0.5, remainingAmount: nil, resetAt: now.addingTimeInterval(2 * 86_400)),
                    models: []
                ),
                other: AntigravityPool.empty
            ),
            fetchedAt: now,
            stale: false,
            loginSource: .ide
        )
        let gptSnapshot = GPTSnapshot(
            providerID: "hidden-id",
            providerName: "OpenRouter",
            windows: [
                GPTWindow(code: "5H", title: "5H", usedPercent: 55.0, remainingText: nil, usedText: nil, resetAt: now.addingTimeInterval(3600)),
            ],
            creditsText: nil,
            notice: .usageQueryDisabled,
            fetchedAt: now,
            stale: true
        )

        let report = DiagnosticReportBuilder.build(
            appVersion: version,
            macOSVersion: "15.2 (24C101)",
            activeVendor: .gpt,
            mode: .used,
            cursor: .encryptedLogin,
            antigravity: .ready(agSnapshot),
            gpt: .ready(gptSnapshot),
            now: now
        )

        XCTAssertTrue(report.contains("### QuotaBar Diagnostics"))
        XCTAssertTrue(report.contains("QuotaBar v0.5.0 (12)"))
        XCTAssertTrue(report.contains("macOS: 15.2 (24C101)"))
        XCTAssertTrue(report.contains("Active vendor: gpt (mode: used)"))
        XCTAssertTrue(report.contains("- Cursor: encryptedLogin"))
        XCTAssertTrue(report.contains("- Antigravity: ready (stale: false, source: ide)"))
        XCTAssertTrue(report.contains("5H 20.0% (reset: 1h30m)"))
        XCTAssertTrue(report.contains("WK rem 50.0% (reset: 2d)"))
        XCTAssertTrue(report.contains("- GPT: ready (stale: true, provider: OpenRouter, notice: usageQueryDisabled)"))
        XCTAssertTrue(report.contains("5H 55.0% (reset: 1h)"))
        XCTAssertFalse(report.contains("hidden-id"))
        XCTAssertFalse(report.contains("/Users/"))
        XCTAssertFalse(report.contains("https://"))

        // 验证 GPT 登录过期区分 official / provider 及其他非就绪状态
        let expiredReport = DiagnosticReportBuilder.build(
            appVersion: nil,
            macOSVersion: "14.7",
            activeVendor: .cursor,
            mode: .remaining,
            cursor: .signedOut,
            antigravity: .loginExpired,
            gpt: .loginExpired(.official),
            now: now
        )
        XCTAssertTrue(expiredReport.contains("QuotaBar (dev)"))
        XCTAssertTrue(expiredReport.contains("- Cursor: signedOut"))
        XCTAssertTrue(expiredReport.contains("- Antigravity: loginExpired"))
        XCTAssertTrue(expiredReport.contains("- GPT: loginExpired (official)"))
    }
}
