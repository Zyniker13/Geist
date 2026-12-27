/// The JPEG Huffman decoding and the bit reader — M1.
///
/// The entropy-coded segment of a scan is a sequence of Huffman-coded
/// coefficients (T.81, B.2.3): for each block, a DC coefficient (the
/// difference from the previous block's DC, predicted) and then AC
/// coefficients until the end-of-block (EOB) symbol. The Huffman tables map
/// bit patterns to symbols (T.81, B.2.4.3); this file builds the decode tables
/// and reads the bits.
///
/// The specification's text is under the ITU-T terms and is never copied here;
/// the rules are written in this library's own words and cited by section.

import Foundation

/// The bit reader: reads bits from the entropy-coded segment, MSB first
/// (T.81, B.2.3). It refills from the input byte by byte and tracks the byte
/// offset for error reporting.
public struct BitReader {
    /// The input bytes (the entropy-coded segment).
    let bytes: [UInt8]
    /// The current byte offset.
    var bytePosition: Int = 0
    /// The current bit within the byte (0...7, MSB first).
    var bitPosition: Int = 0
    /// The current byte's bits, shifted left as they are consumed.
    var currentByte: UInt8 = 0

    public init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    /// Read one bit (0 or 1), MSB first. Throws `JPEGError` when the input
    /// ends before the bit (a truncated scan; T.81, B.2.3).
    public mutating func readBit() throws -> Int {
        if bitPosition == 0 {
            guard bytePosition < bytes.count else {
                throw JPEGError(rule: "the scan ends before the bit", offset: bytePosition,
                                section: "B.2.3")
            }
            currentByte = bytes[bytePosition]
            bytePosition += 1
            bitPosition = 8
        }
        bitPosition -= 1
        let bit = Int((currentByte >> UInt8(bitPosition)) & 1)
        return bit
    }

    /// Read `count` bits, MSB first, as an unsigned value. Throws `JPEGError`
    /// when the input ends before the bits.
    public mutating func readBits(_ count: Int) throws -> Int {
        var value = 0
        for _ in 0..<count {
            let bit = try readBit()
            value = (value << 1) | bit
        }
        return value
    }

    /// The byte offset of the next unread bit, for error reporting.
    public var offset: Int { bytePosition }

    /// Skip a restart marker's two-byte token (0xFF, 0xDn) at the current byte
    /// boundary (§B.2.3.1, §B.2.4.1). The restart marker sits at a byte boundary
    /// in the entropy segment; this discards its two bytes and realigns the
    /// reader. Throws `JPEGError` when the input ends or the token is not a
    /// restart marker.
    public mutating func skipRestartMarker() throws {
        // Realign to the next byte boundary: discard the partial bits of the
        // current byte (a restart marker always starts at a byte boundary, so
        // the bits read so far fill the current byte exactly at the boundary).
        if bitPosition != 8 && bitPosition != 0 {
            // Consume the remaining bits of the current byte.
            bitPosition = 0
        }
        guard bytePosition + 2 <= bytes.count else {
            throw JPEGError(rule: "the scan ends before the restart marker",
                            offset: bytePosition, section: "B.2.3.1")
        }
        guard bytes[bytePosition] == 0xFF, (0xD0...0xD7).contains(bytes[bytePosition + 1]) else {
            throw JPEGError(rule: "expected a restart marker, found \(String(format: "%02X %02X", bytes[bytePosition], bytes[bytePosition + 1]))",
                            offset: bytePosition, section: "B.2.3.1")
        }
        bytePosition += 2
    }
}

/// A Huffman decode table built from a `HuffmanTable` (T.81, B.2.4.3). The
/// table maps a bit pattern (the code, MSB first) to its symbol; codes are
/// built by the canonical Huffman construction the standard's table format
/// implies (T.81, B.2.4.3, the "Huffman code" construction).
public struct HuffmanDecoder {
    /// The first code of each bit length (1...16 bits), or -1 when no code
    /// has that length.
    let firstCode: [Int]
    /// The number of codes of each bit length.
    let bitsPerLength: [Int]
    /// The symbol index of each code, indexed by length then position.
    let symbolIndex: [[Int]]
    /// The symbols, in the order the codes are assigned.
    let symbols: [Int]
    /// The maximum code length.
    let maxLength: Int

