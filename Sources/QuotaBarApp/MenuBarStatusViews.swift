import AppKit

/**
 * 模块：菜单栏状态项内容视图
 * 职责：绘制两行用量项（上行简拼、下行百分比），并提供全隐藏时的原生模板图标与按钮悬停/点击跟踪层。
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

    @objc func statusClicked(_ sender: Any?) { onClick() }
}

/// 上行简拼，下行百分比。按钮 title 保持空白，避免和自定义视图并排。
final class TwoLineStatusView: StatusButtonTrackingView {
    var abbreviation = "CM"
    var percentText = "—"

    override func draw(_ dirtyRect: NSRect) {
        let abbreviationFont = NSFont.systemFont(ofSize: 9, weight: .medium)
        let percentFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        let color = NSColor.labelColor
        let abbreviationAttributes: [NSAttributedString.Key: Any] = [.font: abbreviationFont, .foregroundColor: color]
        let percentAttributes: [NSAttributedString.Key: Any] = [.font: percentFont, .foregroundColor: color]
        let abbreviationSize = (abbreviation as NSString).size(withAttributes: abbreviationAttributes)
        let percentSize = (percentText as NSString).size(withAttributes: percentAttributes)
        let total = abbreviationSize.height + percentSize.height
        var y = (bounds.height - total) / 2
        let percentRect = NSRect(x: (bounds.width - percentSize.width) / 2, y: y, width: percentSize.width, height: percentSize.height)
        (percentText as NSString).draw(in: percentRect, withAttributes: percentAttributes)
        y += percentSize.height
        let abbreviationRect = NSRect(x: (bounds.width - abbreviationSize.width) / 2, y: y, width: abbreviationSize.width, height: abbreviationSize.height)
        (abbreviation as NSString).draw(in: abbreviationRect, withAttributes: abbreviationAttributes)
    }
}
