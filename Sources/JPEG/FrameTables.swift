/// The JPEG frame header (SOF) and the tables (DQT, DHT) — M1.
///
/// The Start Of Frame marker (T.81, B.2.2) declares the image's geometry, its
/// components, and each component's sampling factors and quantization table.
/// The Define Quantization Table marker (B.2.4.1) and the Define Huffman Table
/// marker (B.2.4.2) carry the tables the entropy decoder uses. This file parses
/// those segments into structured values.
///
/// The specification's text is under the ITU-T terms and is never copied here;
/// the rules are written in this library's own words and cited by section.

import Foundation

/// One component of a frame (T.81, B.2.2): its identifier, its sampling
/// factors, and its quantization table selector.
public struct FrameComponent: Sendable, Hashable {
    /// The component identifier (1...4, or 1...3 for YCbCr; T.81, B.2.2).
    public let id: UInt8
    /// The horizontal sampling factor (1...4; T.81, B.2.2).
    public let horizontalSampling: UInt8
    /// The vertical sampling factor (1...4; T.81, B.2.2).
    public let verticalSampling: UInt8
    /// The quantization table selector (0...3; T.81, B.2.2).
    public let quantizationTableId: UInt8

    public init(id: UInt8, horizontalSampling: UInt8, verticalSampling: UInt8,
                quantizationTableId: UInt8) {
        self.id = id
        self.horizontalSampling = horizontalSampling
        self.verticalSampling = verticalSampling
        self.quantizationTableId = quantizationTableId
    }
}

/// A frame header (SOF segment, T.81, B.2.2): the image's geometry, its
/// precision, and its components.
public struct FrameHeader: Sendable, Hashable {
    /// The SOF marker code (0xC0...0xCF, minus 0xC4 and 0xCC which are
    /// DHT/JPGA; T.81, Table B.1).
    public let markerCode: UInt8
    /// The sample precision in bits (8 or 12; T.81, B.2.2).
    public let precision: UInt8
    /// The image's height in samples.
    public let height: Int
    /// The image's width in samples.
    public let width: Int
    /// The components, in the order the segment lists them.
    public let components: [FrameComponent]

    public init(markerCode: UInt8, precision: UInt8, height: Int, width: Int,
                components: [FrameComponent]) {
        self.markerCode = markerCode
        self.precision = precision
        self.height = height
        self.width = width
        self.components = components
    }

    /// The number of components (T.81, B.2.2: 1, 3, or 4).
    public var componentCount: Int { components.count }

    /// True when the frame is progressive (the SOF2 marker, 0xC2; T.81, B.2.4).
    public var isProgressive: Bool { markerCode == 0xC2 }

    /// True when the frame is lossless (the SOF3 marker, 0xC3; T.81, B.2.4).
    public var isLossless: Bool { markerCode == 0xC3 }

    /// True when the frame is differential/extended sequential (the SOF5...SOF7,
    /// 0xC5...0xC7, or SOF9...SOF11, 0xC9...0xCB, or SOF13...SOF15,
    /// 0xCD...0xCF; T.81, B.2.4). The library supports extended sequential
    /// (the 12-bit and arithmetic-coding variants are separate errors).
    public var isExtendedSequential: Bool {
        switch markerCode {
        case 0xC1, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF:
            return true
        default:
            return false
        }
    }
}

/// A quantization table (DQT segment, T.81, B.2.4.1): the table identifier,
/// its precision, and its 64 values in zigzag order.
public struct QuantizationTable: Sendable, Hashable {
    /// The table identifier (0...3; T.81, B.2.4.1).
    public let id: UInt8
    /// The precision: 0 for 8-bit, 1 for 16-bit values (T.81, B.2.4.1).
    public let precision: UInt8
    /// The 64 values in zigzag order (T.81, Table A.1).
    public let values: [Int]

    public init(id: UInt8, precision: UInt8, values: [Int]) {
        self.id = id
        self.precision = precision
        self.values = values
    }
}

/// A Huffman table (DHT segment, T.81, B.2.4.3): the table class, its
/// identifier, the bit lengths of the 1...16-bit codes, and the symbols.
public struct HuffmanTable: Sendable, Hashable {
    /// The table class: 0 for a DC table, 1 for an AC table (T.81, B.2.4.3).
    public let tableClass: UInt8
    /// The table identifier (0...3; T.81, B.2.4.3).
    public let id: UInt8
    /// The number of codes of each bit length, 1...16 bits (T.81, B.2.4.3).
    public let bitsPerLength: [UInt8]
    /// The symbols, in the order the Huffman table is built (T.81, B.2.4.3).
    public let symbols: [UInt8]

    public init(tableClass: UInt8, id: UInt8, bitsPerLength: [UInt8],
                symbols: [UInt8]) {
        self.tableClass = tableClass
        self.id = id
        self.bitsPerLength = bitsPerLength
        self.symbols = symbols
    }

    /// The total number of codes (the sum of bitsPerLength; T.81, B.2.4.3).
    public var codeCount: Int { bitsPerLength.reduce(0) { $0 + Int($1) } }
}

