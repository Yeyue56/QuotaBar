import Observation
import QuotaBarCore

/**
 * 模块：界面语言选择
 * 职责：记住当前语言，并在切换后通知菜单栏刷新。
 * 边界：不绘制按钮，不翻译句子。
 */
@MainActor
@Observable
final class LanguagePreference {
    private(set) var current: AppLanguage
    @ObservationIgnored var onChange: () -> Void = {}

    init() {
        current = AppLanguageContext.load()
        AppLanguageContext.current = current
    }

    func select(_ next: AppLanguage) {
        guard next != current else { return }
        AppLanguageContext.apply(next)
        current = next
        onChange()
    }
}
