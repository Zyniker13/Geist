// Unit tests for host miscellaneous: forbidden code points and opaque hosts.
// (M1)

import XCTest
import WHATWGURL

final class HostCodePointTests: XCTestCase {
    func testForbiddenHostSet() {
        let forbidden: [Character] = [
            "\0", "\t", "\n", "\r", " ", "#", "/", ":", "<", ">", "?", "@",
            "[", "\\", "]", "^", "|",
        ]
        for c in forbidden {
            XCTAssertTrue(HostCodePoint.forbiddenHost.contains(c), "\(c)")
        }
        // Not forbidden.
        for c in ["a", "Z", "0", ".", "-", "_", "~", "%", "\u{7F}"] {
            XCTAssertFalse(HostCodePoint.forbiddenHost.contains(c), "\(c)")
        }
    }

    func testContainsForbiddenHost() {
        XCTAssertTrue(HostCodePoint.containsForbiddenHost("exa[mple.org"))
        XCTAssertTrue(HostCodePoint.containsForbiddenHost("a b"))
        XCTAssertTrue(HostCodePoint.containsForbiddenHost("a/b"))
        XCTAssertFalse(HostCodePoint.containsForbiddenHost("example.org"))
        XCTAssertFalse(HostCodePoint.containsForbiddenHost(""))
    }

    func testForbiddenDomain() {
        // C0 controls, % and DELETE are forbidden domain code points.
        XCTAssertTrue(HostCodePoint.isForbiddenDomain("\u{01}"))
        XCTAssertTrue(HostCodePoint.isForbiddenDomain("%"))
        XCTAssertTrue(HostCodePoint.isForbiddenDomain("\u{7F}"))
        // A forbidden host code point is also a forbidden domain code point.
        XCTAssertTrue(HostCodePoint.isForbiddenDomain("#"))
        // A normal domain character is fine.
        XCTAssertFalse(HostCodePoint.isForbiddenDomain("a"))
        XCTAssertFalse(HostCodePoint.isForbiddenDomain("-"))
    }

    func testContainsForbiddenDomain() {
        XCTAssertTrue(HostCodePoint.containsForbiddenDomain("exa%mple.org"))
        XCTAssertTrue(HostCodePoint.containsForbiddenDomain("exa\u{01}mple.org"))
        XCTAssertFalse(HostCodePoint.containsForbiddenDomain("example.org"))
    }
}

final class OpaqueHostTests: XCTestCase {
    func testSpecialHostsAreNotOpaque() {
        XCTAssertFalse(OpaqueHost.isOpaque(isSpecial: true, host: "example.org"))
        XCTAssertFalse(OpaqueHost.isOpaque(isSpecial: true, host: "1.2.3.4"))
        XCTAssertFalse(OpaqueHost.isOpaque(isSpecial: true, host: "[::1]"))
    }

    func testNonSpecialDomainIsOpaque() {
        XCTAssertTrue(OpaqueHost.isOpaque(isSpecial: false, host: "example.org"))
    }

    func testNonSpecialIPLiteralsAreNotOpaque() {
        XCTAssertFalse(OpaqueHost.isOpaque(isSpecial: false, host: "1.2.3.4"))
        XCTAssertFalse(OpaqueHost.isOpaque(isSpecial: false, host: "[::1]"))
    }
}
