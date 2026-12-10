import XCTest
@testable import QuotaBarCore

final class PackageSmokeTests: XCTestCase {
    func testProductName() {
        XCTAssertEqual(QuotaBarCoreMarker.productName, "QuotaBar")
    }
}
