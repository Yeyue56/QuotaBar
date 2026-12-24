import XCTest
@testable import QuotaBarCore

/// 验证版本号仅来源于 Info.plist，并覆盖构建号缺失与空白字符场景。
final class AppVersionTests: XCTestCase {
    func testParsesShortVersionAndBuildNumber() {
        let version = AppVersion(infoDictionary: [
            "CFBundleShortVersionString": "0.4.0",
            "CFBundleVersion": "6",
        ])
        XCTAssertEqual(version?.shortVersion, "0.4.0")
        XCTAssertEqual(version?.buildNumber, "6")
        XCTAssertEqual(version?.badgeText, "v0.4.0")
        XCTAssertEqual(version?.detailText, "QuotaBar v0.4.0 (6)")
    }

    func testTrimsWhitespaceAndHandlesMissingBuildNumber() {
        let version = AppVersion(infoDictionary: [
            "CFBundleShortVersionString": " 0.4.0 \n",
            "CFBundleVersion": "   ",
        ])
        XCTAssertEqual(version?.badgeText, "v0.4.0")
        XCTAssertNil(version?.buildNumber)
        XCTAssertEqual(version?.detailText, "QuotaBar v0.4.0")
    }

    func testReturnsNilWithoutShortVersion() {
        XCTAssertNil(AppVersion(infoDictionary: nil))
        XCTAssertNil(AppVersion(infoDictionary: [:]))
        XCTAssertNil(AppVersion(infoDictionary: ["CFBundleShortVersionString": "  "]))
    }
}
