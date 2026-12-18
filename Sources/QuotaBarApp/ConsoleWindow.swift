import AppKit
import QuotaBarCore
import SwiftUI

/// 悬浮窗按当前状态项显示 Cursor 或 Antigravity 的同一份数据。
struct MeterHoverRoot: View {
    var meter: Meter
    var cursor: UsageDisplay
    var antigravity: AntigravityDisplay
    var gpt: GPTDisplay
    var clock: HoverClock
    var openConsole: @MainActor () -> Void = {}

    private var now: Date { clock.now }

    var body: some View {
        let _ = clock.now
        panels.environment(\.openConsole, openConsole)
    }

    @ViewBuilder
    private var panels: some View {
        switch meter {
        case .cursorModels, .otherModels, .grokBot:
            UsagePanelView(meter: meter, display: cursor, now: now)
        case .geminiModels, .claudeGPTModels:
            AntigravityMeterView(meter: meter, display: antigravity, now: now)
        case .gpt:
            GPTMeterView(display: gpt, now: now)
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
                tint: Color(red: 0.95, green: 0.35, blue: 0.35)
            )
        case .encryptedLogin:
            return PanelMessageInfo(
                symbol: "lock.shield",
                title: L10n.text(.keychainTitle),
                message: AntigravityCopy.message(for: display) ?? L10n.text(.antigravityKeychainMessage),
                tint: Color(red: 0.96, green: 0.64, blue: 0.16)
            )
        case .unavailable:
            return PanelMessageInfo(
                symbol: "wifi.exclamationmark",
                title: L10n.text(.antigravityUnavailableTitle),
                message: AntigravityCopy.message(for: display) ?? L10n.text(.antigravityUnavailableMessage),
                tint: Color(red: 0.96, green: 0.64, blue: 0.16)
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
                PoolHeaderBar(
                    code: meter == .claudeGPTModels ? "CGM" : "GM",
                    title: meter == .claudeGPTModels ? "Claude & GPT" : "Gemini Models",
                    tint: QuotaTheme.usedColor(percent: target.usedPercent),
                    trailingText: snapshot.loginSource == .desktop ? L10n.text(.desktopApp) : L10n.text(.ide)
                )
                AntigravityPoolView(pool: target, now: now)
                PopoverFooter(fetchedAt: snapshot.fetchedAt, now: now, stale: snapshot.stale)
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

    private var periodTokens: Int? {
        if let period = pool.periodTokens { return period }
        let values = pool.models.compactMap(\.usage).filter { $0 > 0 }
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +)
    }

    private var rows: [AntigravityModelRow] {
        AntigravityPanelCopy.modelRows(models: pool.models, sharedUsedPercent: pool.usedPercent)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(pool.usedPercent.map(PercentText.format) ?? "—")
                        .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(QuotaTheme.usedColor(percent: pool.usedPercent))
                    Text(L10n.text(.fiveHourUsed))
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

            if let used = pool.usedPercent {
                QuotaMeterBar(
                    fraction: used / 100.0,
                    gradient: QuotaTheme.usedGradient(percent: used),
                    height: 7
                )
            }

            if pool.fiveHour != nil || pool.weekly != nil {
                VStack(alignment: .leading, spacing: 8) {
                    if let window = pool.fiveHour {
                        windowGauge(L10n.text(.fiveHours), window)
                    }
                    if let window = pool.weekly {
                        windowGauge(L10n.text(.weekly), window)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                )
            }

            if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.text(.weeklyModelUsage))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(L10n.format(.modelCount, rows.count))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                        let barColor = QuotaTheme.modelColor(at: index)
                        HStack(spacing: 7) {
                            Circle()
                                .fill(barColor)
                                .frame(width: 6, height: 6)
                            ModelNameLabel(name: row.name)
                            if row.showsBar {
                                QuotaMeterBar(
                                    fraction: row.fraction,
                                    gradient: LinearGradient(colors: [barColor.opacity(0.85), barColor], startPoint: .leading, endPoint: .trailing),
                                    height: 6
                                )
                            }
                            Text(row.showsBar ? row.percentText : "—")
                                .lineLimit(1)
                                .frame(width: 56, alignment: .trailing)
                                .foregroundStyle(.secondary)
                            Text(row.amountText)
                                .lineLimit(1)
                                .frame(width: 54, alignment: .trailing)
                        }
                        .font(.callout.monospacedDigit())
                    }
                }
            } else {
                Text(L10n.text(.noWeeklyUsage))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func windowGauge(_ title: String, _ window: QuotaWindow) -> some View {
        VStack(alignment: .leading, spacing: 4) {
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
                QuotaMeterBar(
                    fraction: remaining,
                    gradient: QuotaTheme.remainingGradient(fraction: remaining),
                    height: 5
                )
            }
        }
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
        VStack(spacing: 0) {
            // 顶部固定栏：同步状态、语言、手动刷新登录、厂商切换
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    let status = connectionStatus
                    ConnectionPill(tone: status.0, text: status.1)
                    Spacer()
                    ConsoleLanguageMenu(languages: model.languages)
                    Button {
                        model.manualRefresh()
                    } label: {
                        HStack(spacing: 5) {
                            if model.isRefreshing {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "arrow.clockwise")
                            }
                            Text(L10n.text(.refreshLogin))
                        }
                    }
                    .controlSize(.regular)
                    .disabled(model.isRefreshing)
                    .help(L10n.text(.refreshHelp))
                }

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
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch model.vendor {
                    case .cursor:
                        cursorBody
                    case .antigravity:
                        antigravityBody
                    case .gpt:
                        GPTConsoleSection(
                            display: model.gpt,
                            isRefreshing: model.isRefreshing,
                            now: now,
                            refresh: { model.manualRefresh() }
                        )
                    }

                    Text(L10n.text(.hoverHint))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 2)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(minWidth: 420, minHeight: 400)
    }

    @ViewBuilder
    private var cursorBody: some View {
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
                periodEnd: snapshot.periodEnd
            )
            let otherModel = PoolPanelCopy.make(
                pool: snapshot.otherModels,
                isStale: snapshot.cursorStale,
                now: now,
                periodEnd: snapshot.periodEnd
            )
            let grokModel = GrokPanelCopy.make(usage: snapshot.grokBot, now: now, isStale: snapshot.grokStale)

            let totalPeriod = sumOptional(snapshot.cursorModels.periodTokens, snapshot.otherModels.periodTokens)
            let totalToday = sumOptional(snapshot.cursorModels.todayTokens, snapshot.otherModels.todayTokens)

            HStack(spacing: 8) {
                SummaryMetricTile(label: L10n.text(.periodTokens), value: totalPeriod.map(TokenQuantity.format) ?? "—")
                SummaryMetricTile(label: L10n.text(.todayTokens), value: totalToday.map(TokenQuantity.format) ?? "—")
                SummaryMetricTile(label: L10n.text(.planCycle), value: cursorModel.expiryText ?? "—")
            }

            QuotaCard {
                PoolHeaderBar(
                    code: "CM",
                    title: "Cursor Models",
                    tint: QuotaTheme.usedColor(percent: snapshot.cursorModels.percent)
                )
                CursorPoolContentView(
                    model: cursorModel,
                    percent: snapshot.cursorModels.percent,
                    showExpiry: false,
                    showStale: false
                )
            }

            QuotaCard {
                PoolHeaderBar(
                    code: "OM",
                    title: "Other Models",
                    tint: QuotaTheme.usedColor(percent: snapshot.otherModels.percent)
                )
                CursorPoolContentView(
                    model: otherModel,
                    percent: snapshot.otherModels.percent,
                    showExpiry: false,
                    showStale: false
                )
            }

            QuotaCard {
                PoolHeaderBar(
                    code: "GB",
                    title: "Grok Bot",
                    tint: QuotaTheme.usedColor(percent: snapshot.grokBot.percent),
                    trailingText: grokModel.resetText
                )
                GrokBotContentView(
                    model: grokModel,
                    percent: snapshot.grokBot.percent,
                    showResetInline: false,
                    showStale: false
                )
            }
        }
    }

    @ViewBuilder
    private var antigravityBody: some View {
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
                SummaryMetricTile(
                    label: L10n.text(.planCycle),
                    value: AntigravitySummaryCopy.cycleText(
                        now: now,
                        geminiReset: snapshot.boards.gemini.weekly?.resetAt,
                        otherReset: snapshot.boards.other.weekly?.resetAt
                    )
                )
            }

            QuotaCard {
                PoolHeaderBar(
                    code: "GM",
                    title: "Gemini Models",
                    tint: QuotaTheme.usedColor(percent: snapshot.boards.gemini.usedPercent)
                )
                AntigravityPoolView(pool: snapshot.boards.gemini, now: now)
            }

            QuotaCard {
                PoolHeaderBar(
                    code: "CGM",
                    title: "Claude & GPT",
                    tint: QuotaTheme.usedColor(percent: snapshot.boards.other.usedPercent)
                )
                AntigravityPoolView(pool: snapshot.boards.other, now: now)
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
