import XCTest
@testable import QuotaBarCore

final class AppLanguageTests: XCTestCase {
    func testSystemLanguageMapping() {
        XCTAssertEqual(AppLanguage.matching("zh-Hant-HK"), .zhHant)
        XCTAssertEqual(AppLanguage.matching("zh_TW"), .zhHant)
        XCTAssertEqual(AppLanguage.matching("zh-MO"), .zhHant)
        XCTAssertEqual(AppLanguage.matching("zh-Hans-CN"), .zhHans)
        XCTAssertEqual(AppLanguage.matching("ja-JP"), .japanese)
        XCTAssertEqual(AppLanguage.matching("en-US"), .english)
        XCTAssertEqual(AppLanguage.matching("fr-FR"), .zhHans)
        XCTAssertEqual(AppLanguage.zhHant.nativeName, "繁體中文")
        XCTAssertEqual(AppLanguage.english.nativeName, "English")
    }

    func testSavedChoiceOverridesTheSystemLanguage() {
        let suite = "dev.quotabar.language-tests"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        XCTAssertEqual(AppLanguageContext.load(defaults: defaults, preferred: "en-US"), .english)
        AppLanguageContext.save(.japanese, defaults: defaults)
        XCTAssertEqual(AppLanguageContext.load(defaults: defaults, preferred: "zh-Hans"), .japanese)
    }

    func testCountdownFollowsTheSelectedLanguage() {
        let previous = AppLanguageContext.current
        defer { AppLanguageContext.current = previous }
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let reset = now.addingTimeInterval(90 * 60)

        AppLanguageContext.current = .zhHans
        XCTAssertEqual(ResetCountdown.text(now: now, resetAt: reset), "1小时30分钟")
        XCTAssertEqual(L10n.format(.afterReset, "1小时30分钟"), "1小时30分钟后重置")
        XCTAssertEqual(L10n.windowTitle(code: "WK", fallback: "每周"), "每周")

        AppLanguageContext.current = .english
        XCTAssertEqual(ResetCountdown.text(now: now, resetAt: reset), "1h 30m")
        XCTAssertEqual(L10n.windowTitle(code: "5H", fallback: "5 小时"), "5 hours")
        XCTAssertEqual(L10n.text(.signedOut), "Signed out")

        AppLanguageContext.current = .zhHant
        XCTAssertEqual(ResetCountdown.text(now: now, resetAt: reset), "1小時30分鐘")
        XCTAssertEqual(L10n.format(.afterExpiry, "1小時30分鐘"), "1小時30分鐘後到期")

        AppLanguageContext.current = .japanese
        XCTAssertEqual(ResetCountdown.text(now: now, resetAt: reset), "1時間30分")
        XCTAssertEqual(L10n.providerName(""), "現在のプロバイダ")
        XCTAssertEqual(L10n.providerName("当前供应商"), "現在のプロバイダ")
        XCTAssertEqual(L10n.providerName("Relay A"), "Relay A")
    }

    func testAllLocalizationKeysAreNonEmptyAcrossAllLanguages() {
        let previous = AppLanguageContext.current
        defer { AppLanguageContext.current = previous }

        XCTAssertEqual(AppLanguage.allCases.count, 4)
        XCTAssertFalse(L10nKey.allCases.isEmpty)

        for language in AppLanguage.allCases {
            AppLanguageContext.current = language
            for key in L10nKey.allCases {
                let value = L10n.text(key).trimmingCharacters(in: .whitespacesAndNewlines)
                XCTAssertFalse(value.isEmpty, "Empty localization for \(language.rawValue).\(key)")
            }
        }
    }

    func testLocalizationFormatSpecifiers() {
        let previous = AppLanguageContext.current
        defer { AppLanguageContext.current = previous }

        AppLanguageContext.current = .zhHans
        XCTAssertEqual(L10n.format(.tokenBreakdownFormat, "1.2M", "300K", "500K"), "输入 1.2M · 输出 300K · 缓存 500K")
        XCTAssertEqual(L10n.format(.intervalSeconds, 30), "30 秒")
        XCTAssertEqual(L10n.format(.intervalMinutes, 5), "5 分钟")
        XCTAssertEqual(L10n.format(.notifyThresholdTitle, "Cursor"), "Cursor 额度预警")
        XCTAssertEqual(L10n.format(.notifyExhaustedBody, "2小时15分钟"), "预计 2小时15分钟 后恢复。")

        AppLanguageContext.current = .zhHant
        XCTAssertEqual(L10n.format(.tokenBreakdownFormat, "1.2M", "300K", "500K"), "輸入 1.2M · 輸出 300K · 快取 500K")
        XCTAssertEqual(L10n.format(.intervalSeconds, 30), "30 秒")
        XCTAssertEqual(L10n.format(.intervalMinutes, 5), "5 分鐘")
        XCTAssertEqual(L10n.format(.notifyThresholdTitle, "Cursor"), "Cursor 額度預警")
        XCTAssertEqual(L10n.format(.notifyExhaustedBody, "2小時15分鐘"), "預計 2小時15分鐘 後恢復。")

        AppLanguageContext.current = .english
        XCTAssertEqual(L10n.format(.tokenBreakdownFormat, "1.2M", "300K", "500K"), "In 1.2M · Out 300K · Cache 500K")
        XCTAssertEqual(L10n.format(.intervalSeconds, 30), "30s")
        XCTAssertEqual(L10n.format(.intervalMinutes, 5), "5m")
        XCTAssertEqual(L10n.format(.notifyThresholdTitle, "Cursor"), "Cursor Quota Warning")
        XCTAssertEqual(L10n.format(.notifyExhaustedBody, "2h 15m"), "Expected to reset in 2h 15m.")

        AppLanguageContext.current = .japanese
        XCTAssertEqual(L10n.format(.tokenBreakdownFormat, "1.2M", "300K", "500K"), "入力 1.2M · 出力 300K · キャッシュ 500K")
        XCTAssertEqual(L10n.format(.intervalSeconds, 30), "30 秒")
        XCTAssertEqual(L10n.format(.intervalMinutes, 5), "5 分")
        XCTAssertEqual(L10n.format(.notifyThresholdTitle, "Cursor"), "Cursor クォータ警告")
        XCTAssertEqual(L10n.format(.notifyExhaustedBody, "2時間15分"), "約 2時間15分 後にリセット予定です。")
    }
}
