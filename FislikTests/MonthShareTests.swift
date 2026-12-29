import XCTest
@testable import Fislik

final class MonthShareTests: XCTestCase {
    func testDecodesWithAndWithoutUrl() throws {
        let json = #"[{"id": "a", "period": "2026-12", "created_at": "2026-12-29T10:00:00Z", "expires_at": "2027-01-28T10:00:00Z", "url": "https://x/paylasim/t"}, {"id": "b", "period": "2026-11", "created_at": "2026-12-01T10:00:00Z", "expires_at": "2026-12-31T10:00:00Z", "url": null}]"#
        let shares = try APIClient.decoder.decode([MonthShare].self, from: Data(json.utf8))
        XCTAssertEqual(shares[0].url, "https://x/paylasim/t")
        XCTAssertNil(shares[1].url)
        XCTAssertGreaterThan(shares[0].expiresAt, shares[0].createdAt)
    }
}
