/// The JPEG progressive scan decoder — M3: the entropy-coded segments of a
/// progressive file decoded into quantized coefficient blocks, with spectral
/// selection and successive approximation (T.81, B.2.3; the reference's
/// jdphuff.c).
///
/// A progressive file stores its coefficients over several scans. Each scan
/// covers a band of coefficients (Ss...Se) of one or more components and codes
/// them either for the first time (a DC-first or AC-first scan) or as a
/// successive-approximation refinement (a DC-refine or AC-refine scan that
/// adds one bit of precision to coefficients a previous scan already started).
/// The decoder keeps the frame's coefficients across scans and refines them in
/// place, matching the reference byte for byte.
///
/// The reference's code is under the IJG license; this is a port written in
/// this library's own words, citing the reference's structure.

import Foundation

/// The natural position of the k-th coefficient in scanning order. The
/// reference's `jpeg_natural_order[k]` (jutils.c): the zigzag order's first 64
/// entries (the natural position each zigzag slot holds), followed by 16 safety
/// entries of 63 so a run that overflows the band indexes a valid position
/// instead of trapping (the reference relies on these).
let jpegNaturalOrder: [Int] = zigzagOrder + [Int](repeating: 63, count: 16)

/// The kind of progressive scan, which decides the MCU decoder (T.81, B.2.3;
/// the reference's jdphuff.c).
enum ProgressiveScanKind {
    /// The first DC scan: Ss == 0, Se == 0, Al >= 0 (the DC coefficient's first
    /// bits, shifted left by Al).
    case dcFirst
    /// The first AC scan: Ss > 0, Al >= 0 (the AC coefficients' first bits).
    case acFirst
    /// A DC refinement scan: Ss == 0, Se == 0, Al < 0 (one more DC bit).
    case dcRefine
    /// An AC refinement scan: Ss > 0, Al < 0 (one more AC bit).
    case acRefine

    /// Classify a scan from its Ss, Se, Ah, and Al (T.81, B.2.3; the
    /// reference's jdphuff.c selects the decoder by Ah: Ah == 0 is a first
    /// scan, Ah != 0 a successive-approximation refinement).
    static func classify(ss: Int, se: Int, ah: Int, al: Int) -> ProgressiveScanKind {
        if ss == 0 {
            return ah == 0 ? .dcFirst : .dcRefine
        } else {
            return ah == 0 ? .acFirst : .acRefine
        }
    }
}

/// One component of a progressive scan: its block membership in the MCU and its
/// DC and AC Huffman decoders.
struct ProgressiveScanComponent {
    var horizontalSampling: Int
    var verticalSampling: Int
    var dcDecoder: HuffmanDecoder
    var acDecoder: HuffmanDecoder
    /// The frame component index this scan component belongs to.
    var componentIndex: Int
    /// The index of this component within the MCU's block list.
    var mcuIndex: Int

    var blocksPerMCU: Int { horizontalSampling * verticalSampling }
}

/// The progressive scan decoder: decodes one scan's entropy-coded segment,
/// refining the frame's coefficients in place. The coefficients are held in
/// NATURAL order (the reference's blocks are natural order; the IDCT de-zigzags
/// from zigzag, so the caller converts at the end).
struct ProgressiveScanDecoder {
    let kind: ProgressiveScanKind
    let ss: Int
    let se: Int
    let al: Int
    var components: [ProgressiveScanComponent]
    let restartInterval: Int
    let mcuRows: Int
    let mcuColumns: Int
    /// The blocks in the MCU, in the MCU's block order: each component's H*V
    /// blocks, the component order, within each MCU.
    let blocksInMCU: Int
    /// The image's width and height in pixels, for the component block grids.
    let imageWidth: Int
    let imageHeight: Int
    /// The frame's components' sampling factors, in frame order. The block grids
    /// are indexed by the component's FRAME index (a scan covers a subset of the
    /// frame's components).
    let frameComponents: [(horizontalSampling: Int, verticalSampling: Int)]
    /// The frame's coefficients, in natural order, one block per (component,
    /// MCU-block), refined in place across scans. Indexed by
    /// `componentIndex * blocksPerComponent + mcuBlockIndex`.
    var coefficients: [[Int]]
    /// Each component's block count, in frame order.
    var blocksPerComponent: [Int] = []

    /// Each component's block-grid width, indexed by the component's FRAME index
    /// (the scan covers a subset of the frame's components, so the grid is built
    /// over all frame components, not just the scan's).
    var componentBlockWidths: [Int] {
        let maxH = frameComponents.map { $0.horizontalSampling }.max() ?? 1
        return frameComponents.map { comp in
            let samplesW = (imageWidth * comp.horizontalSampling + maxH - 1) / maxH
            return (samplesW + 7) / 8
        }
    }

