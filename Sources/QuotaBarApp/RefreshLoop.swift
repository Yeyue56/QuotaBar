import AppKit
import Foundation
import QuotaBarCore

/**
 * 模块：定时刷新调度循环
 * 职责：结合用户刷新间隔、电源与锁屏状态以及系统唤醒事件驱动用量更新，并同步菜单栏倒计时与活跃应用跟随。
 * 边界：不直接访问凭据或网络，实际刷新策略由 AppModel 与 PowerRefreshPolicy 决定。
 */
@MainActor
final class RefreshLoop {
    private let model: AppModel
    private let monitor = SystemLifecycleMonitor()
    private var loop: Task<Void, Never>?

    init(model: AppModel) {
        self.model = model
    }

    func start() {
        monitor.onPowerChanged = { [weak self] state in
            self?.model.updatePowerState(state)
        }
        monitor.onWake = { [weak self] in
            Task { @MainActor in
                await self?.model.refresh(reason: .wake)
            }
        }
        monitor.onActiveAppChanged = { [weak self] bundleID in
            self?.model.handleActiveApp(bundleIdentifier: bundleID)
        }
        monitor.start()

        loop = Task { [weak self] in
            guard let self else { return }
            await self.model.refresh(reason: .launch)
            while !Task.isCancelled {
                let wait = self.model.effectiveTimerInterval()
                try? await Task.sleep(for: .seconds(wait))
                await self.model.refresh(reason: .timer)
                self.model.tickMenuBar()
            }
        }
    }
}
