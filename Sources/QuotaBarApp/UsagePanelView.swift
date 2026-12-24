import AppKit
import QuotaBarCore
import SwiftUI

struct UsagePanelView: View {
    let meter: Meter
    let display: UsageDisplay
    let now: Date
    var mode: PercentDisplayMode = .used

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let info = CursorPanelMessage.info(for: display) {
                HoverEmptyCard(
                    symbol: info.symbol,
                    title: info.title,
                    message: info.message,
                    tint: info.tint
                )
            } else if case .ready(let snapshot) = display {
                ready(snapshot)
            }
        }
        .padding(14)
        .frame(width: panelWidth, alignment: .leading)
    }

    private var panelWidth: CGFloat {
        if case .ready = display, meter == .grokBot {
            return 284
        }
        return 344
    }

    @ViewBuilder
    private func ready(_ snapshot: UsageSnapshot) -> some View {
        switch meter {
        case .cursorModels:
            let model = PoolPanelCopy.make(
                pool: snapshot.cursorModels,
                isStale: snapshot.cursorStale,
                now: now,
                periodEnd: snapshot.periodEnd,
                mode: mode
            )
            PoolHeaderBar(
                code: "CM",
                title: "Cursor Models",
                tint: QuotaPercentStyle.color(usedPercent: snapshot.cursorModels.percent, mode: mode),
                trailingText: model.expiryText
            )
            CursorPoolContentView(
                model: model,
                percent: snapshot.cursorModels.percent,
                mode: mode,
                showExpiry: false,
                showStale: false
            )
            PopoverFooter(fetchedAt: snapshot.fetchedAt, now: now, stale: snapshot.cursorStale)
        case .otherModels:
            let model = PoolPanelCopy.make(
                pool: snapshot.otherModels,
                isStale: snapshot.cursorStale,
                now: now,
                periodEnd: snapshot.periodEnd,
                mode: mode
            )
            PoolHeaderBar(
                code: "OM",
                title: "Other Models",
                tint: QuotaPercentStyle.color(usedPercent: snapshot.otherModels.percent, mode: mode),
                trailingText: model.expiryText
            )
            CursorPoolContentView(
                model: model,
                percent: snapshot.otherModels.percent,
                mode: mode,
                showExpiry: false,
                showStale: false
            )
            PopoverFooter(fetchedAt: snapshot.fetchedAt, now: now, stale: snapshot.cursorStale)
        case .grokBot:
            let model = GrokPanelCopy.make(usage: snapshot.grokBot, now: now, isStale: snapshot.grokStale, mode: mode)
            PoolHeaderBar(
                code: "GB",
                title: "Grok Bot",
                tint: QuotaPercentStyle.color(usedPercent: snapshot.grokBot.percent, mode: mode),
                trailingText: model.resetText
            )
            GrokBotContentView(
                model: model,
                percent: snapshot.grokBot.percent,
                mode: mode,
                showResetInline: false,
                showStale: false
            )
            PopoverFooter(fetchedAt: snapshot.fetchedAt, now: now, stale: snapshot.grokStale)
        case .geminiModels, .claudeGPTModels, .gpt:
            EmptyView()
        }
    }
}

struct PanelMessageInfo {
    var symbol: String
    var title: String
    var message: String
    var tint: Color
}

enum CursorPanelMessage {
    static func info(for display: UsageDisplay) -> PanelMessageInfo? {
        switch display {
        case .signedOut:
            return PanelMessageInfo(
                symbol: "person.crop.circle.badge.questionmark",
                title: L10n.text(.cursorSignedOutTitle),
                message: L10n.text(.cursorSignedOutMessage),
                tint: .secondary
            )
        case .loginExpired:
            return PanelMessageInfo(
                symbol: "key.slash",
                title: L10n.text(.cursorExpiredTitle),
                message: L10n.text(.cursorExpiredMessage),
                tint: QuotaPalette.offlineDot
            )
        case .encryptedLogin:
            return PanelMessageInfo(
                symbol: "lock.shield",
                title: L10n.text(.keychainTitle),
                message: L10n.text(.cursorKeychainMessage),
                tint: QuotaPalette.staleDot
            )
        case .unavailable:
            return PanelMessageInfo(
                symbol: "wifi.exclamationmark",
                title: L10n.text(.usageUnavailableTitle),
                message: L10n.text(.usageUnavailableMessage),
                tint: QuotaPalette.staleDot
            )
        case .ready:
            return nil
        }
    }
}

struct PopoverFooter: View {
    var fetchedAt: Date
    var now: Date
    var stale: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            ConnectionPill(
                tone: stale ? .stale : .online,
                text: stale ? L10n.format(.staleWithTime, QuotaTheme.syncTimeText(fetchedAt: fetchedAt, now: now)) : QuotaTheme.syncTimeText(fetchedAt: fetchedAt, now: now)
            )
            Spacer(minLength: 8)
            HoverConsoleButton()
        }
        .padding(.top, 2)
    }
}

