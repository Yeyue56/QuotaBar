import Observation
import QuotaBarCore

/**
 * 模块：百分比展示偏好
 * 职责：记住当前主额度百分比展示模式，并在切换后立即通知菜单栏、悬浮窗与控制台刷新。
 * 边界：不绘制控件，不直接换算百分比。
 */
@MainActor
@Observable
final class PercentModePreference {
    private(set) var current: PercentDisplayMode
    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private let store: PercentDisplayStore

    init(store: PercentDisplayStore = PercentDisplayStore()) {
        self.store = store
        current = store.load()
    }

    func select(_ next: PercentDisplayMode) {
        guard next != current else { return }
        store.save(next)
        current = next
        onChange()
    }
}
