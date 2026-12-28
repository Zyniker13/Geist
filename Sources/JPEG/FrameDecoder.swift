/// The JPEG frame decoder — M1: the marker parser, the tables, and the scan
/// decoder tied together, producing the quantized coefficient blocks a frame's
/// scans call for (T.81, B.2, B.3).
///
/// This is the entropy-decoding half of the decoder: it reads the file's
/// markers, collects the quantization and Huffman tables, parses each scan's
/// header, and decodes the scan's entropy-coded segment into quantized
/// coefficient blocks. The dequantization, the IDCT, the upsampling, and the
/// color conversion are M2; this file stops at the quantized coefficients.
///
/// The specification's text is under the ITU-T terms and is never copied here;
/// the rules are written in this library's own words and cited by section.

import Foundation

/// The quantized coefficients of a whole frame: one block per component per
/// MCU, in the frame's component order, each block 64 values in zigzag order.
public struct FrameCoefficients: Sendable {
    /// The frame header the coefficients belong to.
    public let header: FrameHeader
    /// The quantization tables the frame's components reference, by id.
    public let quantizationTables: [UInt8: QuantizationTable]
    /// The decoded blocks, in the order the scans produce them: for each
    /// component, `blocksPerComponent` blocks of 64 values.
    public let blocks: [[CoefficientBlock]]
    /// The number of blocks per component (the frame's geometry divided by the
    /// component's sampling, rounded up; T.81, B.2.2).
    public let blocksPerComponent: [Int]

    public init(header: FrameHeader, quantizationTables: [UInt8: QuantizationTable],
                blocks: [[CoefficientBlock]], blocksPerComponent: [Int]) {
        self.header = header
        self.quantizationTables = quantizationTables
        self.blocks = blocks
        self.blocksPerComponent = blocksPerComponent
    }
}

