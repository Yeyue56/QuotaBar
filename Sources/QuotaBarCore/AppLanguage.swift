import Foundation

/**
 * 模块：界面语言
 * 职责：保存并提供简体中文、繁体中文、英文、日文中的当前选择。
 * 边界：不翻译文案，不刷新界面。文案表读取这里的当前值。
 */
public enum AppLanguage: String, CaseIterable, Codable, Sendable {
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"
    case english = "en"
    case japanese = "ja"

    /// 菜单里使用的语言本名，不随当前界面语言改变。
    public var nativeName: String {
        switch self {
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .english: return "English"
        case .japanese: return "日本語"
        }
    }

    public var locale: Locale {
        switch self {
        case .zhHans: return Locale(identifier: "zh_CN")
        case .zhHant: return Locale(identifier: "zh_TW")
        case .english: return Locale(identifier: "en_US")
        case .japanese: return Locale(identifier: "ja_JP")
        }
    }

    public static func matching(_ identifier: String) -> AppLanguage {
        let lowered = identifier.replacingOccurrences(of: "_", with: "-").lowercased()
        if lowered.hasPrefix("zh-hant") || lowered.hasPrefix("zh-tw") || lowered.hasPrefix("zh-hk") || lowered.hasPrefix("zh-mo") {
            return .zhHant
        }
        if lowered.hasPrefix("zh") { return .zhHans }
        if lowered.hasPrefix("ja") { return .japanese }
        if lowered.hasPrefix("en") { return .english }
        return .zhHans
    }
}

public enum AppLanguageContext {
    public static let defaultsKey = "quotabar.language"
    nonisolated(unsafe) public static var current: AppLanguage = .zhHans

    public static func load(defaults: UserDefaults = .standard, preferred: String? = Locale.preferredLanguages.first) -> AppLanguage {
        if let raw = defaults.string(forKey: defaultsKey), let saved = AppLanguage(rawValue: raw) {
            return saved
        }
        return AppLanguage.matching(preferred ?? "")
    }

    public static func save(_ language: AppLanguage, defaults: UserDefaults = .standard) {
        defaults.set(language.rawValue, forKey: defaultsKey)
    }

    public static func apply(_ language: AppLanguage, defaults: UserDefaults = .standard) {
        current = language
        save(language, defaults: defaults)
    }
}
