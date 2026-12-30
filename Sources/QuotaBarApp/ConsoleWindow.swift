import AppKit
import QuotaBarCore
import SwiftUI

/// 悬浮窗按当前状态项槽位显示 Cursor、Antigravity、GPT 或兜底提示。
struct MeterHoverRoot: View {
    var slot: MenuBarSlotKind
    var cursor: UsageDisplay
    var antigravity: AntigravityDisplay
    var gpt: GPTDisplay
    var clock: HoverClock
    var mode: PercentDisplayMode = .used
    var burnHistory: BurnHistoryData = BurnHistoryData()
    var recoveryWatches: Set<String> = []
    var onToggleRecoveryWatch: ((String) -> Void)? = nil
    var openConsole: @MainActor () -> Void = {}

    private var now: Date { clock.now }

    var body: some View {
        let _ = clock.now
        panels.environment(\.openConsole, openConsole)
    }

    @ViewBuilder
    private var panels: some View {
        switch slot {
        case .meter(let meter):
            switch meter {
            case .cursorModels, .otherModels, .grokBot:
                UsagePanelView(
                    meter: meter,
                    display: cursor,
                    now: now,
                    mode: mode,
                    burnHistory: burnHistory,
                    recoveryWatches: recoveryWatches,
                    onToggleRecoveryWatch: onToggleRecoveryWatch
                )
            case .geminiModels, .claudeGPTModels:
                AntigravityMeterView(
                    meter: meter,
                    display: antigravity,
                    now: now,
                    mode: mode,
                    burnHistory: burnHistory,
                    recoveryWatches: recoveryWatches,
                    onToggleRecoveryWatch: onToggleRecoveryWatch
                )
            case .gpt:
                GPTMeterView(
                    display: gpt,
                    now: now,
                    mode: mode,
                    burnHistory: burnHistory,
                    recoveryWatches: recoveryWatches,
                    onToggleRecoveryWatch: onToggleRecoveryWatch
                )
            }
        case .gptWindow(_, let index):
            GPTMeterView(
                display: gpt,
                now: now,
                mode: mode,
                windowIndex: index,
                burnHistory: burnHistory,
                recoveryWatches: recoveryWatches,
                onToggleRecoveryWatch: onToggleRecoveryWatch
            )
        case .hiddenFallback:
            HiddenMenuBarHoverView()
        }
    }
}

enum AntigravityPanelMessage {
    static func info(for display: AntigravityDisplay) -> PanelMessageInfo? {
        switch display {
        case .signedOut:
            return PanelMessageInfo(
                symbol: "person.crop.circle.badge.questionmark",
                title: L10n.text(.antigravitySignedOutTitle),
                message: AntigravityCopy.message(for: display) ?? L10n.text(.antigravitySignedOutMessage),
                tint: .secondary
            )
        case .loginExpired:
            return PanelMessageInfo(
                symbol: "key.slash",
                title: L10n.text(.antigravityExpiredTitle),
                message: AntigravityCopy.message(for: display) ?? L10n.text(.antigravityExpiredMessage),
                tint: QuotaPalette.offlineDot
            )
        case .encryptedLogin:
            return PanelMessageInfo(
                symbol: "lock.shield",
                title: L10n.text(.keychainTitle),
                message: AntigravityCopy.message(for: display) ?? L10n.text(.antigravityKeychainMessage),
                tint: QuotaPalette.staleDot
            )
        case .unavailable:
            return PanelMessageInfo(
                symbol: "wifi.exclamationmark",
                title: L10n.text(.antigravityUnavailableTitle),
                message: AntigravityCopy.message(for: display) ?? L10n.text(.antigravityUnavailableMessage),
                tint: QuotaPalette.staleDot
            )
        case .ready:
            return nil
        }
    }
}

