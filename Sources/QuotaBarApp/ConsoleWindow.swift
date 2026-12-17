import AppKit
import QuotaBarCore
import SwiftUI

/// 悬浮窗按当前状态项显示 Cursor 或 Antigravity 的同一份数据。
struct MeterHoverRoot: View {
    var meter: Meter
    var cursor: UsageDisplay
    var antigravity: AntigravityDisplay
    var gpt: GPTDisplay
    var now: Date

    var body: some View {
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
                title: "未检测到 Antigravity 登录",
                message: AntigravityCopy.message(for: display) ?? "未检测到本机 Antigravity 登录。",
                tint: .secondary
            )
        case .loginExpired:
            return PanelMessageInfo(
                symbol: "key.slash",
                title: "Antigravity 登录已失效",
                message: AntigravityCopy.message(for: display) ?? "保存的 Antigravity 登录被服务器拒绝，请重新登录。",
                tint: Color(red: 0.95, green: 0.35, blue: 0.35)
            )
        case .encryptedLogin:
            return PanelMessageInfo(
                symbol: "lock.shield",
                title: "需要钥匙串授权",
                message: AntigravityCopy.message(for: display) ?? "请允许 QuotaBar 读取钥匙串。",
                tint: Color(red: 0.96, green: 0.64, blue: 0.16)
            )
        case .unavailable:
            return PanelMessageInfo(
                symbol: "wifi.exclamationmark",
                title: "配额暂时无法更新",
                message: AntigravityCopy.message(for: display) ?? "Antigravity 配额暂时无法更新。",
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
                EmptyStateCard(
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
                    trailingText: snapshot.loginSource == .desktop ? "桌面应用" : "IDE"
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
                    Text("5 小时已用")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(periodTokens.map(TokenQuantity.format) ?? "—")
                        .font(.title3.weight(.semibold).monospacedDigit())
                    Text("本周 Tokens")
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
                        windowGauge("5 小时", window)
                    }
                    if let window = pool.weekly {
                        windowGauge("每周", window)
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
                        Text("本周模型用量")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(rows.count) 个模型")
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
                Text("本周暂无模型消耗")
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
                return (stale ? .stale : .online, stale ? "数据已过期 · \(sync)" : sync)
            case .signedOut:
                return (.offline, "未登录")
            case .loginExpired:
                return (.offline, "登录已失效")
            case .encryptedLogin:
                return (.stale, "等待钥匙串授权")
            case .unavailable:
                return (.stale, "暂时不可用")
            }
        case .antigravity:
            switch model.antigravity {
            case .ready(let snapshot):
                let source = snapshot.loginSource == .desktop ? "桌面应用" : "IDE"
                let sync = QuotaTheme.syncTimeText(fetchedAt: snapshot.fetchedAt, now: now)
                if snapshot.stale {
                    return (.stale, "数据已过期 · \(source)")
                }
                return (.online, "\(source) · \(sync)")
            case .signedOut:
                return (.offline, "未登录")
            case .loginExpired:
                return (.offline, "登录已失效")
            case .encryptedLogin:
                return (.stale, "等待钥匙串授权")
            case .unavailable:
                return (.stale, "暂时不可用")
            }
        case .gpt:
            return GPTConsoleStatus.text(display: model.gpt, now: now)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // 顶部固定栏：品牌状态、手动刷新登录、厂商切换
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text("QuotaBar")
                        .font(.headline)
                    let status = connectionStatus
                    ConnectionPill(tone: status.0, text: status.1)
                    Spacer()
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
                            Text("刷新登录")
                        }
                    }
                    .controlSize(.regular)
                    .disabled(model.isRefreshing)
                    .help("重新读取本机登录状态并刷新当前模式用量")
                }

                Picker("厂商", selection: Binding(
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

                    Text("提示：悬停菜单栏各项可快速预览对应模型池明细")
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
                actionTitle: "重新检测登录",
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
                SummaryMetricTile(label: "本期总 Tokens", value: totalPeriod.map(TokenQuantity.format) ?? "—")
                SummaryMetricTile(label: "今日总 Tokens", value: totalToday.map(TokenQuantity.format) ?? "—")
                SummaryMetricTile(label: "套餐周期", value: cursorModel.expiryText ?? "—")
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
                actionTitle: "重新检测登录",
                isBusy: model.isRefreshing,
                action: { model.manualRefresh() }
            )
        } else if case .ready(let snapshot) = model.antigravity {
            let totalPeriod = sumOptional(snapshot.boards.gemini.periodTokens, snapshot.boards.other.periodTokens)
            let totalToday = sumOptional(snapshot.boards.gemini.todayTokens, snapshot.boards.other.todayTokens)

            HStack(spacing: 8) {
                SummaryMetricTile(label: "本期总 Tokens", value: totalPeriod.map(TokenQuantity.format) ?? "—")
                SummaryMetricTile(label: "今日总 Tokens", value: totalToday.map(TokenQuantity.format) ?? "—")
                SummaryMetricTile(
                    label: "套餐周期",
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
