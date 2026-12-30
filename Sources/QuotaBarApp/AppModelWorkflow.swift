import AppKit
import Foundation
import QuotaBarCore

/**
 * 模块：主模型工作流扩展
 * 职责：承载跨厂商槽位聚合、燃尽追踪与趋势汇总、提醒状态机驱动、脱敏状态导出、诊断复制、活跃应用跟随与系统退出。
 * 边界：扩展 AppModel，避免继续膨胀 AppModel.swift；不直接发起网络请求。
 */
extension AppModel {
    func enrichedSlots(now: Date = Date()) -> [EnrichedMenuBarSlot] {
        MultiVendorSlotBuilder.slots(
            activeVendor: vendor,
            scope: workflow.current.scope,
            cursor: display,
            antigravity: antigravity,
            gpt: gpt,
            visibility: visibility.current,
            mode: percentMode.current,
            now: now
        )
    }

    func vendorSummaries(now: Date = Date()) -> [VendorID: String] {
        var result: [VendorID: String] = [:]
        for item in VendorID.allCases {
            if let summary = MultiVendorSlotBuilder.vendorSummary(
                vendor: item,
                cursor: display,
                antigravity: antigravity,
                gpt: gpt,
                mode: percentMode.current,
                now: now
            ) {
                result[item] = summary
            }
        }
        return result
    }

    func effectiveTimerInterval() -> TimeInterval {
        PowerRefreshPolicy.effectiveInterval(
            base: workflow.current.refreshInterval,
            vendorInterval: timerInterval(),
            power: powerState
        )
    }

    func shouldApplyRefresh(startedVendor: VendorID, startedGeneration: Int) -> Bool {
        if workflow.current.scope == .allVendors {
            return startedGeneration == generation
        }
        return RefreshGate.shouldApply(
            startedVendor: startedVendor,
            currentVendor: vendor,
            startedGeneration: startedGeneration,
            currentGeneration: generation
        )
    }

    func vendorsForRefresh(reason: RefreshReason) -> [VendorID] {
        if PowerRefreshPolicy.shouldSkipBackgroundTick(reason: reason, power: powerState) {
            return []
        }
        return PowerRefreshPolicy.vendorsToRefresh(
            activeVendor: vendor,
            scope: workflow.current.scope,
            visibility: visibility.current,
            cursor: display,
            antigravity: antigravity,
            gpt: gpt
        )
    }

    func handlePostRefreshEffects(now: Date = Date()) {
        recordBurnSamples(now: now)
        evaluateAlerts(now: now)
        exportStatusIfEnabled(now: now)
    }

    func burnEstimate(poolKey: String, usedPercent: Double?, resetAt: Date?, now: Date) -> BurnEstimate? {
        QuotaBurnAnalyzer.estimate(
            samples: burnHistory.samples[poolKey] ?? [],
            currentUsedPercent: usedPercent,
            resetAt: resetAt,
            now: now
        )
    }

    func dailyTrendBuckets(for target: VendorID, now: Date) -> [DailyTokenBucket] {
        let fromHistory = QuotaBurnAnalyzer.dailySeries(history: burnHistory, vendor: target, days: 7, now: now)
            .map { DailyTokenBucket(dayKey: $0.dayKey, tokens: $0.tokens) }
        if target == .antigravity, case .ready(let snapshot) = antigravity {
            let local = DailyBucketMerge.merge(snapshot.boards.gemini.dailyTokens, snapshot.boards.other.dailyTokens, maxDays: 7)
            if local.contains(where: { $0.tokens > 0 }) {
                return local
            }
        }
        return fromHistory
    }

    func toggleRecoveryWatch(_ poolKey: String) {
        let willWatch = !alerts.isWatchingRecovery(poolKey)
        if willWatch {
            notifier.requestAuthorizationIfNeeded()
        }
        alerts.toggleRecoveryWatch(poolKey)
        alertState.recoveryWatches = alerts.recoveryWatches
        onChange()
    }

    func isWatchingRecovery(_ poolKey: String) -> Bool {
        alerts.isWatchingRecovery(poolKey)
    }

    func updatePowerState(_ next: PowerState) {
        guard next != powerState else { return }
        powerState = next
    }

