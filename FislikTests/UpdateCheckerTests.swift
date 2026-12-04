@testable import Fislik
import XCTest

final class UpdateCheckerTests: XCTestCase {
    func testVersionComparison() {
        XCTAssertTrue(UpdateChecker.isVersion("1.5", newerThan: "1.4"))
        XCTAssertTrue(UpdateChecker.isVersion("1.10", newerThan: "1.9"))
        XCTAssertTrue(UpdateChecker.isVersion("2.0", newerThan: "1.99.9"))
        XCTAssertTrue(UpdateChecker.isVersion("1.4.1", newerThan: "1.4"))
        XCTAssertFalse(UpdateChecker.isVersion("1.4", newerThan: "1.4.0"))
        XCTAssertFalse(UpdateChecker.isVersion("1.3", newerThan: "1.4"))
        XCTAssertFalse(UpdateChecker.isVersion("1.4", newerThan: "1.4"))
    }
}
