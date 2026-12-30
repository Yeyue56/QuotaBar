import AppKit
import Foundation
import QuotaBarCore

/**
 * 模块：系统电源与前台应用监听
 * 职责：监听息屏、锁屏、唤醒、低电量模式与前台活跃应用切换，向刷新调度和自动跟随提供纯本地状态信号。
 * 边界：仅监听系统通知并读取前台应用 bundleIdentifier，不请求辅助功能权限，不发起网络请求。
 */
@MainActor
final class SystemLifecycleMonitor {
    private var workspaceObservers: [NSObjectProtocol] = []
    private var processObservers: [NSObjectProtocol] = []
    private var powerState: PowerState

    var onPowerChanged: (PowerState) -> Void = { _ in }
    var onWake: () -> Void = {}
    var onActiveAppChanged: (String?) -> Void = { _ in }

    init() {
        powerState = PowerState(
            isScreenAsleep: false,
            isSessionLocked: false,
            isLowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled
        )
    }

    func start() {
        let ws = NSWorkspace.shared.notificationCenter
        let nc = NotificationCenter.default

        workspaceObservers.append(ws.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.setPower { $0.isScreenAsleep = false; $0.isSessionLocked = false }
                self?.onWake()
            }
        })

        workspaceObservers.append(ws.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.setPower { $0.isScreenAsleep = true }
            }
        })

        workspaceObservers.append(ws.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.setPower { $0.isScreenAsleep = false }
                self?.onWake()
            }
        })

        workspaceObservers.append(ws.addObserver(
            forName: NSWorkspace.sessionDidResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.setPower { $0.isSessionLocked = true }
            }
        })

        workspaceObservers.append(ws.addObserver(
            forName: NSWorkspace.sessionDidBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.setPower { $0.isSessionLocked = false }
                self?.onWake()
            }
        })

        workspaceObservers.append(ws.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let bundleID = (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            Task { @MainActor in
                self?.onActiveAppChanged(bundleID)
            }
        })

        processObservers.append(nc.addObserver(
            forName: Notification.Name.NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            Task { @MainActor in
                self?.setPower { $0.isLowPowerMode = lowPower }
            }
        })

        onPowerChanged(powerState)
    }

    private func setPower(_ mutate: (inout PowerState) -> Void) {
        mutate(&powerState)
        onPowerChanged(powerState)
    }
}