struct AntigravityMeterView: View {
    var meter: Meter
    var display: AntigravityDisplay
    var now: Date
    var mode: PercentDisplayMode = .used
    var burnHistory: BurnHistoryData = BurnHistoryData()
    var recoveryWatches: Set<String> = []
    var onToggleRecoveryWatch: ((String) -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let info = AntigravityPanelMessage.info(for: display) {
                HoverEmptyCard(
                    symbol: info.symbol,
                    title: info.title,
                    message: info.message,
                    tint: info.tint
                )
            } else if case .ready(let snapshot) = display {
                let target = pool(snapshot.boards)
                let poolKey = meter == .claudeGPTModels ? QuotaPoolID.claudeGPTModels : QuotaPoolID.geminiModels
                let burn = QuotaBurnAnalyzer.estimate(samples: burnHistory.samples[poolKey] ?? [], currentUsedPercent: target.usedPercent, resetAt: target.fiveHour?.resetAt, now: now)
                let exhausted = QuotaDepletion.antigravityResetAt(pool: target, now: now) != nil || QuotaDepletion.isExhausted(usedPercent: target.usedPercent)
                PoolHeaderBar(
                    code: meter == .claudeGPTModels ? "CGM" : "GM",
                    title: meter == .claudeGPTModels ? "Claude & GPT" : "Gemini Models",
                    tint: QuotaPercentStyle.color(usedPercent: target.usedPercent, mode: mode),
                    trailingText: snapshot.loginSource == .desktop ? L10n.text(.desktopApp) : L10n.text(.ide)
                )
                AntigravityPoolView(pool: target, now: now, mode: mode, burn: burn)
                PopoverFooter(
                    fetchedAt: snapshot.fetchedAt,
                    now: now,
                    stale: snapshot.stale,
                    recoveryWatch: exhausted && onToggleRecoveryWatch != nil
                        ? (recoveryWatches.contains(poolKey), { onToggleRecoveryWatch?(poolKey) })
                        : nil
                )
            }
        }
        .padding(14)
        .frame(width: 344, alignment: .leading)
    }

    private func pool(_ boards: AntigravityBoards) -> AntigravityPool {
        meter == .claudeGPTModels ? boards.other : boards.gemini
    }
}

struct AntigravityPoolView: View {
    var pool: AntigravityPool
    var now: Date
    var mode: PercentDisplayMode = .used
    var burn: BurnEstimate? = nil

    private var periodTokens: Int? {
        if let period = pool.periodTokens { return period }
        let values = pool.models.compactMap(\.usage).filter { $0 > 0 }
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +)
    }

    var body: some View {
        let fiveHourPacing = QuotaPacing.evaluate(
            usedPercent: pool.usedPercent,
            now: now,
            resetAt: pool.fiveHour?.resetAt,
            duration: QuotaPacing.fiveHourDuration
        )
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(QuotaPercent.format(usedPercent: pool.usedPercent, mode: mode))
                        .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(QuotaPercentStyle.color(usedPercent: pool.usedPercent, mode: mode))
                    Text(QuotaPercent.fiveHourCaption(mode: mode))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(periodTokens.map(TokenQuantity.format) ?? "—")
                        .font(.title3.weight(.semibold).monospacedDigit())
                    Text(L10n.text(.weeklyTokens))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if let fraction = QuotaPercent.fraction(usedPercent: pool.usedPercent, mode: mode) {
                QuotaPacingBar(
                    fraction: fraction,
                    gradient: QuotaPercentStyle.gradient(usedPercent: pool.usedPercent, mode: mode),
                    height: 7,
                    pacing: fiveHourPacing,
                    mode: mode
                )
            }
            QuotaPacingCaption(pacing: fiveHourPacing, burn: burn, mode: mode, now: now)

            if pool.fiveHour != nil || pool.weekly != nil {
                VStack(alignment: .leading, spacing: 8) {
                    if let window = pool.fiveHour {
                        windowGauge(L10n.text(.fiveHours), window, duration: QuotaPacing.fiveHourDuration)
                    }
                    if let window = pool.weekly {
                        windowGauge(L10n.text(.weekly), window, duration: QuotaPacing.weekDuration)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                )
            }

            ModelDistributionSection(
                title: L10n.text(.weeklyModelUsage),
                periodRows: ModelDistributionCopy.antigravityRows(pool: pool, scope: .period),
                todayRows: ModelDistributionCopy.antigravityRows(pool: pool, scope: .today),
                emptyPeriodText: L10n.text(.noWeeklyUsage)
            )
        }
    }

    private func windowGauge(_ title: String, _ window: QuotaWindow, duration: TimeInterval) -> some View {
        let used = window.remainingFraction.map { (1 - $0) * 100 }
        let pacing = QuotaPacing.evaluate(usedPercent: used, now: now, resetAt: window.resetAt, duration: duration)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.callout.weight(.medium))
                Text(AntigravityPanelCopy.remainingText(fraction: window.remainingFraction, amount: window.remainingAmount))
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(QuotaTheme.remainingColor(fraction: window.remainingFraction))
                Spacer(minLength: 4)
                Text(AntigravityPanelCopy.resetText(now: now, resetAt: window.resetAt, remainingFraction: window.remainingFraction))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if let remaining = window.remainingFraction, remaining.isFinite {
                QuotaPacingBar(
                    fraction: remaining,
                    gradient: QuotaTheme.remainingGradient(fraction: remaining),
                    height: 5,
                    pacing: pacing,
                    mode: .remaining
                )
            }
        }
        .hoverTooltip(pacing.map { QuotaPacing.tooltipText($0, mode: .remaining) })
    }
}