/// Decode a JPEG file's entropy-coded data into the frame's quantized
/// coefficient blocks (T.81, B.2, B.3). Throws `JPEGError` for malformed input.
public func decodeEntropyCodedData(_ bytes: [UInt8],
                                   limits: JPEGLimits = .default) throws -> FrameCoefficients {
    var parser = MarkerParser(bytes, limits: limits)
    var header: FrameHeader? = nil
    var restartInterval = 0
    var quantizationTables: [UInt8: QuantizationTable] = [:]
    var huffmanTables: [UInt8: HuffmanTable] = [:]  // key: (class << 4) | id
    var scans: [(startOffset: Int, marker: JPEGMarker, tables: [UInt8: HuffmanTable])] = []
    var markerCount = 0

    // Walk the markers, collecting the frame header, the tables, and the scan
    // starts (§B.1, §B.2).
    while let marker = try parser.nextMarker() {
        markerCount += 1
        guard markerCount <= limits.maxMarkers else {
            throw JPEGError(rule: "marker count exceeds the limit", offset: marker.offset,
                            section: "B.1")
        }
        switch marker.code {
        case 0xC0...0xCF where marker.code != 0xC4 && marker.code != 0xC8 && marker.code != 0xCC:
            // A Start Of Frame marker (§B.2.2): the frame header. The DHT
            // (0xC4), JPG (0xC8), and DAC (0xCC) are not SOF and are handled
            // elsewhere or rejected.
            guard header == nil else {
                throw JPEGError(rule: "the file has more than one frame", offset: marker.offset,
                                section: "B.2.2")
            }
            header = try parseFrameHeader(marker, limits: limits)
        case 0xC4:
            // Define Huffman Table (§B.2.4.3).
            for table in try parseHuffmanTables(marker) {
                huffmanTables[(table.tableClass << 4) | table.id] = table
            }
        case 0xC8, 0xCC:
            // JPG (arithmetic coding) and DAC (define arithmetic coding) are
            // unsupported (§B.2.4.2, §B.2.4.2.2): a clear error.
            throw JPEGError(rule: "arithmetic coding is unsupported", offset: marker.offset,
                            section: "B.2.4.2")
        case 0xDB:
            // Define Quantization Table (§B.2.4.1).
            for table in try parseQuantizationTables(marker) {
                quantizationTables[table.id] = table
            }
        case 0xDD:
            // Define Restart Interval (§B.2.4.1): the number of MCU blocks
            // between restart markers.
            if let data = marker.data, data.count >= 2 {
                restartInterval = (Int(data[0]) << 8) | Int(data[1])
            }
        case 0xDA:
            // Start Of Scan (§B.2.3): the scan's entropy-coded segment follows.
            // The marker parser must not scan past this point into the
            // entropy-coded data (its 0xFF bytes are stuffed, not markers), so
            // the walk stops here and the scan decoder reads the segment.
            // Snapshot the Huffman tables as they are at this scan: a file may
            // redefine a table mid-stream (a DHT between scans), and each scan
            // is decoded with the tables that were in effect when its segment
            // was written, not the latest ones.
            scans.append((parser.position, marker, huffmanTables))
            if !(header?.isProgressive ?? false) {
                // A sequential file has one scan; stop (the entropy decoder
                // reads the segment from here).
                break
            }
            // A progressive file has several scans. After this scan's entropy
            // segment, resume the marker walk to find the next scan. The
            // segment ends at the next marker; the entropy decoder consumes it,
            // so skip past it here by finding the next 0xFF marker.
            parser.position = nextMarkerOffset(after: parser.position, in: bytes)
            continue
        case 0xD9:
            // End Of Image (§B.1.1): stop; the rest is trailing data.
            break
        default:
            break  // other markers (APPn, COM, ...) are ignored here
        }
        if marker.code == 0xDA || marker.code == 0xD9 { break }
    }

    guard let frameHeader = header else {
        throw JPEGError(rule: "the file has no frame header", offset: nil, section: "B.2.2")
    }
    // The geometry limits (§B.2.2).
    guard frameHeader.width * frameHeader.height * frameHeader.componentCount <= limits.maxPixels else {
        throw JPEGError(rule: "the frame's pixel count exceeds the limit", offset: nil,
                        section: "B.2.2")
    }

    // The blocks per component (§B.2.2): the MCU is 8*maxH by 8*maxV pixels,
    // where maxH and maxV are the largest sampling factors across the frame's
    // components. The MCU grid is ceil(width / (8*maxH)) by ceil(height /
    // (8*maxV)); a component sampled HxV contributes H*V blocks per MCU, so
    // its block count is the MCU grid times H*V.
    let maxH = frameHeader.components.map { Int($0.horizontalSampling) }.max() ?? 1
    let maxV = frameHeader.components.map { Int($0.verticalSampling) }.max() ?? 1
    let mcusW = (frameHeader.width + 8 * maxH - 1) / (8 * maxH)
    let mcusH = (frameHeader.height + 8 * maxV - 1) / (8 * maxV)
    var blocksPerComponent: [Int] = []
    for component in frameHeader.components {
        let h = Int(component.horizontalSampling)
        let v = Int(component.verticalSampling)
        // The component's block count is the number of 8x8 blocks in its sample
        // grid: its resolution is its sampling factor over the frame's maximum
        // (the component with the largest factors is full-resolution), so the
        // grid is ceil(width*H/maxH) by ceil(height*V/maxV) samples, and the
        // blocks tile that grid. This matches the sample grid the pixel pipeline
        // builds (DecodePixels.swift); the MCU-grid formula (MCUs * H * V)
        // overcounts the edge blocks of a partial MCU row or column.
        let samplesW = (frameHeader.width * h + maxH - 1) / maxH
        let samplesH = (frameHeader.height * v + maxV - 1) / maxV
        blocksPerComponent.append(((samplesW + 7) / 8) * ((samplesH + 7) / 8))
    }

    // Decode each scan's entropy-coded segment. For a sequential file there is
    // one scan covering the whole frame; the scan decoder decodes MCU by MCU
    // with per-component DC prediction (§B.2.3.1). For a progressive file the
    // scans refine a shared coefficient array (spectral selection and successive
    // approximation, §B.2.3); the progressive decoder refines the coefficients
    // in natural order and the result is converted to zigzag at the end.
    if frameHeader.isProgressive {
        return try decodeProgressiveFrame(bytes: bytes, frameHeader: frameHeader, scans: scans,
                                          quantizationTables: quantizationTables,
                                          restartInterval: restartInterval,
                                          mcusW: mcusW, mcusH: mcusH,
                                          blocksPerComponent: blocksPerComponent,
                                          huffmanTables: huffmanTables, limits: limits)
    }

    var allBlocks: [[CoefficientBlock]] = []
    allBlocks.reserveCapacity(frameHeader.componentCount)

    for scan in scans {
        // The scan header (§B.2.3.1.1): NSs (the number of components the scan
        // covers), then per component Cs (the component id) and Td/Ta (the DC
        // and AC table selectors, one nibble each), then Ss, Se, Ah/Al.
        guard let scanData = scan.marker.data,
              scanData.count >= 1 + scanComponentCount(scan.marker.data) * 2 + 3 else {
            throw JPEGError(rule: "the scan header is too short", offset: scan.marker.offset,
                            section: "B.2.3.1.1")
        }
        let ns = Int(scanData[0])
        // Build the scan's components: each names a frame component (by id) and
        // its DC and AC table selectors (§B.2.3.1.1).
        var scanComponents: [ScanComponent] = []
        for i in 0..<ns {
            let base = 1 + i * 2
            let componentId = scanData[base]
            let selectors = scanData[base + 1]
            let dcId = selectors >> 4
            let acId = selectors & 0x0F
            guard let frameComponent = frameHeader.components.first(where: { $0.id == componentId }) else {
                throw JPEGError(rule: "the scan names component \(componentId), which the frame does not have",
                                offset: scan.marker.offset, section: "B.2.3.1.1")
            }
            let dcTable = try huffmanTable(for: 0, id: dcId, tables: huffmanTables,
                                           offset: scan.marker.offset)
            let acTable = try huffmanTable(for: 1, id: acId, tables: huffmanTables,
                                           offset: scan.marker.offset)
            scanComponents.append(ScanComponent(
                horizontalSampling: Int(frameComponent.horizontalSampling),
                verticalSampling: Int(frameComponent.verticalSampling),
                dcDecoder: try HuffmanDecoder(dcTable),
                acDecoder: try HuffmanDecoder(acTable)))
        }
        var decoder = ScanDecoder(components: scanComponents, restartInterval: restartInterval,
                                  mcuRows: mcusH, mcuColumns: mcusW)
        // The segment starts after the scan header (§B.2.3.1): the scan marker's
        // data IS the scan header, and `parser.position` already points past it.
        // A scan with a restart interval carries restart markers in its stream,
        // which the decoder skips at the boundaries.
        let segment = restartInterval > 0
            ? entropySegmentWithRestarts(bytes: bytes, from: scan.startOffset, limits: limits)
            : entropySegment(bytes: bytes, from: scan.startOffset, limits: limits)
        var reader = BitReader(segment)
        let blocks = try decoder.decode(reader: &reader)
        allBlocks.append(contentsOf: blocks)
    }

    // The blocks are already grouped per component (the scan decoder returns
    // one array per component); for a single scan they are the frame's blocks.
    let grouped = allBlocks

    return FrameCoefficients(header: frameHeader, quantizationTables: quantizationTables,
                             blocks: grouped, blocksPerComponent: blocksPerComponent)
}