    func handleActiveApp(bundleIdentifier: String?) {
        guard workflow.current.scope == .singleVendor, workflow.current.autoFollowIDE else { return }
        guard let matched = ActiveAppVendorMatcher.vendor(forBundleIdentifier: bundleIdentifier) else { return }
        select(matched)
    }

    func toggleLaunchAtLogin() {
        launchAtLogin = LaunchAtLoginService.setEnabled(!launchAtLogin)
        onChange()
    }

    func copyRedactedDiagnostics() {
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let report = DiagnosticReportBuilder.build(
            appVersion: AppVersion.current,
            macOSVersion: osVersion,
            activeVendor: vendor,
            mode: percentMode.current,
            cursor: display,
            antigravity: antigravity,
            gpt: gpt
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
    }

    func exportStatusIfEnabled(now: Date = Date()) {
        guard workflow.current.statusExportEnabled else { return }
        let payload = StatusExporter.makePayload(
            vendor: vendor,
            mode: percentMode.current,
            cursor: display,
            antigravity: antigravity,
            gpt: gpt,
            now: now
        )
        StatusFileExporter.write(payload: payload)
    }

    func quitApp() {
        NSApp.terminate(nil)
    }

    private func recordBurnSamples(now: Date) {
        var changed = false
        if case .ready(let snapshot) = display {
            QuotaBurnAnalyzer.record(history: &burnHistory, poolKey: QuotaPoolID.cursorModels, usedPercent: snapshot.cursorModels.percent, tokens: snapshot.cursorModels.periodTokens, now: now)
            QuotaBurnAnalyzer.record(history: &burnHistory, poolKey: QuotaPoolID.otherModels, usedPercent: snapshot.otherModels.percent, tokens: snapshot.otherModels.periodTokens, now: now)
            if let today = sumOpt(snapshot.cursorModels.todayTokens, snapshot.otherModels.todayTokens) {
                QuotaBurnAnalyzer.recordDailyTokens(history: &burnHistory, vendor: .cursor, todayTokens: today, now: now)
            }
            changed = true
        }
        if case .ready(let snapshot) = antigravity {
            QuotaBurnAnalyzer.record(history: &burnHistory, poolKey: QuotaPoolID.geminiModels, usedPercent: snapshot.boards.gemini.usedPercent, tokens: snapshot.boards.gemini.periodTokens, now: now)
            QuotaBurnAnalyzer.record(history: &burnHistory, poolKey: QuotaPoolID.claudeGPTModels, usedPercent: snapshot.boards.other.usedPercent, tokens: snapshot.boards.other.periodTokens, now: now)
            if let today = sumOpt(snapshot.boards.gemini.todayTokens, snapshot.boards.other.todayTokens) {
                QuotaBurnAnalyzer.recordDailyTokens(history: &burnHistory, vendor: .antigravity, todayTokens: today, now: now)
            }
            changed = true
        }
        if case .ready(let snapshot) = gpt, snapshot.notice == nil {
            let keys = GPTWindowKey.keys(for: snapshot.windows)
            for (index, window) in snapshot.windows.enumerated() {
                QuotaBurnAnalyzer.record(history: &burnHistory, poolKey: QuotaPoolID.gptWindow(keys[index]), usedPercent: window.usedPercent, tokens: nil, now: now)
            }
            changed = true
        }
        if changed {
            burnStore.save(burnHistory)
        }
    }

    private func evaluateAlerts(now: Date) {
        alertState.recoveryWatches = alerts.recoveryWatches
        let built = QuotaObservationBuilder.build(cursor: display, antigravity: antigravity, gpt: gpt, now: now)
        let events = QuotaAlertEvaluator.evaluate(
            observations: built.observations,
            expiredVendors: built.expiredVendors,
            settings: alerts.settings,
            state: &alertState
        )
        alerts.syncWatches(alertState.recoveryWatches)
        if !events.isEmpty {
            notifier.deliver(events, now: now)
        }
    }

    private func sumOpt(_ lhs: Int?, _ rhs: Int?) -> Int? {
        switch (lhs, rhs) {
        case let (a?, b?): return a + b
        case let (a?, nil): return a
        case let (nil, b?): return b
        case (nil, nil): return nil
        }
    }
}
