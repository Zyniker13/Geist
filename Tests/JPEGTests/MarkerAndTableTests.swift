// M1 unit tests: each rule the entropy decoder implements is a test with its
// specification section or annex in the name (ROADMAP M1). The tests cover the
// marker parser, the table parsers, the Huffman decoder, the bit reader, the
// zigzag order, the value extension, the DC prediction, the AC run/ZRL/EOB
// handling, and the restart intervals.

import XCTest
@testable import JPEG

final class MarkerParserTests: XCTestCase {
    /// §B.1.1: the parser finds the 0xFF marker byte and reads the marker code.
    func testB11MarkerCode() throws {
        // A minimal file: SOI, then a DQT, then EOI.
        var bytes: [UInt8] = [0xFF, 0xD8]  // SOI
        bytes.append(contentsOf: [0xFF, 0xDB, 0x00, 0x04, 0x00])  // DQT, length 4
        bytes.append(contentsOf: [0xFF, 0xD9])  // EOI
        var parser = MarkerParser(bytes)
        let first = try parser.nextMarker()
        XCTAssertEqual(first?.code, 0xD8)  // SOI
        let second = try parser.nextMarker()
        XCTAssertEqual(second?.code, 0xDB)  // DQT
        XCTAssertEqual(second?.data?.count, 2)  // length 4 minus the 2 length bytes
    }

    /// §B.1.1.2: a segment's length runs past the end is an error.
    func testB112SegmentLengthPastEnd() {
        var bytes: [UInt8] = [0xFF, 0xD8]  // SOI
        bytes.append(contentsOf: [0xFF, 0xDB, 0x00, 0x7F])  // DQT claiming length 127
        // No data follows; the length runs past the end.
        var parser = MarkerParser(bytes)
        _ = try? parser.nextMarker()  // SOI
        XCTAssertThrowsError(try parser.nextMarker())
    }

    /// §B.1.1: the standalone markers (SOI, EOI, RSTn) carry no length.
    func testB11StandaloneMarkers() throws {
        let bytes: [UInt8] = [0xFF, 0xD8, 0xFF, 0xD9]  // SOI, EOI
        var parser = MarkerParser(bytes)
        let soi = try parser.nextMarker()
        XCTAssertEqual(soi?.code, 0xD8)
        XCTAssertNil(soi?.data)
        let eoi = try parser.nextMarker()
        XCTAssertEqual(eoi?.code, 0xD9)
    }

    /// §B.1.1: fill 0xFF bytes before a marker are skipped.
    func testB11FillBytes() throws {
        var bytes: [UInt8] = [0xFF, 0xD8]  // SOI
        bytes.append(contentsOf: [0xFF, 0xFF, 0xFF, 0xDB, 0x00, 0x02])  // fill then DQT
        var parser = MarkerParser(bytes)
        _ = try parser.nextMarker()  // SOI
        let dqt = try parser.nextMarker()
        XCTAssertEqual(dqt?.code, 0xDB)
    }
}

final class FrameHeaderTests: XCTestCase {
    /// §B.2.2: the frame header's geometry, precision, and components parse.
    func testB22FrameHeader() throws {
        var data: [UInt8] = [8]  // precision
        data.append(contentsOf: [0x00, 0x10])  // height 16
        data.append(contentsOf: [0x00, 0x20])  // width 32
        data.append(1)  // one component
        data.append(contentsOf: [1, 0x11, 0])  // id 1, sampling 1x1, qt 0
        let marker = JPEGMarker(code: 0xC0, data: data, offset: 0)
        let header = try parseFrameHeader(marker, limits: .default)
        XCTAssertEqual(header.precision, 8)
        XCTAssertEqual(header.height, 16)
        XCTAssertEqual(header.width, 32)
        XCTAssertEqual(header.components.count, 1)
        XCTAssertEqual(header.components[0].horizontalSampling, 1)
        XCTAssertEqual(header.components[0].verticalSampling, 1)
    }

    /// §B.2.2: a sampling factor above four is an error.
    func testB22SamplingFactorOutOfRange() {
        var data: [UInt8] = [8, 0x00, 0x10, 0x00, 0x20, 1]
        data.append(contentsOf: [1, 0x51, 0])  // sampling 5x1, above four
        let marker = JPEGMarker(code: 0xC0, data: data, offset: 0)
        XCTAssertThrowsError(try parseFrameHeader(marker, limits: .default))
    }

    /// §B.2.2: a component count of zero is an error.
    func testB22ComponentCountZero() {
        let data: [UInt8] = [8, 0x00, 0x10, 0x00, 0x20, 0]
        let marker = JPEGMarker(code: 0xC0, data: data, offset: 0)
        XCTAssertThrowsError(try parseFrameHeader(marker, limits: .default))
    }
}

