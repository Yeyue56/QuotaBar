import Foundation

/**
 * 模块：菜单栏动态槽位与焦点状态
 * 职责：结合当前厂商、用量快照、百分比展示模式与卡片可见性，生成菜单栏最终展示槽位与悬停焦点转移。
 * 边界：纯值计算，不持有 NSStatusItem，不依赖 AppKit 或 SwiftUI。
 */
public enum MenuBarSlotKind: Equatable, Hashable, Sendable {
    case meter(Meter)
    case gptWindow(key: String, index: Int)
    /// 当前厂商的全部卡片都被关闭时，保留单一紧凑图标以便随时重新打开控制台。
    case hiddenFallback
}

public struct MenuBarSlot: Equatable, Sendable {
    public var kind: MenuBarSlotKind
    public var label: StatusItemLabel
    public var width: Double

    public init(kind: MenuBarSlotKind, label: StatusItemLabel, width: Double) {
        self.kind = kind
        self.label = label
        self.width = width
    }
}

public enum MenuBarSlotBuilder {
    public static func slots(
        vendor: VendorID,
        cursor: UsageDisplay,
        antigravity: AntigravityDisplay,
        gpt: GPTDisplay,
        visibility: MenuBarVisibility,
        mode: PercentDisplayMode = .used,
        now: Date = Date()
    ) -> [MenuBarSlot] {
        switch vendor {
        case .cursor:
            return cursorSlots(display: cursor, visibility: visibility, mode: mode, now: now)
        case .antigravity:
            return antigravitySlots(display: antigravity, visibility: visibility, mode: mode, now: now)
        case .gpt:
            return gptSlots(display: gpt, visibility: visibility, mode: mode, now: now)
        }
    }

    private static func cursorSlots(
        display: UsageDisplay,
        visibility: MenuBarVisibility,
        mode: PercentDisplayMode,
        now: Date
    ) -> [MenuBarSlot] {
        let baseLabels = DisplayUpdate.labels(for: display, mode: mode)
        let order = MeterOrder.visualOrder(for: .cursor)
        let visible = zip(order, baseLabels).compactMap { meter, base -> MenuBarSlot? in
            guard visibility.isVisible(meter) else { return nil }
            let label: StatusItemLabel
            if case .ready(let snapshot) = display {
                let resetAt: Date?
                let name: String
                switch meter {
                case .cursorModels:
                    resetAt = QuotaDepletion.cursorResetAt(pool: snapshot.cursorModels, periodEnd: snapshot.periodEnd)
                    name = "Cursor Models"
                case .otherModels:
                    resetAt = QuotaDepletion.cursorResetAt(pool: snapshot.otherModels, periodEnd: snapshot.periodEnd)
                    name = "Other Models"
                case .grokBot:
                    resetAt = QuotaDepletion.grokResetAt(usage: snapshot.grokBot)
                    name = "Grok Bot"
                default:
                    resetAt = nil
                    name = base.abbreviation
                }
                label = AdaptiveMenuValue.applying(resetAt: resetAt, now: now, itemName: name, fallback: base)
            } else {
                label = base
            }
            return MenuBarSlot(kind: .meter(meter), label: label, width: width(for: label.percentText, base: 42))
        }
        return visible.isEmpty ? [fallbackSlot()] : visible
    }

