import AppKit
import QuotaBarCore
import SwiftUI

@MainActor
final class MenuBarController: NSObject {
    private let model: AppModel
    private var entries: [MenuBarSlotKind: StatusEntry] = [:]
    private let panel = NSPanel(
        contentRect: NSRect(x: 0, y: 0, width: 320, height: 180),
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: false
    )
    private let clock = HoverClock()
    private let hosting: NSHostingView<MeterHoverRoot>
    private let console = ConsoleController()
    private let contextMenu = StatusContextMenuController()
    private var shownLayout: [SlotLayoutKey] = []
    private var outsideMonitor: Any?
    private var tickWork: DispatchWorkItem?
    private var visibleSlot: MenuBarSlotKind?

    init(model: AppModel) {
        self.model = model
        self.hosting = NSHostingView(rootView: MeterHoverRoot(
            slot: .meter(.cursorModels),
            cursor: .signedOut,
            antigravity: .signedOut,
            gpt: .signedOut,
            clock: clock,
            mode: model.percentMode.current
        ))
        super.init()
        configurePanel()
        model.onChange = { [weak self] in self?.sync() }
        sync()
    }

    /// 切换厂商或可见项变化时按槽位整组重建。后创建的状态项靠左，阅读顺序保持从左到右。
    private func rebuild(slots: [MenuBarSlot]) {
        for entry in entries.values {
            NSStatusBar.system.removeStatusItem(entry.item)
        }
        entries.removeAll()
        for slot in slots.reversed() {
            entries[slot.kind] = makeEntry(slot)
        }
        shownLayout = slots.map { SlotLayoutKey(kind: $0.kind, width: $0.width) }
    }

    @objc private func openConsole() {
        if let visibleSlot {
            model.send(visibleSlot, .clickOutside)
        }
        console.show(model: model)
    }

