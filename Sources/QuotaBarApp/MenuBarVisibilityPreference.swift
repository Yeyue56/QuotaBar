import Observation
import QuotaBarCore

/**
 * 模块：菜单栏卡片显示偏好
 * 职责：维护并持久化各厂商卡片在菜单栏上的显示开关状态，切换后通知菜单栏与控制台即时更新。
 * 边界：不绘制开关，不计算具体菜单栏槽位。
 */
@MainActor
@Observable
final class MenuBarVisibilityPreference {
    private(set) var current: MenuBarVisibility
    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private let store: MenuBarVisibilityStore

    init(store: MenuBarVisibilityStore = MenuBarVisibilityStore()) {
        self.store = store
        current = store.load()
    }

    func isVisible(_ id: String) -> Bool {
        current.isVisible(id)
    }

    func isVisible(_ meter: Meter) -> Bool {
        current.isVisible(meter)
    }

    func setVisible(_ visible: Bool, for id: String) {
        var next = current
        next.setVisible(visible, for: id)
        guard next != current else { return }
        store.save(next)
        current = next
        onChange()
    }

    func setVisible(_ visible: Bool, for meter: Meter) {
        setVisible(visible, for: meter.rawValue)
    }
}