    /// Each component's block-grid height, indexed by the component's FRAME index.
    var componentBlockHeights: [Int] {
        let maxV = frameComponents.map { $0.verticalSampling }.max() ?? 1
        return frameComponents.map { comp in
            let samplesH = (imageHeight * comp.verticalSampling + maxV - 1) / maxV
            return (samplesH + 7) / 8
        }
    }

    /// Decode the scan, refining `coefficients` in place. Returns the updated
    /// coefficients.
    mutating func decode(reader: inout BitReader) throws -> [[Int]] {
        let totalMCUs = mcuRows * mcuColumns
        // Per-component DC predictors and the AC EOB run, reset at restarts.
        var lastDCVal = [Int](repeating: 0, count: components.count)
        var eobRun = 0
        let gridWidths = componentBlockWidths
        let gridHeights = componentBlockHeights
        // Each component's base block offset in the flat coefficient array.
        var bases: [Int] = []
        var running = 0
        for count in blocksPerComponent { bases.append(running); running += count }

        for mcuIndex in 0..<totalMCUs {
            if restartInterval > 0 && mcuIndex > 0 && mcuIndex % restartInterval == 0 {
                try reader.skipRestartMarker()
                lastDCVal = [Int](repeating: 0, count: components.count)
                eobRun = 0
            }
            // The MCU's position in the MCU grid (raster order: row by row).
            let mcuRow = mcuIndex / mcuColumns
            let mcuCol = mcuIndex % mcuColumns
            // The MCU's blocks, in the MCU's block order. A block whose
            // component has no more blocks in its sample grid (the image's edge
            // blocks of a partial MCU) is not coded in the stream; skip it
            // without reading.
            for blkn in 0..<blocksInMCU {
                // Find which component and which block within it.
                var remaining = blkn
                var compIdx = 0
                var blockIdxInComp = 0
                for (ci, comp) in components.enumerated() {
                    if remaining < comp.blocksPerMCU {
                        compIdx = ci
                        blockIdxInComp = remaining
                        break
                    }
                    remaining -= comp.blocksPerMCU
                }
                let comp = components[compIdx]
                // The component's sample grid in blocks: its resolution is its
                // sampling factor over the frame's maximum, so the grid is
                // ceil(width*H/maxH) by ceil(height*V/maxV) samples and the
                // blocks tile it. The MCU's block at (bx, by) within the component
                // lands at the component's block-raster position
                // (mcuCol*h + bx, mcuRow*v + by).
                let h = comp.horizontalSampling
                let v = comp.verticalSampling
                let bx = blockIdxInComp % h
                let by = blockIdxInComp / h
                let blockCol = mcuCol * h + bx
                let blockRow = mcuRow * v + by
                let ci = comp.componentIndex
                precondition(ci < gridWidths.count && ci < gridHeights.count && ci < bases.count,
                             "componentIndex \(ci) out of range (gridWidths.count=\(gridWidths.count))")
                // The edge blocks of a partial MCU ARE coded in the stream (the
                // encoder codes every MCU block); they are decoded and discarded
                // rather than skipped, so the bit reader stays in step. Skipping
                // them would desync the scan.
                let inGrid = blockCol < gridWidths[ci] && blockRow < gridHeights[ci]
                let blockIndex = inGrid
                    ? bases[ci] + blockRow * gridWidths[ci] + blockCol
                    : -1  // a discard target
                precondition(blockIndex >= -1 && blockIndex < coefficients.count,
                             "blockIndex \(blockIndex) out of range (coefficients.count=\(coefficients.count), comp=\(comp.componentIndex), row=\(blockRow), col=\(blockCol), gridW=\(gridWidths[ci]))")
                switch kind {
                case .dcFirst:
                    if inGrid {
                        try decodeDCFirst(reader: &reader, compIdx: compIdx,
                                          lastDCVal: &lastDCVal[compIdx], blockIndex: blockIndex)
                    } else {
                        try decodeDCFirstDiscard(reader: &reader, compIdx: compIdx,
                                                 lastDCVal: &lastDCVal[compIdx])
                    }
                case .acFirst:
                    if inGrid {
                        eobRun = try decodeACFirst(reader: &reader, compIdx: compIdx,
                                                   eobRun: eobRun, blockIndex: blockIndex)
                    } else {
                        eobRun = try decodeACFirstDiscard(reader: &reader, compIdx: compIdx,
                                                          eobRun: eobRun)
                    }
                case .dcRefine:
                    if inGrid {
                        try decodeDCRefine(reader: &reader, al: al, blockIndex: blockIndex)
                    } else {
                        try reader.readBits(1)  // the refinement bit, discarded
                    }
                case .acRefine:
                    if inGrid {
                        eobRun = try decodeACRefine(reader: &reader, compIdx: compIdx,
                                                    eobRun: eobRun, blockIndex: blockIndex)
                    } else {
                        eobRun = try decodeACRefineDiscard(reader: &reader, compIdx: compIdx,
                                                           eobRun: eobRun)
                    }
                }
            }
        }
        return coefficients
    }