    private func configurePanel() {
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.becomesKeyOnlyIfNeeded = true
        let effect = NSVisualEffectView()
        effect.material = .popover
        effect.state = .active
        effect.blendingMode = .behindWindow
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 14
        effect.layer?.masksToBounds = true
        effect.layer?.borderWidth = 0.5
        effect.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor
        hosting.translatesAutoresizingMaskIntoConstraints = false
        effect.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: effect.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: effect.bottomAnchor),
        ])
        effect.addTrackingArea(NSTrackingArea(
            rect: effect.bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
        panel.contentView = effect
    }

    private func makeEntry(_ slot: MenuBarSlot) -> StatusEntry {
        let width = CGFloat(slot.width)
        let item = NSStatusBar.system.statusItem(withLength: width)
        let button = item.button
        button?.title = ""
        let frame = button?.bounds ?? NSRect(x: 0, y: 0, width: width, height: 22)
        let tracking: StatusButtonTrackingView
        let twoLine: TwoLineStatusView?
        if slot.kind == .hiddenFallback {
            button?.image = MenuBarStatusIcon.fallbackImage()
            button?.imagePosition = .imageOnly
            tracking = StatusButtonTrackingView(frame: frame)
            twoLine = nil
        } else {
            button?.image = nil
            let view = TwoLineStatusView(frame: frame)
            tracking = view
            twoLine = view
        }
        tracking.autoresizingMask = [.width, .height]
        tracking.onEntered = { [weak self] in self?.model.send(slot.kind, .pointerEnteredItem(Date())) }
        tracking.onExited = { [weak self] in self?.model.send(slot.kind, .pointerExitedItem(Date())) }
        tracking.onClick = { [weak self] in
            guard let self else { return }
            if slot.kind == .hiddenFallback {
                self.openConsole()
            } else {
                self.model.send(slot.kind, .clickItem)
            }
        }
        tracking.onRightClick = { [weak self, weak button] in
            guard let self, let button else { return }
            self.showContextMenu(from: button)
        }
        button?.addSubview(tracking)
        // 单击由按钮动作发出。子视图若参与命中测试，会挡住这个动作。
        button?.target = tracking
        button?.action = #selector(StatusButtonTrackingView.statusClicked(_:))
        button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        return StatusEntry(item: item, twoLine: twoLine)
    }

    private func showContextMenu(from button: NSStatusBarButton) {
        if let visibleSlot {
            model.send(visibleSlot, .clickOutside)
        }
        let actions = StatusContextMenuActions(
            activeVendor: model.vendor,
            vendorSummaries: model.vendorSummaries(),
            scope: model.workflow.current.scope,
            percentMode: model.percentMode.current,
            visualStyle: model.workflow.current.visualStyle,
            refreshInterval: model.workflow.current.refreshInterval,
            launchAtLogin: model.launchAtLogin,
            selectVendor: { [weak self] target in self?.model.select(target) },
            setScope: { [weak self] next in self?.model.workflow.setScope(next) },
            togglePercentMode: { [weak self] in
                guard let self else { return }
                self.model.percentMode.select(self.model.percentMode.current == .used ? .remaining : .used)
            },
            setVisualStyle: { [weak self] next in self?.model.workflow.setVisualStyle(next) },
            setRefreshInterval: { [weak self] next in self?.model.workflow.setRefreshInterval(next) },
            toggleLaunchAtLogin: { [weak self] in self?.model.toggleLaunchAtLogin() },
            refreshNow: { [weak self] in self?.model.manualRefresh() },
            openConsole: { [weak self] in self?.openConsole() },
            quitApp: { [weak self] in self?.model.quitApp() }
        )
        contextMenu.popUp(from: button, actions: actions)
    }

    private func sync() {
        let enriched = model.enrichedSlots()
        let slots = enriched.map(\.slot)
        let layout = slots.map { SlotLayoutKey(kind: $0.kind, width: $0.width) }
        if shownLayout != layout {
            rebuild(slots: slots)
            model.prunePhases(keeping: slots.map(\.kind))
        }
        let style = model.workflow.current.visualStyle
        let mode = model.percentMode.current
        for item in enriched {
            let slot = item.slot
            guard let entry = entries[slot.kind] else { continue }
            if let twoLine = entry.twoLine {
                twoLine.abbreviation = slot.label.abbreviation
                twoLine.percentText = slot.label.percentText
                twoLine.visualStyle = style
                twoLine.severity = item.severity
                twoLine.fillFraction = item.fillFraction
                twoLine.isStale = item.isStale
                twoLine.mode = mode
                twoLine.needsDisplay = true
            }
            entry.item.button?.setAccessibilityLabel(slot.label.accessibilityText)
        }
        let kinds = slots.map(\.kind)
        let shown = kinds.first { model.phases[$0]?.showsPanel == true }
        if let shown, let entry = entries[shown], let button = entry.item.button {
            hosting.rootView = MeterHoverRoot(
                slot: shown,
                cursor: model.display,
                antigravity: model.antigravity,
                gpt: model.gpt,
                clock: clock,
                mode: mode,
                burnHistory: model.burnHistory,
                recoveryWatches: model.alerts.recoveryWatches,
                onToggleRecoveryWatch: { [weak self] key in self?.model.toggleRecoveryWatch(key) },
                openConsole: { [weak self] in self?.openConsole() }
            )
            clock.start()
            position(panel, relativeTo: button)
            if !panel.isVisible {
                panel.orderFrontRegardless()
            }
            installOutsideMonitor()
            if visibleSlot != shown {
                visibleSlot = shown
                if shown != .hiddenFallback {
                    Task { await model.refresh(reason: .panelOpened) }
                }
            }
            scheduleTick(for: shown)
        } else if panel.isVisible {
            clock.stop()
            panel.orderOut(nil)
            NameTooltipController.shared.hide()
            removeOutsideMonitor()
            visibleSlot = nil
        }
        // pendingShow 还不显示面板，但仍要排 tick，否则 0.18 秒后不会进入 preview。
        if shown == nil {
            let waiting = kinds.first { kind in
                if case .pendingShow = model.phases[kind] { return true }
                return false
            }
            if let waiting {
                scheduleTick(for: waiting)
            }
        }
    }

    private func scheduleTick(for slot: MenuBarSlotKind) {
        tickWork?.cancel()
        let delay: TimeInterval?
        switch model.phases[slot] {
        case .pendingShow(let since):
            delay = HoverTiming.showDelay - Date().timeIntervalSince(since)
        case .pendingHide(let since):
            delay = HoverTiming.hideDelay - Date().timeIntervalSince(since)
        default:
            delay = nil
        }
        guard let delay else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.model.send(slot, .tick(Date()))
        }
        tickWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(delay, 0), execute: work)
    }

    private func position(_ panel: NSPanel, relativeTo button: NSStatusBarButton) {
        let fit = hosting.fittingSize
        let size = NSSize(width: max(fit.width, 220), height: max(fit.height, 80))
        guard let window = button.window else { return }
        let buttonRect = window.convertToScreen(button.convert(button.bounds, to: nil))
        var origin = NSPoint(
            x: buttonRect.midX - size.width / 2,
            y: buttonRect.minY - size.height + HoverTiming.panelOverlapPoints
        )
        let visible = window.screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        if origin.x < visible.minX { origin.x = visible.minX }
        if origin.x + size.width > visible.maxX { origin.x = visible.maxX - size.width }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }

    private func installOutsideMonitor() {
        guard outsideMonitor == nil else { return }
        outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                self?.handleGlobalClick()
            }
        }
    }

    private func removeOutsideMonitor() {
        if let outsideMonitor {
            NSEvent.removeMonitor(outsideMonitor)
            self.outsideMonitor = nil
        }
    }

    private func handleGlobalClick() {
        let mouse = NSEvent.mouseLocation
        for entry in entries.values {
            if let button = entry.item.button, let window = button.window {
                let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
                if rect.contains(mouse) { return }
            }
        }
        if panel.isVisible, panel.frame.contains(mouse) { return }
        if let visibleSlot {
            model.send(visibleSlot, .clickOutside)
        }
    }

    /// NSTrackingArea 按选择子回调 owner。此类不是 NSResponder，不能使用 override。
    /// 选择子必须是 mouseEntered: / mouseExited:，否则进入和离开面板的事件不会进入 SlotFocus。
    @objc(mouseEntered:)
    func mouseEntered(with event: NSEvent) {
        guard let visibleSlot else { return }
        model.send(visibleSlot, .pointerEnteredPanel(Date()))
    }

    @objc(mouseExited:)
    func mouseExited(with event: NSEvent) {
        NameTooltipController.shared.hide()
        guard let visibleSlot else { return }
        model.send(visibleSlot, .pointerExitedPanel(Date()))
    }
}

private struct SlotLayoutKey: Equatable {
    var kind: MenuBarSlotKind
    var width: Double
}

private struct StatusEntry {
    var item: NSStatusItem
    var twoLine: TwoLineStatusView?
}
