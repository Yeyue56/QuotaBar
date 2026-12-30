import QuotaBarCore
import SwiftUI

/**
 * 模块：控制台偏好设置浮层
 * 职责：集中提供菜单栏范围、跟随应用、状态栏样式、刷新频率、配额提醒、脱敏导出、诊断复制及登录启动/退出入口。
 * 边界：仅将用户操作委托给偏好对象与回调，不直接访问 UserDefaults、剪贴板、通知中心或系统启动项接口。
 */
struct ConsoleSettingsPopover: View {
    var workflow: WorkflowPreference
    var alerts: AlertPreference
    var launchAtLogin: Bool
    var language: AppLanguage
    var onToggleLaunchAtLogin: () -> Void
    var onCopyDiagnostics: () -> Void
    var onQuit: () -> Void
    @State private var copiedFeedback = false

    var body: some View {
        let _ = language
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.text(.settingsTitle)).font(.headline)
            menuBarSection
            Divider()
            alertsSection
            Divider()
            diagnosticsSection
            Divider()
            footerRow
        }
        .padding(14)
        .frame(width: 316, alignment: .leading)
    }

    private var menuBarSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            labeledBlock(L10n.text(.menuBarScopeLabel)) {
                Picker("", selection: Binding(get: { workflow.current.scope }, set: { workflow.setScope($0) })) {
                    Text(L10n.text(.scopeSingleVendor)).tag(MenuBarScope.singleVendor)
                    Text(L10n.text(.scopeAllVendors)).tag(MenuBarScope.allVendors)
                }
                .pickerStyle(.segmented).controlSize(.small).labelsHidden().focusEffectDisabled()
            }

            toggleRow(
                L10n.text(.autoFollowIDE),
                isOn: Binding(get: { workflow.current.autoFollowIDE }, set: { workflow.setAutoFollowIDE($0) }),
                help: L10n.text(.autoFollowIDEHelp)
            )
            .disabled(workflow.current.scope == .allVendors)

            HStack(spacing: 8) {
                Text(L10n.text(.menuBarStyleLabel)).font(.callout)
                Spacer(minLength: 8)
                Picker("", selection: Binding(get: { workflow.current.visualStyle }, set: { workflow.setVisualStyle($0) })) {
                    Text(L10n.text(.styleMonochrome)).tag(MenuBarVisualStyle.monochrome)
                    Text(L10n.text(.styleTinted)).tag(MenuBarVisualStyle.tinted)
                    Text(L10n.text(.styleMicroBar)).tag(MenuBarVisualStyle.microBar)
                }
                .pickerStyle(.menu).controlSize(.small).labelsHidden().focusEffectDisabled().fixedSize()
            }

            labeledBlock(L10n.text(.refreshIntervalLabel)) {
                Picker("", selection: Binding(get: { workflow.current.refreshInterval }, set: { workflow.setRefreshInterval($0) })) {
                    Text(L10n.format(.intervalSeconds, 15)).tag(RefreshIntervalOption.s15)
                    Text(L10n.format(.intervalSeconds, 30)).tag(RefreshIntervalOption.s30)
                    Text(L10n.format(.intervalSeconds, 60)).tag(RefreshIntervalOption.s60)
                    Text(L10n.format(.intervalMinutes, 5)).tag(RefreshIntervalOption.s300)
                }
                .pickerStyle(.segmented).controlSize(.small).labelsHidden().focusEffectDisabled()
                Text(L10n.text(.powerSavingHint))
                    .font(.caption2).foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var alertsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.text(.alertsSection))
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Text(L10n.text(.thresholdAlertLabel)).font(.callout)
                Spacer(minLength: 6)
                Picker("", selection: Binding(get: { alerts.settings.threshold }, set: { alerts.setThreshold($0) })) {
                    Text(L10n.text(.thresholdOff)).tag(QuotaThresholdOption.off)
                    Text("80%").tag(QuotaThresholdOption.p80)
                    Text("90%").tag(QuotaThresholdOption.p90)
                    Text("95%").tag(QuotaThresholdOption.p95)
                }
                .pickerStyle(.segmented).controlSize(.small).labelsHidden().focusEffectDisabled().fixedSize()
            }
            toggleRow(
                L10n.text(.autoRecoveryAlert),
                isOn: Binding(get: { alerts.settings.autoNotifyOnRecovery }, set: { alerts.setAutoNotifyOnRecovery($0) })
            )
        }
    }

    private var diagnosticsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            toggleRow(
                L10n.text(.statusExportLabel),
                isOn: Binding(get: { workflow.current.statusExportEnabled }, set: { workflow.setStatusExportEnabled($0) }),
                help: L10n.text(.statusExportHelp)
            )
            Button(action: triggerCopyDiagnostics) {
                HStack(spacing: 5) {
                    Image(systemName: copiedFeedback ? "checkmark" : "doc.on.doc")
                        .foregroundStyle(copiedFeedback ? QuotaPalette.remainingGreen : .secondary)
                    Text(copiedFeedback ? L10n.text(.diagnosticsCopied) : L10n.text(.copyDiagnostics))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered).controlSize(.small).focusEffectDisabled()
        }
    }

    private var footerRow: some View {
        HStack(spacing: 8) {
            Toggle(L10n.text(.launchAtLogin), isOn: Binding(
                get: { launchAtLogin },
                set: { if $0 != launchAtLogin { onToggleLaunchAtLogin() } }
            ))
            .toggleStyle(.checkbox).controlSize(.small).focusEffectDisabled()
            Spacer(minLength: 8)
            Button(action: onQuit) {
                Text(L10n.text(.quitApp)).foregroundStyle(QuotaPalette.criticalRed)
            }
            .buttonStyle(.bordered).controlSize(.small).tint(QuotaPalette.criticalRed).focusEffectDisabled()
        }
    }

    private func labeledBlock<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            content()
        }
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>, help: String = "") -> some View {
        HStack(spacing: 8) {
            Text(title).font(.callout).lineLimit(1)
            Spacer(minLength: 8)
            Toggle("", isOn: isOn).toggleStyle(.switch).controlSize(.mini).labelsHidden().focusEffectDisabled()
        }
        .help(help)
    }

    private func triggerCopyDiagnostics() {
        onCopyDiagnostics()
        copiedFeedback = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1800))
            copiedFeedback = false
        }
    }
}
