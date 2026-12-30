import AppKit
import SwiftUI

/**
 * 模块：通用悬停提示修饰器
 * 职责：使用 activeAlways 跟踪区与 NameTooltipController 在控制台和未激活悬浮窗中即时显示悬停说明，解决 SwiftUI .help 在非激活面板和图形控件上不触发的问题。
 * 边界：仅负责悬停跟踪，不拦截点击或滚动事件（hitTest 返回 nil）。
 */
extension View {
    func hoverTooltip(_ text: String?, verticalExpansion: CGFloat = 0) -> some View {
        overlay {
            if let text, !text.isEmpty {
                HoverTooltipOverlay(text: text, verticalExpansion: verticalExpansion)
            }
        }
    }
}

private struct HoverTooltipOverlay: NSViewRepresentable {
    var text: String
    var verticalExpansion: CGFloat

    func makeNSView(context: Context) -> HoverTooltipTrackingView {
        HoverTooltipTrackingView()
    }

    func updateNSView(_ view: HoverTooltipTrackingView, context: Context) {
        view.tooltipText = text
        view.verticalExpansion = verticalExpansion
    }

    static func dismantleNSView(_ view: HoverTooltipTrackingView, coordinator: ()) {
        NameTooltipController.shared.hide(owner: view)
    }
}

private final class HoverTooltipTrackingView: NSView {
    var tooltipText: String = "" {
        didSet {
            if isHovered && tooltipText != oldValue {
                NameTooltipController.shared.show(tooltipText, from: self, owner: self)
            }
        }
    }

    var verticalExpansion: CGFloat = 0 {
        didSet {
            if verticalExpansion != oldValue {
                reinstallTracking()
            }
        }
    }

    private var isHovered = false
    private var tracking: NSTrackingArea?

    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            isHovered = false
            removeTracking()
            NameTooltipController.shared.hide(owner: self)
        } else {
            reinstallTracking()
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        reinstallTracking()
    }

    override func layout() {
        super.layout()
        reinstallTracking()
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        guard window?.isVisible == true, !tooltipText.isEmpty else { return }
        NameTooltipController.shared.show(tooltipText, from: self, owner: self)
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        NameTooltipController.shared.hide(owner: self)
    }

    private func removeTracking() {
        if let tracking {
            removeTrackingArea(tracking)
            self.tracking = nil
        }
    }

    private func reinstallTracking() {
        removeTracking()
        guard window != nil else { return }
        let rect = bounds.insetBy(dx: 0, dy: -verticalExpansion)
        let options: NSTrackingArea.Options = verticalExpansion > 0
            ? [.mouseEnteredAndExited, .activeAlways]
            : [.mouseEnteredAndExited, .activeAlways, .inVisibleRect]
        let area = NSTrackingArea(rect: rect, options: options, owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }
}