    private static func antigravitySlots(
        display: AntigravityDisplay,
        visibility: MenuBarVisibility,
        mode: PercentDisplayMode,
        now: Date
    ) -> [MenuBarSlot] {
        let labels: [StatusItemLabel]
        switch display {
        case .ready(let snapshot):
            let gm = AdaptiveMenuValue.applying(
                resetAt: QuotaDepletion.antigravityResetAt(pool: snapshot.boards.gemini, now: now),
                now: now,
                itemName: "Gemini Models",
                fallback: MenuBarLabel.gemini(snapshot.boards.gemini, mode: mode)
            )
            let cgm = AdaptiveMenuValue.applying(
                resetAt: QuotaDepletion.antigravityResetAt(pool: snapshot.boards.other, now: now),
                now: now,
                itemName: "Claude and GPT models",
                fallback: MenuBarLabel.claudeAndGPT(snapshot.boards.other, mode: mode)
            )
            labels = [gm, cgm]
        case .signedOut, .loginExpired, .encryptedLogin, .unavailable:
            labels = MenuBarLabel.antigravityPlaceholders()
        }
        let order = MeterOrder.visualOrder(for: .antigravity)
        let visible = zip(order, labels).compactMap { meter, label -> MenuBarSlot? in
            guard visibility.isVisible(meter) else { return nil }
            let base: Double = meter == .claudeGPTModels ? 56 : 42
            return MenuBarSlot(kind: .meter(meter), label: label, width: width(for: label.percentText, base: base))
        }
        return visible.isEmpty ? [fallbackSlot()] : visible
    }

    private static func gptSlots(
        display: GPTDisplay,
        visibility: MenuBarVisibility,
        mode: PercentDisplayMode,
        now: Date
    ) -> [MenuBarSlot] {
        guard case .ready(let snapshot) = display, snapshot.notice == nil, !snapshot.windows.isEmpty else {
            return [MenuBarSlot(kind: .meter(.gpt), label: GPTMenuLabel.placeholderLabel, width: 42)]
        }
        let keys = GPTWindowKey.keys(for: snapshot.windows)
        let visible = snapshot.windows.enumerated().compactMap { index, window -> MenuBarSlot? in
            let key = keys[index]
            guard visibility.isVisible(key) else { return nil }
            let base = GPTMenuLabel.windowLabel(window, providerName: snapshot.providerName, mode: mode)
            let resetAt = QuotaDepletion.gptResetAt(windowAt: index, in: snapshot.windows, now: now)
            let label = AdaptiveMenuValue.applying(
                resetAt: resetAt,
                now: now,
                itemName: "\(snapshot.providerName) \(window.code)",
                fallback: base
            )
            return MenuBarSlot(kind: .gptWindow(key: key, index: index), label: label, width: width(for: label.percentText, base: 42))
        }
        return visible.isEmpty ? [fallbackSlot()] : visible
    }

    /// 6 字符紧凑倒计时（如 `23h59m`）适度放宽至 48pt，更长币种余额放宽至 68pt，防止贴边。
    private static func width(for text: String, base: Double) -> Double {
        if text.count > 6 { return max(base, 68) }
        if text.count == 6 && !text.hasSuffix("%") { return max(base, 48) }
        return base
    }

    private static func fallbackSlot() -> MenuBarSlot {
        MenuBarSlot(
            kind: .hiddenFallback,
            label: StatusItemLabel(
                abbreviation: "QB",
                percentText: "",
                accessibilityText: L10n.text(.openConsole)
            ),
            width: 28
        )
    }
}

public enum SlotFocus {
    /// 某个状态栏槽位进入显示面板的相位时，其余槽位立即回到 idle。
    public static func apply(
        phases: [MenuBarSlotKind: HoverPhase],
        slot: MenuBarSlotKind,
        event: HoverEvent
    ) -> [MenuBarSlotKind: HoverPhase] {
        var next = phases
        let reduced = HoverReducer.reduce(phases[slot] ?? .idle, event)
        next[slot] = reduced
        if reduced.showsPanel {
            for key in next.keys where key != slot {
                next[key] = .idle
            }
        }
        return next
    }

    /// 菜单栏槽位变化后，清理已经隐藏或移除槽位的悬停相位。
    public static func pruning(
        phases: [MenuBarSlotKind: HoverPhase],
        keeping active: [MenuBarSlotKind]
    ) -> [MenuBarSlotKind: HoverPhase] {
        let kept = Set(active)
        return phases.filter { kept.contains($0.key) }
    }
}
