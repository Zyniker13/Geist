// Unit tests for the public API shape (M0).
//
// These are the library's own tests, separate from the WPT conformance
// harness. M0 establishes the public shape; later milestones add behavior
// tests here as each state and operation lands.

import XCTest
import WHATWGURL

final class WebAddressAPITests: XCTestCase {
    func testParseBasicURL() {
        // M2: the parser now succeeds on valid input.
        let u = WebAddress("https://example.org/")
        XCTAssertNotNil(u)
        XCTAssertEqual(u?.scheme, "https")
        XCTAssertEqual(u?.hostname, "example.org")
        XCTAssertEqual(u?.port, "")
        XCTAssertEqual(u?.pathname, "/")
        XCTAssertEqual(u?.href, "https://example.org/")
        XCTAssertEqual(u?.origin, "https://example.org")
        let r = WebAddress.parse("https://example.org/")
        XCTAssertNotNil(r.url)
        XCTAssertNil(r.error)
    }

    func testParseInvalidFails() {
        // A special URL with no host is invalid.
        XCTAssertNil(WebAddress("http://"))
        let r = WebAddress.parse("http://")
        XCTAssertNil(r.url)
        XCTAssertNotNil(r.error)
    }

    func testPercentEncodeSetMembership() {
        // Spot-check the sets against the URL Standard.
        XCTAssertTrue(PercentEncode.query.contains(0x20))   // SPACE
        XCTAssertTrue(PercentEncode.query.contains(0x23))   // #
        XCTAssertFalse(PercentEncode.query.contains(0x27))  // ' not in query
        XCTAssertTrue(PercentEncode.specialQuery.contains(0x27))
        XCTAssertTrue(PercentEncode.fragment.contains(0x22)) // "
        XCTAssertFalse(PercentEncode.fragment.contains(0x23)) // # not in fragment
        XCTAssertTrue(PercentEncode.path.contains(0x3F))     // ?
        XCTAssertTrue(PercentEncode.userInfo.contains(0x40)) // @
        XCTAssertTrue(PercentEncode.component.contains(0x26)) // &
        XCTAssertTrue(PercentEncode.formUrlEncoded.contains(0x7E)) // ~
    }

    func testPercentEncodeDecodeRoundTrip() {
        let s = "a b c"
        let enc = PercentEncode.encode(s, using: .query)
        XCTAssertEqual(enc, "a%20b%20c")
        XCTAssertEqual(PercentEncode.decode(enc), s)
    }

    func testPercentEncodeNonASCII() {
        // † is U+2020, UTF-8 E2 80 A0; all three bytes are > 0x7E so encoded.
        XCTAssertEqual(PercentEncode.encode("†", using: .specialQuery), "%E2%80%A0")
    }
}
