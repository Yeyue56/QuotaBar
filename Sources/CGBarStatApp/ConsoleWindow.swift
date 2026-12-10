import AppKit
import CGBarStatCore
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

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(pool.usedPercent.map(PercentText.format) ?? "—")
                .font(.title.monospacedDigit())
            if let window = pool.fiveHour {
                windowBlock("5 小时", window)
            }
            if let window = pool.weekly {
                windowBlock("每周", window)
            }
            ForEach(Array(AntigravityPanelCopy.modelRows(models: pool.models).enumerated()), id: \.offset) { _, row in
                HStack(spacing: 8) {
                    Text(row.name).lineLimit(1)
                    if row.showsBar {
                        ProgressBar(fraction: row.fraction)
                        Text(row.percentText).frame(width: 52, alignment: .trailing)
                    }
                    Text(row.amountText).frame(width: 48, alignment: .trailing)
                }
                .font(.callout.monospacedDigit())
            }
            if stale {
                Text("数据已过期").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func windowBlock(_ title: String, _ window: QuotaWindow) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(title) \(AntigravityPanelCopy.remainingText(fraction: window.remainingFraction, amount: window.remainingAmount))")
            Text(AntigravityPanelCopy.resetText(now: now, resetAt: window.resetAt))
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
                    ForEach(MeterOrder.visualOrder, id: \.self) { meter in
                        UsagePanelView(meter: meter, display: model.display, now: Date())
                    }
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
    private var antigravityBody: some View {
        if let message = AntigravityCopy.message(for: model.antigravity) {
            Text(message).frame(maxWidth: .infinity, alignment: .leading)
        } else if case .ready(let snapshot) = model.antigravity {
            Text("GM").font(.headline)
            AntigravityPoolView(pool: snapshot.boards.gemini, now: Date(), stale: snapshot.stale)
            Text("CGM").font(.headline)
            AntigravityPoolView(pool: snapshot.boards.other, now: Date(), stale: snapshot.stale)
            Text(snapshot.loginSource.consoleLine)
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
            window.title = "CGBarStat"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.setContentSize(NSSize(width: 400, height: 560))
            window.isReleasedWhenClosed = false
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