    /// Build the decode table from a `HuffmanTable`. Throws `JPEGError` when
    /// the table is malformed (the symbol count does not match the bit lengths,
    /// or the codes cannot be built).
    public init(_ table: HuffmanTable) throws {
        bitsPerLength = table.bitsPerLength.map { Int($0) }
        maxLength = bitsPerLength.count
        // The canonical Huffman construction (T.81, B.2.4.3): the codes are
        // assigned in order of increasing length, and within a length in the
        // order the symbols appear. Each entry of `symbolIndex` is the index
        // into `symbols` of the code with that (length, position).
        var code = 0
        var firstCode = [Int](repeating: -1, count: maxLength + 1)
        var symbolIndex = [[Int]](repeating: [], count: maxLength + 1)
        var symbolPos = 0
        for length in 1...maxLength {
            code <<= 1
            firstCode[length] = code
            for _ in 0..<bitsPerLength[length - 1] {
                symbolIndex[length].append(symbolPos)
                symbolPos += 1
                code += 1
            }
        }
        self.firstCode = firstCode
        self.symbols = table.symbols.map { Int($0) }
        self.symbolIndex = symbolIndex
        guard symbolPos == table.symbols.count else {
            throw JPEGError(rule: "the Huffman table's bit lengths sum to \(symbolPos), "
                            + "but it carries \(table.symbols.count) symbols",
                            offset: nil, section: "B.2.4.3")
        }
        // Sanity: the last code of the longest length must be within range.
        if let lastLength = (1...maxLength).reversed().first(where: { bitsPerLength[$0 - 1] > 0 }) {
            let lastCode = (firstCode[lastLength] ?? 0) + bitsPerLength[lastLength - 1] - 1
            guard lastCode < (1 << lastLength) else {
                throw JPEGError(rule: "the Huffman code overflows \(lastLength) bits",
                                offset: nil, section: "B.2.4.3")
            }
        }
    }

    /// Decode one symbol, reading bits MSB first. Throws `JPEGError` when the
    /// bits do not match any code (an invalid code; T.81, B.2.4.3) or the input
    /// ends. `reader` is advanced past the code's bits.
    public mutating func decode(reader: inout BitReader) throws -> Int {
        var code = 0
        for length in 1...maxLength {
            let bit = try reader.readBit()
            code = (code << 1) | bit
            if firstCode[length] >= 0 && code - firstCode[length] < symbolIndex[length].count {
                let index = code - firstCode[length]
                return symbols[symbolIndex[length][index]]
            }
        }
        throw JPEGError(rule: "the bits do not match any Huffman code",
                        offset: reader.offset, section: "B.2.4.3")
    }
}

/// Extend a value of `n` bits to a signed coefficient (T.81, B.2.3.1, the
/// "EXTEND" procedure): for a category of `n` bits (n >= 1), the received
/// value `v` maps to `v + 1 - 2^n` when `v < 2^(n-1)` (a negative coefficient)
/// and to `v` otherwise (a positive coefficient). For n = 1 the values are -1
/// and 1; for n = 2 they are -2, -1, 2, 3 ... wait, the rule gives v=0 → -3,
/// v=1 → -2, v=2 → 2, v=3 → 3 for n=2? No: 2^(n-1) = 2, so v < 2 → negative
/// (v=0 → 0+1-4 = -3, v=1 → 1+1-4 = -2), v >= 2 → positive (v=2 → 2, v=3 → 3).
/// A magnitude-2 coefficient has category 2 and values -2 or 2; the rule gives
/// -2 (v=1) and 2 (v=2), with -3 and 3 unused for category 2. The standard's
/// table (F.1) lists exactly these.
public func extendValue(_ value: Int, bits n: Int) -> Int {
    guard n > 0 else { return value }
    let half = 1 << (n - 1)
    if value < half {
        return value + 1 - (1 << n)
    }
    return value
}

/// The magnitude of a DC or AC coefficient's extension, with its sign
/// (T.81, B.2.3.1): the received value's magnitude bits are extended, and the
/// sign is positive when the extended value is >= 0 and negative otherwise.
public func coefficientMagnitude(_ value: Int, bits n: Int) -> Int {
    let extended = extendValue(value, bits: n)
    if extended < 0 {
        return -extended
    }
    return extended
}