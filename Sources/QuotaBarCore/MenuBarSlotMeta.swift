import Foundation

/**
 * 模块：菜单栏多厂商槽位元数据与摘要
 * 职责：为单厂商或多厂商聚合菜单栏槽位补充已用百分比、填充比例、告警级别、过期标记与右键菜单紧凑摘要。
 * 边界：复用既有 MenuBarSlotBuilder 与耗尽判定规则，不持有 NSStatusItem，不依赖 AppKit 或 SwiftUI。
 */
public enum MenuBarSlotSeverity: Equatable, Sendable {
    case normal
    case warning
    case critical
    case exhausted
}

public struct EnrichedMenuBarSlot: Equatable, Sendable {
    public var slot: MenuBarSlot
    public var vendor: VendorID?
    public var usedPercent: Double?
    public var fillFraction: Double?
    public var severity: MenuBarSlotSeverity
    public var isStale: Bool
    public var isExhaustedCountdown: Bool

    public init(
        slot: MenuBarSlot,
        vendor: VendorID?,
        usedPercent: Double?,
        fillFraction: Double?,
        severity: MenuBarSlotSeverity,
        isStale: Bool,
        isExhaustedCountdown: Bool
    ) {
        self.slot = slot
        self.vendor = vendor
        self.usedPercent = usedPercent
        self.fillFraction = fillFraction
        self.severity = severity
        self.isStale = isStale
        self.isExhaustedCountdown = isExhaustedCountdown
    }
}

public enum MultiVendorSlotBuilder {
    private struct SnapshotContext {
        let cursor: UsageDisplay
        let antigravity: AntigravityDisplay
        let gpt: GPTDisplay
        let mode: PercentDisplayMode
        let now: Date
    }

    public static func slots(
        activeVendor: VendorID,
        scope: MenuBarScope,
        cursor: UsageDisplay,
        antigravity: AntigravityDisplay,
        gpt: GPTDisplay,
        visibility: MenuBarVisibility,
        mode: PercentDisplayMode = .used,
        now: Date = Date()
    ) -> [EnrichedMenuBarSlot] {
        let ctx = SnapshotContext(cursor: cursor, antigravity: antigravity, gpt: gpt, mode: mode, now: now)
        switch scope {
        case .singleVendor:
            return enrichedSlots(for: activeVendor, visibility: visibility, context: ctx)
        case .allVendors:
            let readyVendors = VendorID.allCases.filter { isReady(vendor: $0, context: ctx) }
            let included = readyVendors.isEmpty ? [activeVendor] : readyVendors
            let combined = included.flatMap { vendor in
                enrichedSlots(for: vendor, visibility: visibility, context: ctx)
                    .filter { $0.slot.kind != .hiddenFallback }
            }
            return combined.isEmpty ? [fallbackEnrichedSlot(vendor: nil)] : combined
        }
    }

    public static func severity(
        usedPercent: Double?,
        isExhaustedCountdown: Bool = false
    ) -> MenuBarSlotSeverity {
        if isExhaustedCountdown || QuotaDepletion.isExhausted(usedPercent: usedPercent) {
            return .exhausted
        }
        guard let usedPercent, usedPercent.isFinite else { return .normal }
        if usedPercent >= 95 { return .critical }
        if usedPercent >= 80 { return .warning }
        return .normal
    }

