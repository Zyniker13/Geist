// Unit tests for the IPv4 and IPv6 building blocks (M1).
//
// These pin the exact behavior of the URL Standard's IPv4 parser, IPv4
// number parser, IPv4 serializer, IPv6 parser and IPv6 serializer. The WPT
// conformance harness exercises them through the full parser in M2; these
// tests exercise them directly.

import XCTest
import WHATWGURL

final class IPv4Tests: XCTestCase {
    // MARK: dotted-decimal

    func testDottedDecimal() {
        XCTAssertEqual(IPv4.parse("1.2.3.4"), 0x01020304)
        XCTAssertEqual(IPv4.parse("255.255.255.255"), 0xFFFFFFFF)
        XCTAssertEqual(IPv4.parse("0.0.0.0"), 0)
    }

    func testTrailingDotDropped() {
        XCTAssertEqual(IPv4.parse("1.2.3.4."), 0x01020304)
    }

    // MARK: fewer than four parts (padded with leading zeros)

    func testFewerThanFourParts() {
        XCTAssertEqual(IPv4.parse("192.168.257"), 0xC0A80101)
        XCTAssertEqual(IPv4.parse("192.168.257."), 0xC0A80101)
        // A single part is the low bits; serialize shows the padding.
        XCTAssertEqual(IPv4.serialize(IPv4.parse("256")!), "0.0.1.0")
        XCTAssertEqual(IPv4.serialize(IPv4.parse("999999999")!), "59.154.201.255")
        XCTAssertEqual(IPv4.parse("4294967295"), 0xFFFFFFFF)
    }

    // MARK: hex and octal forms

    func testHexForm() {
        XCTAssertEqual(IPv4.parse("192.0x00A80001"), 0xC0A80001)
        XCTAssertEqual(IPv4.parse("0xffffffff"), 0xFFFFFFFF)
        XCTAssertEqual(IPv4.parse("0x.0x.0"), 0)
        XCTAssertEqual(IPv4.parse("0x.0x.0x.0x"), 0)
    }

    func testOctalForm() {
        XCTAssertEqual(IPv4.parse("00.00.00.00"), 0)
        XCTAssertEqual(IPv4.parse("0000000000000000000000000000000000000000177.0.0.1"), 0x7F000001)
    }

    // MARK: failures

    func testTooManyParts() {
        XCTAssertNil(IPv4.parse("1.2.3.4.5"))
    }

    func testNonNumericPart() {
        XCTAssertNil(IPv4.parse("1.2.3.x"))
        XCTAssertNil(IPv4.parse("a.b.c.d"))
    }

    func testPartOutOfRange() {
        // A part other than the last that is > 255 is a failure.
        XCTAssertNil(IPv4.parse("256.1.1.1"))
        // With fewer than four parts the last part may exceed 255 (it spills
        // into the lower bits); 1.2.400 -> 1.2.1.144.
        XCTAssertEqual(IPv4.parse("1.2.400"), 0x01020190)
        XCTAssertEqual(IPv4.serialize(IPv4.parse("1.2.400")!), "1.2.1.144")
    }

    func testLastPartOverflow() {
        // 0xFFFFFFFF + 1 overflows the 32-bit address.
        XCTAssertNil(IPv4.parse("4294967296"))
    }

    func testEmptyPart() {
        // "1..3.4" has an empty part that is not numeric.
        XCTAssertNil(IPv4.parse("1..3.4"))
    }

    // MARK: serializer

    func testSerialize() {
        XCTAssertEqual(IPv4.serialize(0x01020304), "1.2.3.4")
        XCTAssertEqual(IPv4.serialize(0xC0A80001), "192.168.0.1")
        XCTAssertEqual(IPv4.serialize(0), "0.0.0.0")
        XCTAssertEqual(IPv4.serialize(0xFFFFFFFF), "255.255.255.255")
    }

    func testOctets() {
        let o = IPv4.octets(0x01020304)
        XCTAssertEqual(o.0, 1)
        XCTAssertEqual(o.1, 2)
        XCTAssertEqual(o.2, 3)
        XCTAssertEqual(o.3, 4)
    }
}

final class IPv6Tests: XCTestCase {
    // MARK: full form

    func testFullForm() {
        XCTAssertEqual(IPv6.parse("0:0:0:0:0:0:0:1"), IPv6.Address([0,0,0,0,0,0,0,1]))
        XCTAssertEqual(IPv6.parse("0:1:0:1:0:1:0:1"), IPv6.Address([0,1,0,1,0,1,0,1]))
        XCTAssertEqual(IPv6.parse("1:0:1:0:1:0:1:0"), IPv6.Address([1,0,1,0,1,0,1,0]))
    }

