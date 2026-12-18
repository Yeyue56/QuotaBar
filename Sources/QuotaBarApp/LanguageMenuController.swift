import AppKit

/**
 * 模块：语言列表定位
 * 职责：把已经做好的列表放在按钮下方，右缘对齐，并在点击外部或按下 Esc 时关闭。
 * 边界：不创建语言选项，不写入语言偏好。
 */
@MainActor
final class LanguageMenuController {
    private let lifetime = MenuLifetime()
    private weak var anchorView: NSView?

    func attachAnchor(_ view: NSView) {
        anchorView = view
    }

    func toggle(host: NSView) {
        if lifetime.isVisible {
            close()
            return
        }
        guard let anchorView, let window = anchorView.window else { return }
        let size = Self.measuredSize(of: host)
        host.frame.size = size
        let button = window.convertToScreen(anchorView.convert(anchorView.bounds, to: nil))
        lifetime.open(
            host: host,
            size: size,
            origin: Self.origin(button: button, size: size, visible: window.screen?.visibleFrame),
            parent: window,
            anchor: anchorView
        )
    }

    func close() {
        lifetime.close()
    }

    private static func measuredSize(of host: NSView) -> NSSize {
        host.layoutSubtreeIfNeeded()
        let fit = host.fittingSize
        let width = fit.width.isFinite && (80...360).contains(fit.width) ? fit.width : 200
        let height = fit.height.isFinite && (80...360).contains(fit.height) ? fit.height : 184
        return NSSize(width: width, height: height)
    }

    /// 卡片顶边在按钮底边之下 6pt。四周 18pt 是阴影留白，不盖住按钮。
    private static func origin(button: NSRect, size: NSSize, visible: NSRect?) -> NSPoint {
        let shadowPad: CGFloat = 18
        let gap: CGFloat = 6
        var origin = NSPoint(
            x: button.maxX + shadowPad - size.width,
            y: button.minY - gap - size.height + shadowPad
        )
        guard let visible else { return origin }
        if origin.x < visible.minX + 8 { origin.x = visible.minX + 8 }
        if origin.x + size.width > visible.maxX - 8 { origin.x = visible.maxX - 8 - size.width }
        if origin.y < visible.minY + 8 { origin.y = button.maxY + gap - shadowPad }
        return origin
    }
}

@MainActor
private final class MenuLifetime {
    private var panel: NSPanel?
    private var monitor: Any?
    private weak var anchor: NSView?

    var isVisible: Bool { panel?.isVisible == true }

    func open(host: NSView, size: NSSize, origin: NSPoint, parent: NSWindow, anchor: NSView) {
        close()
        let panel = makePanel(host: host, size: size, origin: origin)
        parent.addChildWindow(panel, ordered: .above)
        panel.orderFront(nil)
        self.panel = panel
        self.anchor = anchor
        monitor = makeMonitor()
    }

    func close() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        guard let panel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        self.panel = nil
    }

    private func makePanel(host: NSView, size: NSSize, origin: NSPoint) -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = true
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.contentView = host
        return panel
    }

    private func makeMonitor() -> Any {
        NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            let box = EventBox(event)
            let swallow = MainActor.assumeIsolated { self?.shouldSwallow(box) ?? false }
            return swallow ? nil : event
        } as Any
    }

    private func shouldSwallow(_ box: EventBox) -> Bool {
        guard panel != nil else { return false }
        if box.event.type == .keyDown { return swallowEscape(box.event) }
        if isInsideOpenControls(box.event) { return false }
        close()
        return true
    }

    private func swallowEscape(_ event: NSEvent) -> Bool {
        guard event.keyCode == 53 else { return false }
        close()
        return true
    }

    private func isInsideOpenControls(_ event: NSEvent) -> Bool {
        if event.window === panel { return true }
        guard let anchor, event.window === anchor.window else { return false }
        let button = anchor.convert(anchor.bounds, to: nil)
        return button.contains(event.locationInWindow)
    }
}

/// 本地事件监视器的回调要求可跨隔离传递，NSEvent 本身不能。
private final class EventBox: @unchecked Sendable {
    let event: NSEvent
    init(_ event: NSEvent) { self.event = event }
}