struct ConsoleView: View {
    var model: AppModel

    private var now: Date { Date() }

    private var connectionStatus: (ConnectionPill.Tone, String) {
        switch model.vendor {
        case .cursor:
            switch model.display {
            case .ready(let snapshot):
                let stale = snapshot.cursorStale || snapshot.grokStale
                let sync = QuotaTheme.syncTimeText(fetchedAt: snapshot.fetchedAt, now: now)
                return (stale ? .stale : .online, stale ? L10n.format(.staleWithTime, sync) : sync)
            case .signedOut:
                return (.offline, L10n.text(.signedOut))
            case .loginExpired:
                return (.offline, L10n.text(.loginExpired))
            case .encryptedLogin:
                return (.stale, L10n.text(.waitingKeychain))
            case .unavailable:
                return (.stale, L10n.text(.temporarilyUnavailable))
            }
        case .antigravity:
            switch model.antigravity {
            case .ready(let snapshot):
                let source = snapshot.loginSource == .desktop ? L10n.text(.desktopApp) : L10n.text(.ide)
                let sync = QuotaTheme.syncTimeText(fetchedAt: snapshot.fetchedAt, now: now)
                if snapshot.stale {
                    return (.stale, L10n.format(.staleWithTime, source))
                }
                return (.online, L10n.format(.joined, source, sync))
            case .signedOut:
                return (.offline, L10n.text(.signedOut))
            case .loginExpired:
                return (.offline, L10n.text(.loginExpired))
            case .encryptedLogin:
                return (.stale, L10n.text(.waitingKeychain))
            case .unavailable:
                return (.stale, L10n.text(.temporarilyUnavailable))
            }
        case .gpt:
            return GPTConsoleStatus.text(display: model.gpt, now: now)
        }
    }

