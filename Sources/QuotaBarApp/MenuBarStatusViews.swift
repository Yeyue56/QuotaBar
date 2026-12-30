import AppKit
import QuotaBarCore

/**
 * 模块：菜单栏状态项内容视图
 * 职责：绘制两行用量项（上行简拼、下行百分比/倒计时、可选警戒着彩、过期圆点与微进度条），并提供全隐藏时的原生模板图标与左右键点击/悬停跟踪层。
 * 边界：不持有业务快照，不决定展示哪些槽位。
 */
enum MenuBarStatusIcon {
    /// 全隐藏兜底图标使用模板图像，由系统按钮自动适配浅色、深色与壁纸菜单栏色彩。
    static func fallbackImage() -> NSImage? {
        let symbol = NSImage(systemSymbolName: "gauge.with.dots.needle.33percent", accessibilityDescription: nil)
        let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
        let image = symbol?.withSymbolConfiguration(config)
        image?.isTemplate = true
        return image
    }
}

class StatusButtonTrackingView: NSView {
    var onEntered: () -> Void = {}
    var onExited: () -> Void = {}
    var onClick: () -> Void = {}
    var onRightClick: () -> Void = {}

    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// 绘制层不接收点击，让 NSStatusBarButton 自己成为命中目标。
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let button = superview as? NSStatusBarButton else { return }
        let alreadyInstalled = button.trackingAreas.contains { $0.owner as AnyObject === self }
        guard !alreadyInstalled else { return }
        // 跟踪区必须挂在状态项按钮上。挂在子视图上时，菜单栏窗口不会送来进入和离开事件。
        button.addTrackingArea(NSTrackingArea(
            rect: button.bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseEntered(with event: NSEvent) { onEntered() }
    override func mouseExited(with event: NSEvent) { onExited() }

    @objc func statusClicked(_ sender: Any?) {
        let eventType = NSApplication.shared.currentEvent?.type
        if eventType == .rightMouseUp || eventType == .rightMouseDown {
            onRightClick()
        } else {
            onClick()
        }
    }
}

/// 上行简拼，下行百分比。按钮 title 保持空白，避免和自定义视图并排。
final class TwoLineStatusView: StatusButtonTrackingView {
    var abbreviation = "CM"
    var percentText = "—"
    var visualStyle: MenuBarVisualStyle = .monochrome
    var severity: MenuBarSlotSeverity = .normal
    var fillFraction: Double? = nil
    var isStale: Bool = false
    var mode: PercentDisplayMode = .used

    override func draw(_ dirtyRect: NSRect) {
        let abbreviationFont = NSFont.systemFont(ofSize: 9, weight: .medium)
        let percentFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        let abbreviationAttributes: [NSAttributedString.Key: Any] = [
            .font: abbreviationFont,
            .foregroundColor: NSColor.labelColor,
        ]
        let percentAttributes: [NSAttributedString.Key: Any] = [
            .font: percentFont,
            .foregroundColor: percentColor(),
        ]
        let abbreviationSize = (abbreviation as NSString).size(withAttributes: abbreviationAttributes)
        let percentSize = (percentText as NSString).size(withAttributes: percentAttributes)
        let total = abbreviationSize.height + percentSize.height
        let microBarOffset: CGFloat = visualStyle == .microBar ? 1.5 : 0
        var y = (bounds.height - total) / 2 + microBarOffset

        let percentRect = NSRect(
            x: (bounds.width - percentSize.width) / 2,
            y: y,
            width: percentSize.width,
            height: percentSize.height
        )
        (percentText as NSString).draw(in: percentRect, withAttributes: percentAttributes)
        y += percentSize.height

        let abbreviationRect = NSRect(
            x: (bounds.width - abbreviationSize.width) / 2,
            y: y,
            width: abbreviationSize.width,
            height: abbreviationSize.height
        )
        (abbreviation as NSString).draw(in: abbreviationRect, withAttributes: abbreviationAttributes)

        if visualStyle != .monochrome, isStale {
            drawStaleDot()
        }
        if visualStyle == .microBar {
            drawMicroBar()
        }
    }

    private func percentColor() -> NSColor {
        guard visualStyle != .monochrome else { return .labelColor }
        switch severity {
        case .normal:
            return .labelColor
        case .warning:
            return Self.warningAmber
        case .critical, .exhausted:
            return Self.criticalRed
        }
    }

    private func microBarFillColor() -> NSColor {
        switch severity {
        case .normal:
            return mode == .used ? Self.usedBlue : Self.remainingGreen
        case .warning:
            return Self.warningAmber
        case .critical, .exhausted:
            return Self.criticalRed
        }
    }

    private func drawStaleDot() {
        let dotRect = NSRect(x: bounds.width - 5.5, y: bounds.height - 5.5, width: 3.5, height: 3.5)
        Self.staleAmber.setFill()
        NSBezierPath(ovalIn: dotRect).fill()
    }

    private func drawMicroBar() {
        let trackWidth = max(0, bounds.width - 8)
        guard trackWidth > 0 else { return }
        let trackX = (bounds.width - trackWidth) / 2
        let trackRect = NSRect(x: trackX, y: 0.75, width: trackWidth, height: 1.5)
        NSColor.labelColor.withAlphaComponent(0.18).setFill()
        NSBezierPath(roundedRect: trackRect, xRadius: 0.75, yRadius: 0.75).fill()

        guard let fillFraction, fillFraction.isFinite else { return }
        let clamped = min(1, max(0, fillFraction))
        guard clamped > 0 else { return }
        let fillWidth = min(trackWidth, max(1.5, trackWidth * clamped))
        let fillRect = NSRect(x: trackX, y: 0.75, width: fillWidth, height: 1.5)
        microBarFillColor().setFill()
        NSBezierPath(roundedRect: fillRect, xRadius: 0.75, yRadius: 0.75).fill()
    }

    private static let usedBlue = adaptiveColor(light: (0.26, 0.56, 0.83), dark: (0.36, 0.65, 0.89))
    private static let remainingGreen = adaptiveColor(light: (0.20, 0.65, 0.50), dark: (0.30, 0.72, 0.58))
    private static let warningAmber = adaptiveColor(light: (0.72, 0.50, 0.22), dark: (0.81, 0.65, 0.39))
    private static let criticalRed = adaptiveColor(light: (0.82, 0.34, 0.35), dark: (0.91, 0.48, 0.48))
    private static let staleAmber = adaptiveColor(light: (0.76, 0.56, 0.29), dark: (0.80, 0.64, 0.38))

    nonisolated private static func adaptiveColor(
        light: (CGFloat, CGFloat, CGFloat),
        dark: (CGFloat, CGFloat, CGFloat)
    ) -> NSColor {
        NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.darkAqua, .vibrantDark, .aqua, .vibrantLight])
            let isDark = match == .darkAqua || match == .vibrantDark
            let rgb = isDark ? dark : light
            return NSColor(srgbRed: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1)
        }
    }
}
