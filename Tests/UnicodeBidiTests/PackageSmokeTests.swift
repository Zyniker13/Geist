import XCTest
@testable import UnicodeBidi

/// M0 smoke test: the package builds and the test targets link. Replaced by
/// real tests as the milestones land.
final class PackageSmokeTests: XCTestCase {
    func testPackageBuilds() {
        XCTAssertTrue(true)
    }
}