/// Parse a frame header from an SOF segment (T.81, B.2.2). Throws `JPEGError`
/// when the segment is too short, a component count is out of range, a sampling
/// factor is out of range, or a geometry limit is exceeded.
public func parseFrameHeader(_ marker: JPEGMarker, limits: JPEGLimits) throws -> FrameHeader {
    guard let data = marker.data, data.count >= 6 else {
        throw JPEGError(rule: "the SOF segment is too short", offset: marker.offset,
                        section: "B.2.2")
    }
    let precision = data[0]
    let height = (Int(data[1]) << 8) | Int(data[2])
    let width = (Int(data[3]) << 8) | Int(data[4])
    let componentCount = data[5]
    guard data.count >= 6 + componentCount * 3 else {
        throw JPEGError(rule: "the SOF segment is shorter than its component count",
                        offset: marker.offset, section: "B.2.2")
    }
    // Geometry limits (ROADMAP M6).
    guard width >= 1 && width <= limits.maxWidth else {
        throw JPEGError(rule: "width \(width) is out of range", offset: marker.offset,
                        section: "B.2.2")
    }
    guard height >= 1 && height <= limits.maxHeight else {
        throw JPEGError(rule: "height \(height) is out of range", offset: marker.offset,
                        section: "B.2.2")
    }
    guard componentCount >= 1 && componentCount <= 4 else {
        throw JPEGError(rule: "component count \(componentCount) is out of range",
                        offset: marker.offset, section: "B.2.2")
    }
    var components: [FrameComponent] = []
    for i in 0..<Int(componentCount) {
        let base = 6 + i * 3
        let id = data[base]
        let sampling = data[base + 1]
        let h = sampling >> 4
        let v = sampling & 0x0F
        guard h >= 1 && h <= 4 && v >= 1 && v <= 4 else {
            throw JPEGError(rule: "component \(id) sampling factor \(h)x\(v) is out of range",
                            offset: marker.offset, section: "B.2.2")
        }
        let qt = data[base + 2]
        components.append(FrameComponent(id: id, horizontalSampling: h,
                                         verticalSampling: v, quantizationTableId: qt))
    }
    return FrameHeader(markerCode: marker.code, precision: precision, height: height,
                       width: width, components: components)
}

/// Parse a quantization table from a DQT segment (T.81, B.2.4.1). A segment
/// may carry several tables. Throws `JPEGError` when a table is malformed.
public func parseQuantizationTables(_ marker: JPEGMarker) throws -> [QuantizationTable] {
    guard let data = marker.data else {
        throw JPEGError(rule: "the DQT segment has no data", offset: marker.offset,
                        section: "B.2.4.1")
    }
    var tables: [QuantizationTable] = []
    var i = 0
    while i < data.count {
        guard i + 1 < data.count else {
            throw JPEGError(rule: "the DQT segment ends mid-table", offset: marker.offset,
                            section: "B.2.4.1")
        }
        let pqId = data[i]
        let precision = pqId >> 4
        let id = pqId & 0x0F
        i += 1
        // A quantization table always holds 64 values; precision 1 makes each
        // value 16 bits (two bytes), precision 0 makes it 8 bits (one byte)
        // (T.81, B.2.4.1).
        let valueCount = 64
        let bytesPerValue = precision == 1 ? 2 : 1
        guard i + valueCount * bytesPerValue <= data.count else {
            throw JPEGError(rule: "the DQT segment ends before the table's values",
                            offset: marker.offset, section: "B.2.4.1")
        }
        var values: [Int] = []
        values.reserveCapacity(valueCount)
        for _ in 0..<valueCount {
            let v: Int
            if bytesPerValue == 2 {
                v = (Int(data[i]) << 8) | Int(data[i + 1])
                i += 2
            } else {
                v = Int(data[i])
                i += 1
            }
            values.append(v)
        }
        tables.append(QuantizationTable(id: id, precision: precision, values: values))
    }
    return tables
}

/// Parse a Huffman table from a DHT segment (T.81, B.2.4.3). A segment may
/// carry several tables. Throws `JPEGError` when the bit lengths do not sum to
/// the symbol count, or the symbol count exceeds 256.
public func parseHuffmanTables(_ marker: JPEGMarker) throws -> [HuffmanTable] {
    guard let data = marker.data else {
        throw JPEGError(rule: "the DHT segment has no data", offset: marker.offset,
                        section: "B.2.4.3")
    }
    var tables: [HuffmanTable] = []
    var i = 0
    while i < data.count {
        guard i + 1 + 16 <= data.count else {
            throw JPEGError(rule: "the DHT segment ends mid-table", offset: marker.offset,
                            section: "B.2.4.3")
        }
        let tcId = data[i]
        let tableClass = tcId >> 4
        let id = tcId & 0x0F
        i += 1
        var bitsPerLength = [UInt8](repeating: 0, count: 16)
        var codeCount = 0
        for j in 0..<16 {
            bitsPerLength[j] = data[i + j]
            codeCount += Int(data[i + j])
        }
        i += 16
        guard codeCount <= 256 else {
            throw JPEGError(rule: "Huffman table has \(codeCount) codes, more than 256",
                            offset: marker.offset, section: "B.2.4.3")
        }
        guard i + codeCount <= data.count else {
            throw JPEGError(rule: "the DHT segment ends before the table's symbols",
                            offset: marker.offset, section: "B.2.4.3")
        }
        let symbols = Array(data[i..<(i + codeCount)])
        i += codeCount
        tables.append(HuffmanTable(tableClass: tableClass, id: id,
                                   bitsPerLength: bitsPerLength, symbols: symbols))
    }
    return tables
}