struct CursorPoolContentView: View {
    var model: PoolPanelModel
    var percent: Double?
    var mode: PercentDisplayMode = .used
    var showExpiry: Bool = true
    var showStale: Bool = true

    /// “100.0%” 在当前正文字号下约 45pt。写死 44pt 时百分号会被挤到下一行。
    private var modelPercentWidth: CGFloat {
        let font = NSFont.preferredFont(forTextStyle: .callout)
        let digits = NSFont.monospacedDigitSystemFont(ofSize: font.pointSize, weight: .regular)
        let width = ("100.0%" as NSString).size(withAttributes: [.font: digits]).width
        return ceil(width) + 2
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.percentText)
                        .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(QuotaPercentStyle.color(usedPercent: percent, mode: mode))
                    Text(QuotaPercent.periodCaption(mode: mode))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(model.periodTokensText)
                        .font(.title3.weight(.semibold).monospacedDigit())
                    Text(L10n.text(.periodTokensShort))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if let fraction = QuotaPercent.fraction(usedPercent: percent, mode: mode) {
                QuotaMeterBar(
                    fraction: fraction,
                    gradient: QuotaPercentStyle.gradient(usedPercent: percent, mode: mode),
                    height: 7
                )
            }

            HStack {
                Text(model.todayShareText)
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                Text(L10n.format(.todayAmount, model.todayTokensText))
                    .font(.callout.weight(.medium).monospacedDigit())
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            )