    // MARK: compression

    func testCompression() {
        XCTAssertEqual(IPv6.parse("2001::1"), IPv6.Address([0x2001,0,0,0,0,0,0,1]))
        XCTAssertEqual(IPv6.parse("1::"), IPv6.Address([1,0,0,0,0,0,0,0]))
        XCTAssertEqual(IPv6.parse("::1"), IPv6.Address([0,0,0,0,0,0,0,1]))
        XCTAssertEqual(IPv6.parse("::"), IPv6.Address([0,0,0,0,0,0,0,0]))
        XCTAssertEqual(IPv6.parse("1:2:0:0:5:0:0:0"), IPv6.Address([1,2,0,0,5,0,0,0]))
        XCTAssertEqual(IPv6.parse("1:2:0:0:0:0:0:3"), IPv6.Address([1,2,0,0,0,0,0,3]))
        XCTAssertEqual(IPv6.parse("1:2::3"), IPv6.Address([1,2,0,0,0,0,0,3]))
    }

    // MARK: embedded IPv4

    func testEmbeddedIPv4() {
        XCTAssertEqual(IPv6.parse("::127.0.0.1"), IPv6.Address([0,0,0,0,0,0,0x7f00,1]))
        XCTAssertEqual(IPv6.parse("0:0:0:0:0:0:13.1.68.3"), IPv6.Address([0,0,0,0,0,0,0xd01,0x4403]))
    }

    // MARK: failures

    func testTooManyPieces() {
        XCTAssertNil(IPv6.parse("1:2:3:4:5:6:7:8:9"))
    }

    func testTooFewPieces() {
        // No compression and fewer than eight pieces is a failure.
        XCTAssertNil(IPv6.parse("1:2:3"))
    }

    func testMultipleCompression() {
        XCTAssertNil(IPv6.parse("1::2::3"))
    }

    func testTrailingColon() {
        XCTAssertNil(IPv6.parse("1:2:3:4:5:6:7:8:"))
    }

    func testEmbeddedIPv4TooManyPieces() {
        // Seven pieces before the embedded IPv4 would need nine pieces total.
        XCTAssertNil(IPv6.parse("1:2:3:4:5:6:7:8.9.10.11"))
    }

    func testEmbeddedIPv4OutOfRange() {
        XCTAssertNil(IPv6.parse("::256.0.0.1"))
    }

    func testEmpty() {
        XCTAssertNil(IPv6.parse(""))
    }

    // MARK: serializer

    func testSerializeFull() {
        XCTAssertEqual(IPv6.serialize(IPv6.Address([0,1,0,1,0,1,0,1])), "0:1:0:1:0:1:0:1")
        XCTAssertEqual(IPv6.serialize(IPv6.Address([1,0,1,0,1,0,1,0])), "1:0:1:0:1:0:1:0")
    }

    func testSerializeCompressed() {
        XCTAssertEqual(IPv6.serialize(IPv6.Address([0x2001,0,0,0,0,0,0,1])), "2001::1")
        XCTAssertEqual(IPv6.serialize(IPv6.Address([1,0,0,0,0,0,0,0])), "1::")
        XCTAssertEqual(IPv6.serialize(IPv6.Address([0,0,0,0,0,0,0,1])), "::1")
        XCTAssertEqual(IPv6.serialize(IPv6.Address([0,0,0,0,0,0,0,0])), "::")
        XCTAssertEqual(IPv6.serialize(IPv6.Address([1,2,0,0,5,0,0,0])), "1:2:0:0:5::")
        XCTAssertEqual(IPv6.serialize(IPv6.Address([1,2,0,0,0,0,0,3])), "1:2::3")
    }

    func testSerializeEmbeddedIPv4() {
        XCTAssertEqual(IPv6.serialize(IPv6.Address([0,0,0,0,0,0,0x7f00,1])), "::7f00:1")
        XCTAssertEqual(IPv6.serialize(IPv6.Address([0,0,0,0,0,0,0xd01,0x4403])), "::d01:4403")
    }

    // MARK: round trip

    func testRoundTrip() {
        for input in ["2001::1", "1::", "::1", "::", "1:2::3", "0:1:0:1:0:1:0:1", "1:0:1:0:1:0:1:0", "::127.0.0.1"] {
            guard let a = IPv6.parse(input) else {
                XCTFail("parse failed for \(input)")
                continue
            }
            let s = IPv6.serialize(a)
            XCTAssertEqual(IPv6.parse(s), a, "round trip failed for \(input) -> \(s)")
        }
    }
}