/// Decode a progressive frame: run each scan's entropy-coded segment through the
/// progressive decoder, refining a shared natural-order coefficient array, then
/// convert the coefficients to zigzag order for the IDCT. The scans are the
/// frame's SOS segments in order (§B.2.3).
func decodeProgressiveFrame(bytes: [UInt8], frameHeader: FrameHeader,
                            scans: [(startOffset: Int, marker: JPEGMarker, tables: [UInt8: HuffmanTable])],
                            quantizationTables: [UInt8: QuantizationTable],
                            restartInterval: Int, mcusW: Int, mcusH: Int,
                            blocksPerComponent: [Int],
                            huffmanTables: [UInt8: HuffmanTable],
                            limits: JPEGLimits) throws -> FrameCoefficients {
    // The frame's coefficients in natural order: one block per (component,
    // MCU-block), each 64 values. The progressive decoder refines them in place.
    var coefficients: [[Int]] = []
    for count in blocksPerComponent {
        for _ in 0..<count {
            coefficients.append([Int](repeating: 0, count: 64))
        }
    }

    for scan in scans {
        guard let scanData = scan.marker.data,
              scanData.count >= 1 + scanComponentCount(scan.marker.data) * 2 + 3 else {
            throw JPEGError(rule: "the scan header is too short", offset: scan.marker.offset,
                            section: "B.2.3.1.1")
        }
        let ns = Int(scanData[0])
        // The scan's spectral band and successive-approximation point (§B.2.3.1):
        // Ss, Se, then the Ah/Al byte (Ah in the high nibble, Al in the low).
        let ss = Int(scanData[1 + ns * 2])
        let se = Int(scanData[2 + ns * 2])
        let ahAl = Int(scanData[3 + ns * 2])
        let ah = ahAl >> 4
        let al = ahAl & 0x0F
        let kind = ProgressiveScanKind.classify(ss: ss, se: se, ah: ah, al: al)

        // The scan's components (§B.2.3.1.1). The Huffman tables are the ones
        // snapshotted at this scan's position, so a mid-stream DHT redefinition
        // applies only to the scans after it.
        var scanComponents: [ProgressiveScanComponent] = []
        var mcuBlockIndex = 0
        for i in 0..<ns {
            let base = 1 + i * 2
            let componentId = scanData[base]
            let selectors = scanData[base + 1]
            let dcId = selectors >> 4
            let acId = selectors & 0x0F
            guard let frameComponent = frameHeader.components.first(where: { $0.id == componentId }),
                  let componentIndex = frameHeader.components.firstIndex(where: { $0.id == componentId }) else {
                throw JPEGError(rule: "the scan names component \(componentId), which the frame does not have",
                                offset: scan.marker.offset, section: "B.2.3.1.1")
            }
            // A DC scan (Ss == 0) uses only the DC table; an AC scan uses only
            // the AC table (jdphuff.c's start_pass). Looking up the unused
            // table would fail when the file has not defined it yet, so build
            // only the decoder the scan needs and give the unused one a minimal
            // table that is never decoded from.
            let isDCBand = (ss == 0)
            let unused = try HuffmanDecoder(HuffmanTable(tableClass: 0, id: 0,
                                                          bitsPerLength: [1], symbols: [0]))
            let dcDecoder: HuffmanDecoder
            let acDecoder: HuffmanDecoder
            if isDCBand {
                dcDecoder = try HuffmanDecoder(huffmanTable(for: 0, id: dcId, tables: scan.tables,
                                                             offset: scan.marker.offset))
                acDecoder = unused
            } else {
                dcDecoder = unused
                acDecoder = try HuffmanDecoder(huffmanTable(for: 1, id: acId, tables: scan.tables,
                                                             offset: scan.marker.offset))
            }
            _ = acId  // the AC table selector, used above for AC scans
            _ = dcId
            let h = Int(frameComponent.horizontalSampling)
            let v = Int(frameComponent.verticalSampling)
            scanComponents.append(ProgressiveScanComponent(
                horizontalSampling: h, verticalSampling: v,
                dcDecoder: dcDecoder,
                acDecoder: acDecoder,
                componentIndex: componentIndex, mcuIndex: mcuBlockIndex))
            mcuBlockIndex += h * v
        }

        var decoder = ProgressiveScanDecoder(
            kind: kind, ss: ss, se: se, al: al, components: scanComponents,
            restartInterval: restartInterval, mcuRows: mcusH, mcuColumns: mcusW,
            blocksInMCU: scanComponents.reduce(0) { $0 + $1.blocksPerMCU },
            imageWidth: frameHeader.width, imageHeight: frameHeader.height,
            frameComponents: frameHeader.components.map {
                (horizontalSampling: Int($0.horizontalSampling), verticalSampling: Int($0.verticalSampling))
            },
            coefficients: coefficients, blocksPerComponent: blocksPerComponent)
        let segment = restartInterval > 0
            ? entropySegmentWithRestarts(bytes: bytes, from: scan.startOffset, limits: limits)
            : entropySegment(bytes: bytes, from: scan.startOffset, limits: limits)
        var reader = BitReader(segment)
        do {
            coefficients = try decoder.decode(reader: &reader)
        } catch {
            throw error
        }
    }

    // Convert the natural-order coefficients to zigzag order for the IDCT, and
    // regroup per component. The coefficients are indexed by the component's
    // block-raster position (row * gridWidth + col); regroup them into the
    // component's block array in that same raster order, which is the order the
    // pixel pipeline places them.
    var grouped: [[CoefficientBlock]] = []
    var offset = 0
    for count in blocksPerComponent {
        var compBlocks: [[Int]] = []
        for _ in 0..<count {
            let natural = coefficients[offset]
            offset += 1
            // Convert natural order to zigzag: block[zig] = natural[zigzagOrder[zig]].
            var zigzag = [Int](repeating: 0, count: 64)
            for zig in 0..<64 {
                zigzag[zig] = natural[zigzagOrder[zig]]
            }
            compBlocks.append(zigzag)
        }
        grouped.append(compBlocks)
    }

    return FrameCoefficients(header: frameHeader, quantizationTables: quantizationTables,
                             blocks: grouped, blocksPerComponent: blocksPerComponent)
}