    // MARK: - The four MCU decoders (jdphuff.c).

    /// decode_mcu_DC_first: the DC coefficient's first bits, shifted left by Al.
    private mutating func decodeDCFirst(reader: inout BitReader, compIdx: Int,
                                        lastDCVal: inout Int, blockIndex: Int) throws {
        var dc = components[compIdx].dcDecoder
        let s = try dc.decode(reader: &reader)
        components[compIdx].dcDecoder = dc
        var value = 0
        if s != 0 {
            let bits = try reader.readBits(s)
            value = extendValue(bits, bits: s)
        }
        value += lastDCVal
        lastDCVal = value
        coefficients[blockIndex][0] = value << al
    }

    /// decode_mcu_DC_first for an edge block beyond the component's grid: the
    /// block is coded in the stream, so decode it to keep the bit reader in step,
    /// but discard the coefficient. The DC prediction still advances (the
    /// reference's predictor runs over every coded block).
    private mutating func decodeDCFirstDiscard(reader: inout BitReader, compIdx: Int,
                                               lastDCVal: inout Int) throws {
        var dc = components[compIdx].dcDecoder
        let s = try dc.decode(reader: &reader)
        components[compIdx].dcDecoder = dc
        var value = 0
        if s != 0 {
            let bits = try reader.readBits(s)
            value = extendValue(bits, bits: s)
        }
        value += lastDCVal
        lastDCVal = value
    }

    /// decode_mcu_AC_first: the AC coefficients' first bits in the band Ss...Se.
    private mutating func decodeACFirst(reader: inout BitReader, compIdx: Int,
                                        eobRun: Int, blockIndex: Int) throws -> Int {
        var eobRun = eobRun
        if eobRun > 0 {
            eobRun -= 1
            return eobRun
        }
        var ac = components[compIdx].acDecoder
        var k = ss
        while k <= se {
            let rs = try ac.decode(reader: &reader)
            let r = rs >> 4
            let s = rs & 15
            if s != 0 {
                k += r
                let bits = try reader.readBits(s)
                let value = extendValue(bits, bits: s)
                coefficients[blockIndex][jpegNaturalOrder[k]] = value << al
            } else {
                if r == 15 {
                    k += 15  // ZRL: skip 15 zeroes, then the loop's k += 1
                    k += 1
                    continue
                } else {
                    eobRun = 1 << r
                    if r != 0 {
                        let bits = try reader.readBits(r)
                        eobRun += bits
                    }
                    eobRun -= 1
                    break
                }
            }
            k += 1
        }
        components[compIdx].acDecoder = ac
        return eobRun
    }

    /// decode_mcu_AC_first for an edge block beyond the component's grid: decode
    /// to keep the bit reader in step, discard the coefficients.
    private mutating func decodeACFirstDiscard(reader: inout BitReader, compIdx: Int,
                                               eobRun: Int) throws -> Int {
        var eobRun = eobRun
        if eobRun > 0 {
            eobRun -= 1
            return eobRun
        }
        var ac = components[compIdx].acDecoder
        var k = ss
        while k <= se {
            let rs = try ac.decode(reader: &reader)
            let r = rs >> 4
            let s = rs & 15
            if s != 0 {
                k += r
                _ = try reader.readBits(s)
            } else {
                if r == 15 {
                    k += 16
                    continue
                } else {
                    eobRun = 1 << r
                    if r != 0 {
                        let bits = try reader.readBits(r)
                        eobRun += bits
                    }
                    eobRun -= 1
                    break
                }
            }
            k += 1
        }
        components[compIdx].acDecoder = ac
        return eobRun
    }

    /// decode_mcu_DC_refine: add one bit to the DC coefficient.
    private mutating func decodeDCRefine(reader: inout BitReader, al: Int, blockIndex: Int) throws {
        let p1 = 1 << al
        let bit = try reader.readBits(1)
        if bit != 0 {
            coefficients[blockIndex][0] |= p1
        }
    }

