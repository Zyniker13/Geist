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

    /// The frame's coefficients, in natural order, one block per (component,
    /// MCU-block), refined in place across scans. Indexed by
    /// `componentIndex * blocksPerComponent + mcuBlockIndex`.
    var coefficients: [[Int]]

    /// Decode the scan, refining `coefficients` in place. Returns the updated
    /// coefficients.
    mutating func decode(reader: inout BitReader) throws -> [[Int]] {
        let totalMCUs = mcuRows * mcuColumns
        // Per-component DC predictors and the AC EOB run, reset at restarts.
        var lastDCVal = [Int](repeating: 0, count: components.count)
        var eobRun = 0
        var mcuIndex = 0
        // The within-component block counter per component: the component's
        // blocks are laid out in MCU order, so the block at MCU m within-MCU
        // index b is at base[componentIndex] + m * (h*v) + b.
        var compBlockCount = [Int](repeating: 0, count: components.count)

        for _ in 0..<totalMCUs {
            if restartInterval > 0 && mcuIndex > 0 && mcuIndex % restartInterval == 0 {
                try reader.skipRestartMarker()
                lastDCVal = [Int](repeating: 0, count: components.count)
                eobRun = 0
            }
            // The MCU's blocks, in the MCU's block order.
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
                // The coefficient block index in the flat array: the component's
                // base plus its within-component block counter (which advances
                // by the component's blocks-per-MCU each MCU).
                let blockIndex = blockIndexForComponent(
                    comp.componentIndex, compBlockCount[compIdx])
                compBlockCount[compIdx] += 1
                switch kind {
                case .dcFirst:
                    try decodeDCFirst(reader: &reader, compIdx: compIdx,
                                      lastDCVal: &lastDCVal[compIdx], blockIndex: blockIndex)
                case .acFirst:
                    eobRun = try decodeACFirst(reader: &reader, compIdx: compIdx,
                                               eobRun: eobRun, blockIndex: blockIndex)
                case .dcRefine:
                    try decodeDCRefine(reader: &reader, al: al, blockIndex: blockIndex)
                case .acRefine:
                    eobRun = try decodeACRefine(reader: &reader, compIdx: compIdx,
                                                eobRun: eobRun, blockIndex: blockIndex)
                }
            }
            mcuIndex += 1
        }
        return coefficients
    }

    /// The flat block index for a component's blockIdxInComp-th block. The
    /// blocks are grouped per component in the frame's component order; each
    /// component has its own block count, so the offset is the sum of the
    /// preceding components' counts.
    func blockIndexForComponent(_ componentIndex: Int, _ blockIdxInComp: Int) -> Int {
        var offset = 0
        for i in 0..<componentIndex { offset += blocksPerComponent[i] }
        return offset + blockIdxInComp
    }

    var blocksPerComponent: [Int] = []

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
                    k += 15  // ZRL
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
}