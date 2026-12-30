import Observation
import QuotaBarCore
import ServiceManagement

/**
 * 模块：工作流、提醒偏好与开机自启服务
 * 职责：管理菜单栏范围/样式/刷新频率/跟随 IDE/状态导出的界面状态，维护配额提醒偏好与单次回血关注项，并封装 SMAppService 开机自启开关。
 * 边界：只读写本地展示与提醒偏好，不保存凭据或令牌，不直接触发网络请求或系统通知。
 */
@MainActor
@Observable
final class WorkflowPreference {
    private(set) var current: WorkflowSettings
    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private let store: WorkflowSettingsStore

    init(store: WorkflowSettingsStore = WorkflowSettingsStore()) {
        self.store = store
        current = store.load()
    }

    func setScope(_ scope: MenuBarScope) {
        update { $0.scope = scope }
    }

    func setVisualStyle(_ style: MenuBarVisualStyle) {
        update { $0.visualStyle = style }
    }

    func setRefreshInterval(_ interval: RefreshIntervalOption) {
        update { $0.refreshInterval = interval }
    }

    func setAutoFollowIDE(_ enabled: Bool) {
        update { $0.autoFollowIDE = enabled }
    }

    func setStatusExportEnabled(_ enabled: Bool) {
        update { $0.statusExportEnabled = enabled }
    }

    private func update(_ mutate: (inout WorkflowSettings) -> Void) {
        var next = current
        mutate(&next)
        guard next != current else { return }
        store.save(next)
        current = next
        onChange()
    }
}

@MainActor
@Observable
final class AlertPreference {
    private(set) var settings: QuotaAlertSettings
    private(set) var recoveryWatches: Set<String>
    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private let store: QuotaAlertSettingsStore

    init(store: QuotaAlertSettingsStore = QuotaAlertSettingsStore()) {
        self.store = store
        settings = store.loadSettings()
        recoveryWatches = store.loadWatches()
    }

    func setThreshold(_ threshold: QuotaThresholdOption) {
        updateSettings { $0.threshold = threshold }
    }

    func setAutoNotifyOnRecovery(_ enabled: Bool) {
        updateSettings { $0.autoNotifyOnRecovery = enabled }
    }

    func setNotifyOnLoginExpired(_ enabled: Bool) {
        updateSettings { $0.notifyOnLoginExpired = enabled }
    }

    func isWatchingRecovery(_ poolKey: String) -> Bool {
        recoveryWatches.contains(poolKey)
    }

    func toggleRecoveryWatch(_ poolKey: String) {
        var next = recoveryWatches
        if next.contains(poolKey) {
            next.remove(poolKey)
        } else {
            next.insert(poolKey)
        }
        store.saveWatches(next)
        recoveryWatches = next
        onChange()
    }

    func syncWatches(_ watches: Set<String>) {
        guard watches != recoveryWatches else { return }
        store.saveWatches(watches)
        recoveryWatches = watches
    }

    private func updateSettings(_ mutate: (inout QuotaAlertSettings) -> Void) {
        var next = settings
        mutate(&next)
        guard next != settings else { return }
        store.saveSettings(next)
        settings = next
        onChange()
    }
}

enum LaunchAtLoginService {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    static func setEnabled(_ enabled: Bool) -> Bool {
        let service = SMAppService.mainApp
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            // 未签名或开发环境可能拒绝注册登录项，静默回落到系统真实状态。
        }
        return isEnabled
    }
}