/// The number of components a scan names (the scan header's first byte after
/// the marker count; §B.2.3.1.1). For baseline sequential it is the number of
/// components the scan covers, usually all of them.
func scanComponentCount(_ data: [UInt8]?) -> Int {
    guard let data, data.count >= 1 else { return 1 }
    return Int(data[0])
}

/// Look up a Huffman table by class and id, throwing when it is missing
/// (§B.2.4.3).
func huffmanTable(for tableClass: UInt8, id: UInt8,
                  tables: [UInt8: HuffmanTable], offset: Int) throws -> HuffmanTable {
    guard let table = tables[(tableClass << 4) | id] else {
        throw JPEGError(rule: "Huffman table class \(tableClass) id \(id) is missing",
                        offset: offset, section: "B.2.4.3")
    }
    return table
}

/// The offset of the next 0xFF marker byte at or after `start`, skipping stuffed
/// 0xFF00 bytes and fill 0xFF bytes. Used to resume the marker walk after a
/// progressive scan's entropy-coded segment (§B.2.3.1).
func nextMarkerOffset(after start: Int, in bytes: [UInt8]) -> Int {
    var i = start
    while i + 1 < bytes.count {
        if bytes[i] == 0xFF {
            if bytes[i + 1] == 0x00 {
                i += 2  // a stuffed byte, not a marker
                continue
            }
            if bytes[i + 1] == 0xFF {
                i += 1  // fill
                continue
            }
            return i  // a marker
        }
        i += 1
    }
    return bytes.count
}

