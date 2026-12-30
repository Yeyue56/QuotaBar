import QuotaBarCore
import SwiftUI

/**
 * 模块：控制台偏好设置入口按钮
 * 职责：在控制台顶部栏提供与语言按钮尺寸一致的齿轮图标按钮，点击后弹出偏好设置浮层。
 * 边界：仅管理浮层显示状态，不直接读写偏好或执行诊断与退出操作。
 */
struct ConsoleSettingsButton: View {
    var workflow: WorkflowPreference
    var alerts: AlertPreference
    var launchAtLogin: Bool
    var language: AppLanguage
    var onToggleLaunchAtLogin: () -> Void
    var onCopyDiagnostics: () -> Void
    var onQuit: () -> Void
    @State private var isPresented = false

    var body: some View {
        let _ = language
        Button {
            isPresented.toggle()
        } label: {
            Image(systemName: "gearshape")
                .frame(width: 14, height: 14)
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
        .focusEffectDisabled()
        .fixedSize()
        .help(L10n.text(.settingsHelp))
        .accessibilityLabel(L10n.text(.settingsTitle))
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            ConsoleSettingsPopover(
                workflow: workflow,
                alerts: alerts,
                launchAtLogin: launchAtLogin,
                language: language,
                onToggleLaunchAtLogin: onToggleLaunchAtLogin,
                onCopyDiagnostics: onCopyDiagnostics,
                onQuit: onQuit
            )
        }
    }
}