    /// decode_mcu_AC_refine: add one bit to the AC coefficients in the band,
    /// making newly-nonzero coefficients where the scan says so. The reference
    /// (jdphuff.c) decodes an (run, size) symbol, then walks the band appending
    /// correction bits to the already-nonzero coefficients and decrementing the
    /// run over the still-zero ones, until it reaches the target zero
    /// coefficient where it places the newly-nonzero coefficient.
    private mutating func decodeACRefine(reader: inout BitReader, compIdx: Int,
                                         eobRun: Int, blockIndex: Int) throws -> Int {
        var eobRun = eobRun
        let p1 = 1 << al
        let m1 = -(1 << al)
        var ac = components[compIdx].acDecoder
        var k = ss

        if eobRun == 0 {
            while k <= se {
                let rs = try ac.decode(reader: &reader)
                var r = rs >> 4
                var s = rs & 15
                if s != 0 {
                    // A newly-nonzero coefficient: one bit gives its sign.
                    let bit = try reader.readBits(1)
                    s = bit != 0 ? p1 : m1
                } else {
                    if r != 15 {
                        // EOB: the rest of the block is handled by the EOB run.
                        eobRun = 1 << r
                        if r != 0 {
                            let bits = try reader.readBits(r)
                            eobRun += bits
                        }
                        break
                    }
                    // ZRL: s == 0, the run skips 15 zeroes (handled below).
                }
                // Advance over already-nonzero and still-zero coefficients,
                // appending correction bits to the nonzero ones, until the run
                // reaches its target zero coefficient.
                while true {
                    guard k < jpegNaturalOrder.count else { break }
                    let pos = jpegNaturalOrder[k]
                    if coefficients[blockIndex][pos] != 0 {
                        let bit = try reader.readBits(1)
                        if bit != 0 && (coefficients[blockIndex][pos] & p1) == 0 {
                            if coefficients[blockIndex][pos] >= 0 {
                                coefficients[blockIndex][pos] += p1
                            } else {
                                coefficients[blockIndex][pos] += m1
                            }
                        }
                    } else {
                        r -= 1
                        if r < 0 { break }  // reached the target zero coefficient
                    }
                    k += 1
                    if k > se { break }
                }
                if s != 0 {
                    // Place the newly-nonzero coefficient at the target.
                    coefficients[blockIndex][jpegNaturalOrder[k]] = s
                }
                k += 1
            }
        }

        if eobRun > 0 {
            // Scan the remaining positions after the end-of-band, appending a
            // correction bit to each already-nonzero coefficient.
            while k <= se {
                let pos = jpegNaturalOrder[k]
                if coefficients[blockIndex][pos] != 0 {
                    let bit = try reader.readBits(1)
                    if bit != 0 && (coefficients[blockIndex][pos] & p1) == 0 {
                        if coefficients[blockIndex][pos] >= 0 {
                            coefficients[blockIndex][pos] += p1
                        } else {
                            coefficients[blockIndex][pos] += m1
                        }
                    }
                }
                k += 1
            }
            eobRun -= 1
        }
        components[compIdx].acDecoder = ac
        return eobRun
    }

    /// decode_mcu_AC_refine for an edge block beyond the component's grid: the
    /// block is coded in the stream, so decode it to keep the bit reader in step,
    /// but discard the coefficients. The refinement walk reads the same bits; the
    /// "already nonzero" tests see a zero block, so every position in the band is
    /// a still-zero one and the run decrements over it — which matches the stream,
    /// because the encoder coded this block's refinement against its own (discarded)
    /// coefficients. To stay in step without the block's state, walk the band the
    /// same way the in-grid version does but treat every coefficient as nonzero-free:
    /// the correction bits are read and discarded, and newly-nonzero placements are
    /// dropped.
    private mutating func decodeACRefineDiscard(reader: inout BitReader, compIdx: Int,
                                                eobRun: Int) throws -> Int {
        var eobRun = eobRun
        var ac = components[compIdx].acDecoder
        var k = ss

        if eobRun == 0 {
            while k <= se {
                let rs = try ac.decode(reader: &reader)
                var r = rs >> 4
                let s = rs & 15
                if s != 0 {
                    // A newly-nonzero coefficient: one bit gives its sign.
                    _ = try reader.readBits(1)
                } else {
                    if r != 15 {
                        eobRun = 1 << r
                        if r != 0 {
                            let bits = try reader.readBits(r)
                            eobRun += bits
                        }
                        break
                    }
                }
                // Walk the band: the discarded block has no state, so every
                // position reads a correction bit (the encoder wrote one per
                // position in the band for this block) and the run decrements
                // over the still-zero positions until the target.
                while true {
                    guard k < jpegNaturalOrder.count else { break }
                    _ = try reader.readBits(1)  // the correction bit, discarded
                    r -= 1
                    if r < 0 { break }
                    k += 1
                    if k > se { break }
                }
                k += 1
            }
        }

        if eobRun > 0 {
            while k <= se {
                _ = try reader.readBits(1)  // the correction bit, discarded
                k += 1
            }
            eobRun -= 1
        }
        components[compIdx].acDecoder = ac
        return eobRun
    }
}