    var body: some View {
        let language = model.languages.current
        let mode = model.percentMode.current
        let _ = model.visibility.current
        let _ = model.workflow.current
        let _ = model.alerts.recoveryWatches
        VStack(spacing: 0) {
            // 顶部固定栏：同步状态、语言、偏好设置、手动刷新登录、厂商切换、共用百分比模式
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    let status = connectionStatus
                    ConnectionPill(tone: status.0, text: status.1)
                        .layoutPriority(-1)
                    Spacer(minLength: 8)
                    ConsoleLanguageMenu(languages: model.languages)
                    ConsoleSettingsButton(
                        workflow: model.workflow,
                        alerts: model.alerts,
                        launchAtLogin: model.launchAtLogin,
                        language: language,
                        onToggleLaunchAtLogin: { model.toggleLaunchAtLogin() },
                        onCopyDiagnostics: { model.copyRedactedDiagnostics() },
                        onQuit: { model.quitApp() }
                    )
                    Button {
                        model.manualRefresh()
                    } label: {
                        HStack(spacing: 5) {
                            ZStack {
                                if model.isRefreshing {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                }
                            }
                            .frame(width: 14, height: 14)
                            Text(L10n.text(.refreshLogin))
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .focusEffectDisabled()
                    .fixedSize()
                    .disabled(model.isRefreshing)
                    .help(L10n.text(.refreshHelp))
                }

                VStack(alignment: .leading, spacing: 8) {
                    Picker(L10n.text(.vendorPicker), selection: Binding(
                        get: { model.vendor },
                        set: { model.select($0) }
                    )) {
                        Text("Cursor").tag(VendorID.cursor)
                        Text("Antigravity").tag(VendorID.antigravity)
                        Text("GPT").tag(VendorID.gpt)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .focusEffectDisabled()

                    ConsolePercentModeControl(percentMode: model.percentMode, language: language)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch model.vendor {
                    case .cursor:
                        cursorBody(mode: mode)
                    case .antigravity:
                        antigravityBody(mode: mode)
                    case .gpt:
                        GPTConsoleSection(
                            display: model.gpt,
                            isRefreshing: model.isRefreshing,
                            now: now,
                            mode: mode,
                            visibility: model.visibility,
                            burnHistory: model.burnHistory,
                            recoveryWatches: model.alerts.recoveryWatches,
                            onToggleRecoveryWatch: { model.toggleRecoveryWatch($0) },
                            refresh: { model.manualRefresh() }
                        )
                    }
                }
                .animation(.easeOut(duration: 0.18), value: mode)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            ConsoleFooterBar(version: AppVersion.current, language: language)
        }
        .frame(minWidth: 420, minHeight: 400)
    }

    @ViewBuilder
    private func cursorBody(mode: PercentDisplayMode) -> some View {
        if let info = CursorPanelMessage.info(for: model.display) {
            EmptyStateCard(
                symbol: info.symbol,
                title: info.title,
                message: info.message,
                tint: info.tint,
                actionTitle: L10n.text(.recheckLogin),
                isBusy: model.isRefreshing,
                action: { model.manualRefresh() }
            )
        } else if case .ready(let snapshot) = model.display {
            let cursorModel = PoolPanelCopy.make(
                pool: snapshot.cursorModels,
                isStale: snapshot.cursorStale,
                now: now,
                periodEnd: snapshot.periodEnd,
                mode: mode
            )
            let otherModel = PoolPanelCopy.make(
                pool: snapshot.otherModels,
                isStale: snapshot.cursorStale,
                now: now,
                periodEnd: snapshot.periodEnd,
                mode: mode
            )
            let grokModel = GrokPanelCopy.make(usage: snapshot.grokBot, now: now, isStale: snapshot.grokStale, mode: mode)

            let totalPeriod = sumOptional(snapshot.cursorModels.periodTokens, snapshot.otherModels.periodTokens)
            let totalToday = sumOptional(snapshot.cursorModels.todayTokens, snapshot.otherModels.todayTokens)

            HStack(spacing: 8) {
                SummaryMetricTile(label: L10n.text(.periodTokens), value: totalPeriod.map(TokenQuantity.format) ?? "—")
                SummaryMetricTile(label: L10n.text(.todayTokens), value: totalToday.map(TokenQuantity.format) ?? "—")
                SummaryMetricTile(label: L10n.text(.planCycle), value: cursorModel.expiryText ?? "—")
            }

            DailyTrendCard(buckets: model.dailyTrendBuckets(for: .cursor, now: now), language: model.languages.current)

            let cmPacing = QuotaPacing.evaluate(usedPercent: snapshot.cursorModels.percent, now: now, windowStart: snapshot.periodStart, windowEnd: snapshot.periodEnd)
            let cmBurn = model.burnEstimate(poolKey: QuotaPoolID.cursorModels, usedPercent: snapshot.cursorModels.percent, resetAt: snapshot.periodEnd, now: now)
            let cmExhausted = QuotaDepletion.isExhausted(usedPercent: snapshot.cursorModels.percent)
            QuotaCard {
                CardVisibilityHeader(
                    code: "CM",
                    title: "Cursor Models",
                    tint: QuotaPercentStyle.color(usedPercent: snapshot.cursorModels.percent, mode: mode),
                    isShownInMenuBar: model.visibility.isVisible(.cursorModels),
                    onToggle: { model.visibility.setVisible($0, for: .cursorModels) },
                    isRecoveryWatching: cmExhausted ? model.isWatchingRecovery(QuotaPoolID.cursorModels) : nil,
                    onToggleRecoveryWatch: cmExhausted ? { model.toggleRecoveryWatch(QuotaPoolID.cursorModels) } : nil
                )
                CursorPoolContentView(
                    model: cursorModel,
                    pool: snapshot.cursorModels,
                    percent: snapshot.cursorModels.percent,
                    mode: mode,
                    pacing: cmPacing,
                    burn: cmBurn,
                    now: now,
                    showExpiry: false,
                    showStale: false
                )
            }

            let omPacing = QuotaPacing.evaluate(usedPercent: snapshot.otherModels.percent, now: now, windowStart: snapshot.periodStart, windowEnd: snapshot.periodEnd)
            let omBurn = model.burnEstimate(poolKey: QuotaPoolID.otherModels, usedPercent: snapshot.otherModels.percent, resetAt: snapshot.periodEnd, now: now)
            let omExhausted = QuotaDepletion.isExhausted(usedPercent: snapshot.otherModels.percent)
            QuotaCard {
                CardVisibilityHeader(
                    code: "OM",
                    title: "Other Models",
                    tint: QuotaPercentStyle.color(usedPercent: snapshot.otherModels.percent, mode: mode),
                    isShownInMenuBar: model.visibility.isVisible(.otherModels),
                    onToggle: { model.visibility.setVisible($0, for: .otherModels) },
                    isRecoveryWatching: omExhausted ? model.isWatchingRecovery(QuotaPoolID.otherModels) : nil,
                    onToggleRecoveryWatch: omExhausted ? { model.toggleRecoveryWatch(QuotaPoolID.otherModels) } : nil
                )
                CursorPoolContentView(
                    model: otherModel,
                    pool: snapshot.otherModels,
                    percent: snapshot.otherModels.percent,
                    mode: mode,
                    pacing: omPacing,
                    burn: omBurn,
                    now: now,
                    showExpiry: false,
                    showStale: false
                )
            }

            let gbExhausted = snapshot.grokBot.allowance != .notIncluded && QuotaDepletion.isExhausted(usedPercent: snapshot.grokBot.percent)
            QuotaCard {
                CardVisibilityHeader(
                    code: "GB",
                    title: "Grok Bot",
                    tint: QuotaPercentStyle.color(usedPercent: snapshot.grokBot.percent, mode: mode),
                    trailingText: grokModel.resetText,
                    isShownInMenuBar: model.visibility.isVisible(.grokBot),
                    onToggle: { model.visibility.setVisible($0, for: .grokBot) },
                    isRecoveryWatching: gbExhausted ? model.isWatchingRecovery(QuotaPoolID.grokBot) : nil,
                    onToggleRecoveryWatch: gbExhausted ? { model.toggleRecoveryWatch(QuotaPoolID.grokBot) } : nil
                )
                GrokBotContentView(
                    model: grokModel,
                    percent: snapshot.grokBot.percent,
                    mode: mode,
                    showResetInline: false,
                    showStale: false
                )
            }
        }
    }

    @ViewBuilder
    private func antigravityBody(mode: PercentDisplayMode) -> some View {
        if let info = AntigravityPanelMessage.info(for: model.antigravity) {
            EmptyStateCard(
                symbol: info.symbol,
                title: info.title,
                message: info.message,
                tint: info.tint,
                actionTitle: L10n.text(.recheckLogin),
                isBusy: model.isRefreshing,
                action: { model.manualRefresh() }
            )
        } else if case .ready(let snapshot) = model.antigravity {
            let totalPeriod = sumOptional(snapshot.boards.gemini.periodTokens, snapshot.boards.other.periodTokens)
            let totalToday = sumOptional(snapshot.boards.gemini.todayTokens, snapshot.boards.other.todayTokens)

            HStack(spacing: 8) {
                SummaryMetricTile(label: L10n.text(.periodTokens), value: totalPeriod.map(TokenQuantity.format) ?? "—")
                SummaryMetricTile(label: L10n.text(.todayTokens), value: totalToday.map(TokenQuantity.format) ?? "—")
                AntigravityCycleTile(
                    now: now,
                    geminiReset: snapshot.boards.gemini.weekly?.resetAt,
                    otherReset: snapshot.boards.other.weekly?.resetAt
                )
            }
            .fixedSize(horizontal: false, vertical: true)

            DailyTrendCard(buckets: model.dailyTrendBuckets(for: .antigravity, now: now), language: model.languages.current)

            let gmExhausted = QuotaDepletion.antigravityResetAt(pool: snapshot.boards.gemini, now: now) != nil || QuotaDepletion.isExhausted(usedPercent: snapshot.boards.gemini.usedPercent)
            let gmBurn = model.burnEstimate(poolKey: QuotaPoolID.geminiModels, usedPercent: snapshot.boards.gemini.usedPercent, resetAt: snapshot.boards.gemini.fiveHour?.resetAt, now: now)
            QuotaCard {
                CardVisibilityHeader(
                    code: "GM",
                    title: "Gemini Models",
                    tint: QuotaPercentStyle.color(usedPercent: snapshot.boards.gemini.usedPercent, mode: mode),
                    isShownInMenuBar: model.visibility.isVisible(.geminiModels),
                    onToggle: { model.visibility.setVisible($0, for: .geminiModels) },
                    isRecoveryWatching: gmExhausted ? model.isWatchingRecovery(QuotaPoolID.geminiModels) : nil,
                    onToggleRecoveryWatch: gmExhausted ? { model.toggleRecoveryWatch(QuotaPoolID.geminiModels) } : nil
                )
                AntigravityPoolView(pool: snapshot.boards.gemini, now: now, mode: mode, burn: gmBurn)
            }

            let cgmExhausted = QuotaDepletion.antigravityResetAt(pool: snapshot.boards.other, now: now) != nil || QuotaDepletion.isExhausted(usedPercent: snapshot.boards.other.usedPercent)
            let cgmBurn = model.burnEstimate(poolKey: QuotaPoolID.claudeGPTModels, usedPercent: snapshot.boards.other.usedPercent, resetAt: snapshot.boards.other.fiveHour?.resetAt, now: now)
            QuotaCard {
                CardVisibilityHeader(
                    code: "CGM",
                    title: "Claude & GPT",
                    tint: QuotaPercentStyle.color(usedPercent: snapshot.boards.other.usedPercent, mode: mode),
                    isShownInMenuBar: model.visibility.isVisible(.claudeGPTModels),
                    onToggle: { model.visibility.setVisible($0, for: .claudeGPTModels) },
                    isRecoveryWatching: cgmExhausted ? model.isWatchingRecovery(QuotaPoolID.claudeGPTModels) : nil,
                    onToggleRecoveryWatch: cgmExhausted ? { model.toggleRecoveryWatch(QuotaPoolID.claudeGPTModels) } : nil
                )
                AntigravityPoolView(pool: snapshot.boards.other, now: now, mode: mode, burn: cgmBurn)
            }
        }
    }

    private func sumOptional(_ a: Int?, _ b: Int?) -> Int? {
        switch (a, b) {
        case let (x?, y?): return x + y
        case let (x?, nil): return x
        case let (nil, y?): return y
        case (nil, nil): return nil
        }
    }
}

@MainActor
final class ConsoleController {
    private var window: NSWindow?

    /// 打开或前置控制台。激活应用，但不改变 accessory，因此不进入 Dock。
    func show(model: AppModel) {
        if window == nil {
            let host = NSHostingController(rootView: ConsoleView(model: model))
            let window = NSWindow(contentViewController: host)
            window.title = "QuotaBar"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.minSize = NSSize(width: 420, height: 420)
            window.setContentSize(NSSize(width: 460, height: 640))
            window.isReleasedWhenClosed = false
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