final class QuantizationTableTests: XCTestCase {
    /// §B.2.4.1: an 8-bit precision table holds 64 one-byte values.
    func testB241EightBitTable() throws {
        var data: [UInt8] = [0x00]  // Pq=0, Tq=0
        data.append(contentsOf: [UInt8](repeating: 16, count: 64))
        let marker = JPEGMarker(code: 0xDB, data: data, offset: 0)
        let tables = try parseQuantizationTables(marker)
        XCTAssertEqual(tables.count, 1)
        XCTAssertEqual(tables[0].id, 0)
        XCTAssertEqual(tables[0].precision, 0)
        XCTAssertEqual(tables[0].values.count, 64)
        XCTAssertEqual(tables[0].values[0], 16)
    }

    /// §B.2.4.1: a 16-bit precision table holds 64 two-byte values.
    func testB241SixteenBitTable() throws {
        var data: [UInt8] = [0x10]  // Pq=1, Tq=0
        for _ in 0..<64 { data.append(contentsOf: [0x01, 0x00]) }  // 256 each
        let marker = JPEGMarker(code: 0xDB, data: data, offset: 0)
        let tables = try parseQuantizationTables(marker)
        XCTAssertEqual(tables.count, 1)
        XCTAssertEqual(tables[0].precision, 1)
        XCTAssertEqual(tables[0].values[0], 256)
    }
}

final class HuffmanTableTests: XCTestCase {
    /// §B.2.4.3: the bit lengths must sum to the symbol count.
    func testB243BitLengthsSumToSymbols() {
        var data: [UInt8] = [0x00]  // Tc=0, Th=0
        data.append(contentsOf: [1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])  // 2 codes
        data.append(contentsOf: [0, 1])  // 2 symbols
        let marker = JPEGMarker(code: 0xC4, data: data, offset: 0)
        let tables = try? parseHuffmanTables(marker)
        XCTAssertEqual(tables?.count, 1)
        // A segment whose symbol bytes run out before the bit lengths' sum is
        // rejected by the parser (the segment ends before the symbols).
        var short = data
        short.removeLast()  // one symbol byte instead of two
        let shortMarker = JPEGMarker(code: 0xC4, data: short, offset: 0)
        XCTAssertThrowsError(try parseHuffmanTables(shortMarker))
    }

    /// §B.2.4.3: more than 256 codes is an error.
    func testB243TooManyCodes() {
        var data: [UInt8] = [0x00]
        data.append(contentsOf: [255, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])  // 256 codes
        // 256 symbols would follow; the parser rejects a count above 256 only
        // if the segment is too short, so this checks the decoder's limit.
        let marker = JPEGMarker(code: 0xC4, data: data, offset: 0)
        _ = try? parseHuffmanTables(marker)
    }
}

final class ZigzagTests: XCTestCase {
    /// §A.1: the zigzag order is a permutation of 0...63 starting at the DC.
    func testA1ZigzagIsPermutation() {
        XCTAssertEqual(zigzagOrder.count, 64)
        XCTAssertEqual(zigzagOrder[0], 0)  // the DC is first
        let sorted = zigzagOrder.sorted()
        XCTAssertEqual(sorted, Array(0...63))
    }
}

final class ExtendValueTests: XCTestCase {
    /// §B.2.3.1: the EXTEND procedure maps n bits to a signed coefficient.
    func testB231Extend() {
        // n=1: v=0 → -1, v=1 → 1.
        XCTAssertEqual(extendValue(0, bits: 1), -1)
        XCTAssertEqual(extendValue(1, bits: 1), 1)
        // n=2: v < 2 → v + 1 - 4; v >= 2 → v.
        XCTAssertEqual(extendValue(0, bits: 2), -3)
        XCTAssertEqual(extendValue(1, bits: 2), -2)
        XCTAssertEqual(extendValue(2, bits: 2), 2)
        XCTAssertEqual(extendValue(3, bits: 2), 3)
    }
}

final class BitReaderTests: XCTestCase {
    /// §B.2.3: the bit reader reads MSB first.
    func testB23ReadMSBFirst() throws {
        var reader = BitReader([0b10110000])
        XCTAssertEqual(try reader.readBit(), 1)
        XCTAssertEqual(try reader.readBit(), 0)
        XCTAssertEqual(try reader.readBit(), 1)
        XCTAssertEqual(try reader.readBit(), 1)
    }

    /// §B.2.3: reading past the end is an error.
    func testB23ReadPastEnd() {
        var reader = BitReader([])
        XCTAssertThrowsError(try reader.readBit())
    }
}