    /// 为右键菜单等紧凑入口生成单个厂商的一行摘要（如 `CM 14.0% · OM 42.1%`）；未就绪时返回 nil。
    public static func vendorSummary(
        vendor: VendorID,
        cursor: UsageDisplay,
        antigravity: AntigravityDisplay,
        gpt: GPTDisplay,
        mode: PercentDisplayMode = .used,
        now: Date = Date()
    ) -> String? {
        let ctx = SnapshotContext(cursor: cursor, antigravity: antigravity, gpt: gpt, mode: mode, now: now)
        guard isReady(vendor: vendor, context: ctx) else { return nil }
        let rawSlots = MenuBarSlotBuilder.slots(
            vendor: vendor,
            cursor: cursor,
            antigravity: antigravity,
            gpt: gpt,
            visibility: MenuBarVisibility(),
            mode: mode,
            now: now
        )
        let parts = rawSlots.compactMap { slot -> String? in
            if vendor == .cursor,
               slot.kind == .meter(.grokBot),
               case .ready(let snapshot) = cursor,
               snapshot.grokBot.allowance == .notIncluded {
                return nil
            }
            let text = slot.label.percentText
            guard !text.isEmpty, text != "—" else { return nil }
            return "\(slot.label.abbreviation) \(text)"
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static func isReady(vendor: VendorID, context ctx: SnapshotContext) -> Bool {
        switch vendor {
        case .cursor:
            if case .ready = ctx.cursor { return true }
            return false
        case .antigravity:
            if case .ready = ctx.antigravity { return true }
            return false
        case .gpt:
            if case .ready(let snapshot) = ctx.gpt, snapshot.notice == nil, !snapshot.windows.isEmpty { return true }
            return false
        }
    }

    private static func enrichedSlots(
        for vendor: VendorID,
        visibility: MenuBarVisibility,
        context ctx: SnapshotContext
    ) -> [EnrichedMenuBarSlot] {
        let baseSlots = MenuBarSlotBuilder.slots(
            vendor: vendor, cursor: ctx.cursor, antigravity: ctx.antigravity, gpt: ctx.gpt,
            visibility: visibility, mode: ctx.mode, now: ctx.now
        )
        return baseSlots.map { slot in
            let meta = slotMetadata(for: slot.kind, vendor: vendor, context: ctx)
            return EnrichedMenuBarSlot(
                slot: slot,
                vendor: vendor,
                usedPercent: meta.usedPercent,
                fillFraction: QuotaPercent.fraction(usedPercent: meta.usedPercent, mode: ctx.mode),
                severity: severity(usedPercent: meta.usedPercent, isExhaustedCountdown: meta.isExhaustedCountdown),
                isStale: meta.isStale,
                isExhaustedCountdown: meta.isExhaustedCountdown
            )
        }
    }

    private static func slotMetadata(
        for kind: MenuBarSlotKind,
        vendor: VendorID,
        context ctx: SnapshotContext
    ) -> (usedPercent: Double?, isStale: Bool, isExhaustedCountdown: Bool) {
        switch (vendor, kind) {
        case (.cursor, .meter(.cursorModels)):
            guard case .ready(let s) = ctx.cursor else { return (nil, false, false) }
            let reset = QuotaDepletion.cursorResetAt(pool: s.cursorModels, periodEnd: s.periodEnd)
            return (s.cursorModels.percent, s.cursorStale, CompactCountdown.text(now: ctx.now, resetAt: reset) != nil)
        case (.cursor, .meter(.otherModels)):
            guard case .ready(let s) = ctx.cursor else { return (nil, false, false) }
            let reset = QuotaDepletion.cursorResetAt(pool: s.otherModels, periodEnd: s.periodEnd)
            return (s.otherModels.percent, s.cursorStale, CompactCountdown.text(now: ctx.now, resetAt: reset) != nil)
        case (.cursor, .meter(.grokBot)):
            guard case .ready(let s) = ctx.cursor else { return (nil, false, false) }
            let pct = s.grokBot.allowance == .notIncluded ? nil : s.grokBot.percent
            let reset = QuotaDepletion.grokResetAt(usage: s.grokBot)
            return (pct, s.grokStale, CompactCountdown.text(now: ctx.now, resetAt: reset) != nil)
        case (.antigravity, .meter(.geminiModels)):
            guard case .ready(let s) = ctx.antigravity else { return (nil, false, false) }
            let reset = QuotaDepletion.antigravityResetAt(pool: s.boards.gemini, now: ctx.now)
            return (s.boards.gemini.usedPercent, s.stale, CompactCountdown.text(now: ctx.now, resetAt: reset) != nil)
        case (.antigravity, .meter(.claudeGPTModels)):
            guard case .ready(let s) = ctx.antigravity else { return (nil, false, false) }
            let reset = QuotaDepletion.antigravityResetAt(pool: s.boards.other, now: ctx.now)
            return (s.boards.other.usedPercent, s.stale, CompactCountdown.text(now: ctx.now, resetAt: reset) != nil)
        case (.gpt, .gptWindow(_, let index)):
            guard case .ready(let s) = ctx.gpt, s.notice == nil, s.windows.indices.contains(index) else {
                return (nil, false, false)
            }
            let reset = QuotaDepletion.gptResetAt(windowAt: index, in: s.windows, now: ctx.now)
            return (s.windows[index].usedPercent, s.stale, CompactCountdown.text(now: ctx.now, resetAt: reset) != nil)
        default:
            return (nil, false, false)
        }
    }

    private static func fallbackEnrichedSlot(vendor: VendorID?) -> EnrichedMenuBarSlot {
        let label = StatusItemLabel(abbreviation: "QB", percentText: "", accessibilityText: L10n.text(.openConsole))
        return EnrichedMenuBarSlot(
            slot: MenuBarSlot(kind: .hiddenFallback, label: label, width: 28),
            vendor: vendor,
            usedPercent: nil,
            fillFraction: nil,
            severity: .normal,
            isStale: false,
            isExhaustedCountdown: false
        )
    }
}
