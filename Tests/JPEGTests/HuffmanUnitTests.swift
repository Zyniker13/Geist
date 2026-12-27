import XCTest
@testable import JPEG

final class HuffmanUnitTests: XCTestCase {
    /// A valid complete Huffman code: 1 code of length 1 (code 0), 1 of length
    /// 2 (code 10), 2 of length 3 (codes 110, 111). The canonical construction
    /// assigns them in order.
    func testCanonicalConstruction() throws {
        let table = HuffmanTable(tableClass: 0, id: 0,
                                 bitsPerLength: [1, 1, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
                                 symbols: [0, 1, 2, 3])
        var dec = try HuffmanDecoder(table)
        // len1: code 0 (sym0). len2: (0+1)<<1 = 2 = 10 (sym1). len3: (2+1)<<1 = 6 = 110 (sym2), 111 (sym3).
        var reader = BitReader([0b0000_0000])  // code 0 → sym 0
        XCTAssertEqual(try dec.decode(reader: &reader), 0)
        reader = BitReader([0b1000_0000])  // code 10 → sym 1
        XCTAssertEqual(try dec.decode(reader: &reader), 1)
        reader = BitReader([0b1100_0000])  // code 110 → sym 2
        XCTAssertEqual(try dec.decode(reader: &reader), 2)
        reader = BitReader([0b1110_0000])  // code 111 → sym 3
        XCTAssertEqual(try dec.decode(reader: &reader), 3)
    }

    func testExtendValue() {
        // T.81 B.2.3.1 (EXTEND): for n bits, v < 2^(n-1) → v + 1 - 2^n, else v.
        // n=1: v=0 → -1, v=1 → 1.
        XCTAssertEqual(extendValue(0, bits: 1), -1)
        XCTAssertEqual(extendValue(1, bits: 1), 1)
        // n=2: 2^(n-1)=2; v=0 → -3, v=1 → -2, v=2 → 2, v=3 → 3.
        XCTAssertEqual(extendValue(0, bits: 2), -3)
        XCTAssertEqual(extendValue(1, bits: 2), -2)
        XCTAssertEqual(extendValue(2, bits: 2), 2)
        XCTAssertEqual(extendValue(3, bits: 2), 3)
        // n=3: 2^(n-1)=4; v=0 → -7, v=3 → -4, v=4 → 4, v=7 → 7.
        XCTAssertEqual(extendValue(0, bits: 3), -7)
        XCTAssertEqual(extendValue(4, bits: 3), 4)
        XCTAssertEqual(extendValue(7, bits: 3), 7)
    }
}
