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
}