/// The entropy-coded segment of a scan: the bytes from `start` up to the next
/// marker (a 0xFF not followed by 0x00; §B.2.3.1). The segment's bytes are
/// returned with 0xFF00 byte-stuffing undone (§B.1.1.2, §B.2.3.1).
func entropySegment(bytes: [UInt8], from start: Int, limits: JPEGLimits) -> [UInt8] {
    var segment: [UInt8] = []
    var i = start
    while i + 1 < bytes.count {
        if bytes[i] == 0xFF {
            // A marker candidate: 0xFF followed by 0x00 is a stuffed byte
            // (§B.1.1.2); any other non-zero byte after 0xFF is a marker.
            if bytes[i + 1] == 0x00 {
                segment.append(0xFF)
                i += 2
                continue
            } else if bytes[i + 1] == 0xFF {
                // Fill bytes (§B.1.1): skip.
                i += 1
                continue
            } else {
                // A marker: the segment ends here.
                break
            }
        }
        segment.append(bytes[i])
        i += 1
    }
    return segment
}

/// The entropy-coded segment of a scan that carries restart markers (§B.2.3.1,
/// §B.2.4.1): the bytes from `start` up to the next non-restart marker, with
/// 0xFF00 byte-stuffing undone and restart markers (0xFFD0...0xFFD7) kept as
/// two-byte tokens (0xFF, 0xD0...0xD7) the scan decoder skips at the restart
/// boundaries. A non-restart marker (any 0xFF not followed by 0x00, 0xFF, or
/// 0xD0...0xD7) ends the segment.
func entropySegmentWithRestarts(bytes: [UInt8], from start: Int,
                                limits: JPEGLimits) -> [UInt8] {
    var segment: [UInt8] = []
    var i = start
    while i + 1 < bytes.count {
        if bytes[i] == 0xFF {
            if bytes[i + 1] == 0x00 {
                segment.append(0xFF)
                i += 2
                continue
            } else if bytes[i + 1] == 0xFF {
                i += 1
                continue
            } else if (0xD0...0xD7).contains(bytes[i + 1]) {
                // A restart marker: keep it as a two-byte token.
                segment.append(0xFF)
                segment.append(bytes[i + 1])
                i += 2
                continue
            } else {
                break
            }
        }
        segment.append(bytes[i])
        i += 1
    }
    return segment
}