            if !model.rows.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.text(.modelDistribution))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(L10n.format(.modelCount, model.rows.count))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    ForEach(Array(model.rows.enumerated()), id: \.offset) { index, row in
                        let barColor = QuotaTheme.modelColor(at: index)
                        HStack(spacing: 7) {
                            Circle()
                                .fill(barColor)
                                .frame(width: 6, height: 6)
                            ModelNameLabel(name: row.name)
                            QuotaMeterBar(
                                fraction: row.fraction,
                                gradient: LinearGradient(colors: [barColor.opacity(0.85), barColor], startPoint: .leading, endPoint: .trailing),
                                height: 6
                            )
                            Text(row.percentText)
                                .lineLimit(1)
                                .frame(width: modelPercentWidth, alignment: .trailing)
                                .foregroundStyle(.secondary)
                            Text(row.tokensText)
                                .lineLimit(1)
                                .frame(width: 54, alignment: .trailing)
                        }
                        .font(.callout.monospacedDigit())
                    }
                }
            } else {
                Text(L10n.text(.noModelUsage))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            if showExpiry, let expiry = model.expiryText {
                Text(expiry).font(.caption).foregroundStyle(.secondary)
            }
            if showStale, let stale = model.staleText {
                Text(stale).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct GrokBotContentView: View {
    var model: GrokPanelModel
    var percent: Double?
    var mode: PercentDisplayMode = .used
    var showResetInline: Bool = true
    var showStale: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.percentText)
                        .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(QuotaPercentStyle.color(usedPercent: percent, mode: mode))
                    Text(QuotaPercent.quotaCaption(mode: mode))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if showResetInline, let reset = model.resetText {
                    Text(reset)
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            if let fraction = QuotaPercent.fraction(usedPercent: percent, mode: mode) {
                QuotaMeterBar(
                    fraction: fraction,
                    gradient: QuotaPercentStyle.gradient(usedPercent: percent, mode: mode),
                    height: 7
                )
            }
            if let allowance = model.allowanceText {
                Text(allowance)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if showStale, let stale = model.staleText {
                Text(stale).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// 名称超出 110pt 时尾部省略。只有这时悬停才显示全文。
/// 用量面板不会激活应用，SwiftUI `.help` 依赖的系统 tooltip 不会出现，因此全文由单独的小面板显示。
struct ModelNameLabel: View {
    var name: String

    var body: some View {
        TruncatingNameLabel(name: name)
            .frame(maxWidth: TruncatingNameLabel.maxWidth, alignment: .leading)
    }
}

private struct TruncatingNameLabel: NSViewRepresentable {
    var name: String
    static let maxWidth: CGFloat = 110

    func makeNSView(context: Context) -> TruncatingNameField {
        TruncatingNameField(labelWithString: name)
    }

    func updateNSView(_ field: TruncatingNameField, context: Context) {
        field.stringValue = name
        field.font = Self.font
        field.textColor = .labelColor
        field.lineBreakMode = .byTruncatingTail
        field.maximumNumberOfLines = 1
        field.alignment = .left
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        field.refreshTooltip()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: TruncatingNameField, context: Context) -> CGSize? {
        nsView.font = Self.font
        let intrinsic = nsView.intrinsicContentSize
        let offered = proposal.width ?? Self.maxWidth
        let width = min(max(intrinsic.width, 0), min(offered, Self.maxWidth))
        return CGSize(width: width, height: max(intrinsic.height, 1))
    }

    static func dismantleNSView(_ nsView: TruncatingNameField, coordinator: ()) {
        NameTooltipController.shared.hide(owner: nsView)
    }

    private static var font: NSFont {
        let base = NSFont.preferredFont(forTextStyle: .callout)
        return NSFont.monospacedDigitSystemFont(ofSize: base.pointSize, weight: .regular)
    }
}

/// 按字段实际宽度判断是否省略。跟踪区使用 activeAlways：用量面板不是 key window，默认跟踪区收不到进入事件。
private final class TruncatingNameField: NSTextField {
    private var wantsTooltip = false
    private var tracking: NSTrackingArea?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            if let tracking {
                removeTrackingArea(tracking)
                self.tracking = nil
            }
            NameTooltipController.shared.hide(owner: self)
            return
        }
        installTracking()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        installTracking()
    }

    override func layout() {
        super.layout()
        applyTooltip()
    }

    override func mouseEntered(with event: NSEvent) {
        wantsTooltip = true
        applyTooltip()
    }

    override func mouseExited(with event: NSEvent) {
        wantsTooltip = false
        applyTooltip()
    }

    func refreshTooltip() {
        applyTooltip()
    }

    private func installTracking() {
        guard window != nil, tracking == nil else { return }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        tracking = area
    }

    private func applyTooltip() {
        if wantsTooltip, isNameTruncated {
            NameTooltipController.shared.show(stringValue, from: self, owner: self)
        } else {
            NameTooltipController.shared.hide(owner: self)
        }
    }

    private var isNameTruncated: Bool {
        guard bounds.width > 1, let font else { return false }
        let full = (stringValue as NSString).size(withAttributes: [.font: font]).width
        return full > bounds.width + 1
    }
}

/// 全文提示不走系统 tooltip。它不接收鼠标，避免挡住用量面板的悬停跟踪。
@MainActor
final class NameTooltipController {
    static let shared = NameTooltipController()

    private let panel: NSPanel
    private let label = NSTextField(wrappingLabelWithString: "")
    private weak var owner: AnyObject?

    private init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 40, height: 22),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        label.maximumNumberOfLines = 0
        label.lineBreakMode = .byCharWrapping
        label.alignment = .left
        let background = NSView()
        background.wantsLayer = true
        background.layer?.cornerRadius = 6
        background.layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
        background.layer?.borderWidth = 1
        background.layer?.borderColor = NSColor.separatorColor.cgColor
        background.addSubview(label)
        panel.contentView = background
    }

    func show(_ text: String, from anchor: NSView, owner: AnyObject) {
        guard !text.isEmpty, anchor.window != nil else { return }
        self.owner = owner
        let font = (anchor as? NSTextField)?.font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
        label.stringValue = text
        label.font = font
        label.textColor = .labelColor
        panel.contentView?.layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
        panel.contentView?.layer?.borderColor = NSColor.separatorColor.cgColor
        // 换行框若按字符串宽度排版，最后一枚字形会掉到下一行。放得下时改为单行，并留出余量。
        label.cell?.wraps = false
        label.lineBreakMode = .byClipping
        label.maximumNumberOfLines = 1
        label.preferredMaxLayoutWidth = 0
        let fitted = label.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: 10_000, height: 400))
            ?? (text as NSString).size(withAttributes: [.font: font])
        var textWidth = ceil(fitted.width)
        var textHeight = ceil(fitted.height)
        if textWidth > 360 {
            label.cell?.wraps = true
            label.lineBreakMode = .byCharWrapping
            label.maximumNumberOfLines = 0
            label.preferredMaxLayoutWidth = 360
            textWidth = 360
            textHeight = ceil(label.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: 360, height: 800)).height ?? textHeight)
        } else {
            textWidth += 1
        }
        let size = NSSize(width: textWidth + 16, height: textHeight + 8)
        label.frame = NSRect(x: 8, y: 4, width: textWidth, height: textHeight)
        panel.contentView?.frame = NSRect(origin: .zero, size: size)
        panel.setContentSize(size)
        guard let window = anchor.window else { return }
        let anchorRect = window.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        var origin = NSPoint(x: anchorRect.minX, y: anchorRect.maxY + 4)
        let visible = (window.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        if origin.y + size.height > visible.maxY {
            origin.y = anchorRect.minY - size.height - 4
        }
        if origin.x + size.width > visible.maxX {
            origin.x = visible.maxX - size.width
        }
        if origin.x < visible.minX { origin.x = visible.minX }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.orderFrontRegardless()
    }

    func hide(owner: AnyObject) {
        guard self.owner === owner else { return }
        hide()
    }

    func hide() {
        owner = nil
        panel.orderOut(nil)
    }
}
