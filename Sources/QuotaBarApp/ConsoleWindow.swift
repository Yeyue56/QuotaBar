import AppKit
import QuotaBarCore
import SwiftUI

/// 悬浮窗按当前状态项显示 Cursor 或 Antigravity 的同一份数据。
struct MeterHoverRoot: View {
    var meter: Meter
    var cursor: UsageDisplay
    var antigravity: AntigravityDisplay
    var now: Date

    var body: some View {
        switch meter {
        case .cursorModels, .otherModels, .grokBot:
            UsagePanelView(meter: meter, display: cursor, now: now)
        case .geminiModels, .claudeGPTModels:
            AntigravityMeterView(meter: meter, display: antigravity, now: now)
        }
    }
}

struct AntigravityMeterView: View {
    var meter: Meter
    var display: AntigravityDisplay
    var now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let message = AntigravityCopy.message(for: display) {
                Text(message)
            } else if case .ready(let snapshot) = display {
                AntigravityPoolView(pool: pool(snapshot.boards), now: now, stale: snapshot.stale)
            }
        }
        .padding(14)
        .frame(width: 320, alignment: .leading)
    }

    private func pool(_ boards: AntigravityBoards) -> AntigravityPool {
        meter == .claudeGPTModels ? boards.other : boards.gemini
    }
}

struct AntigravityPoolView: View {
    var pool: AntigravityPool
    var now: Date
    var stale: Bool
    var showStaleNote: Bool = true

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
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(pool.usedPercent.map(PercentText.format) ?? "—")
                    .font(.title.monospacedDigit())
                Spacer()
                Text(periodTokens.map(TokenQuantity.format) ?? "—")
                    .font(.title2.monospacedDigit())
            }
            if let window = pool.fiveHour {
                windowLine("5 小时", window)
            }
            if let window = pool.weekly {
                windowLine("每周", window)
            }
            if !rows.isEmpty {
                Divider()
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 8) {
                        ModelNameLabel(name: row.name)
                        if row.showsBar {
                            ProgressBar(fraction: row.fraction)
                        }
                        Text(row.showsBar ? row.percentText : "—")
                            .lineLimit(1)
                            .frame(width: 58, alignment: .trailing)
                        Text(row.amountText)
                            .lineLimit(1)
                            .frame(width: 56, alignment: .trailing)
                    }
                    .font(.callout.monospacedDigit())
                }
            }
            if stale && showStaleNote {
                Text("数据已过期").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func windowLine(_ title: String, _ window: QuotaWindow) -> some View {
        HStack {
            Text("\(title) \(AntigravityPanelCopy.remainingText(fraction: window.remainingFraction, amount: window.remainingAmount))")
            Spacer()
            Text(AntigravityPanelCopy.resetText(now: now, resetAt: window.resetAt, remainingFraction: window.remainingFraction))
        }
        .font(.body)
    }
}

struct ConsoleView: View {
    var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker("厂商", selection: Binding(
                    get: { model.vendor },
                    set: { model.select($0) }
                )) {
                    Text("Cursor").tag(VendorID.cursor)
                    Text("Antigravity").tag(VendorID.antigravity)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                switch model.vendor {
                case .cursor:
                    cursorBody
                case .antigravity:
                    antigravityBody
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 380, minHeight: 280)
    }

    @ViewBuilder
    private var cursorBody: some View {
        if let message = CursorPanelMessage.text(for: model.display) {
            Text(message).frame(maxWidth: .infinity, alignment: .leading)
        } else if case .ready(let snapshot) = model.display {
            let now = Date()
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

            Text("CM · Cursor Models").font(.headline)
            CursorPoolContentView(model: cursorModel, showExpiry: false, showStale: false)
            Divider()
            Text("OM · Other Models").font(.headline)
            CursorPoolContentView(model: otherModel, showExpiry: false, showStale: false)
            Divider()
            Text("GB · Grok Bot").font(.headline)
            GrokBotContentView(model: grokModel, showStale: false)

            if cursorModel.expiryText != nil || snapshot.cursorStale || snapshot.grokStale {
                HStack {
                    if let expiry = cursorModel.expiryText {
                        Text(expiry)
                    }
                    Spacer()
                    if snapshot.cursorStale || snapshot.grokStale {
                        Text("数据已过期")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var antigravityBody: some View {
        if let message = AntigravityCopy.message(for: model.antigravity) {
            Text(message).frame(maxWidth: .infinity, alignment: .leading)
        } else if case .ready(let snapshot) = model.antigravity {
            Text("GM · Gemini Models").font(.headline)
            AntigravityPoolView(pool: snapshot.boards.gemini, now: Date(), stale: snapshot.stale, showStaleNote: false)
            Divider()
            Text("CGM · Claude & GPT").font(.headline)
            AntigravityPoolView(pool: snapshot.boards.other, now: Date(), stale: snapshot.stale, showStaleNote: false)
            HStack {
                Text(snapshot.loginSource.consoleLine)
                Spacer()
                if snapshot.stale {
                    Text("数据已过期")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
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
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.setContentSize(NSSize(width: 400, height: 560))
            window.isReleasedWhenClosed = false
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
