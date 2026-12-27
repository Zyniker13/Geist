/// The JPEG scan decoder — M1: the entropy-coded segment of a scan decoded
/// into quantized coefficient blocks, with DC prediction and restart intervals
/// (T.81, B.2.3).
///
/// A scan's entropy-coded segment carries, for each minimum coded unit (MCU),
/// the blocks of each component the scan covers, in the component order (T.81,
/// B.2.3.1). For each block, a DC coefficient (the difference from the previous
/// block's DC of the SAME component, predicted) and then AC coefficients until
/// the end-of-block (EOB) symbol. Each component keeps its own DC predictor,
/// reset to 0 at each restart marker (T.81, B.2.3.1). The AC coefficients are
/// coded as (run, size) pairs, where run is the number of zero coefficients
/// before the non-zero one and size is its magnitude category (T.81, B.2.3.1).
///
/// The specification's text is under the ITU-T terms and is never copied here;
/// the rules are written in this library's own words and cited by section.

import Foundation

/// One block's quantized coefficients, in zigzag order (T.81, Table A.1):
/// 64 values, the first the DC and the rest the AC coefficients.
public typealias CoefficientBlock = [Int]

/// The zigzag order (T.81, Table A.1 / Figure A.2): the order the coefficients
/// are stored in, from the DC (index 0) through the AC coefficients.
public let zigzagOrder: [Int] = [
    0,  1,  8, 16,  9,  2,  3, 10,
    17, 24, 32, 25, 18, 11,  4,  5,
    12, 19, 26, 33, 40, 48, 41, 34,
    27, 20, 13,  6,  7, 14, 21, 28,
    35, 42, 49, 56, 57, 50, 43, 36,
    29, 22, 15, 23, 30, 37, 44, 51,
    58, 59, 52, 45, 38, 31, 39, 46,
    53, 60, 61, 54, 47, 55, 62, 63,
]

/// One component's contribution to an MCU: its sampling factors and its DC
/// and AC Huffman decoders.
public struct ScanComponent: Sendable {
    /// The horizontal sampling factor (1...4; T.81, B.2.2).
    public let horizontalSampling: Int
    /// The vertical sampling factor (1...4; T.81, B.2.2).
    public let verticalSampling: Int
    /// The DC Huffman decoder for this component.
    public var dcDecoder: HuffmanDecoder
    /// The AC Huffman decoder for this component.
    public var acDecoder: HuffmanDecoder

    public init(horizontalSampling: Int, verticalSampling: Int,
                dcDecoder: HuffmanDecoder, acDecoder: HuffmanDecoder) {
        self.horizontalSampling = horizontalSampling
        self.verticalSampling = verticalSampling
        self.dcDecoder = dcDecoder
        self.acDecoder = acDecoder
    }

    /// The number of blocks this component contributes per MCU (H*V; T.81,
    /// B.2.3.1).
    public var blocksPerMCU: Int { horizontalSampling * verticalSampling }
}

/// The scan decoder: decodes a scan's entropy-coded segment into quantized
/// coefficient blocks, MCU by MCU, with per-component DC prediction and restart
/// intervals (T.81, B.2.3).
public struct ScanDecoder {
    /// The components the scan covers, in the scan's component order.
    let components: [ScanComponent]
    /// The restart interval in MCU rows (0 when the scan has no restart
    /// markers; T.81, B.2.3.1).
    let restartInterval: Int
    /// The number of MCU rows in the scan.
    let mcuRows: Int
    /// The number of MCU columns in the scan.
    let mcuColumns: Int

    public init(components: [ScanComponent], restartInterval: Int,
                mcuRows: Int, mcuColumns: Int) {
        self.components = components
        self.restartInterval = restartInterval
        self.mcuRows = mcuRows
        self.mcuColumns = mcuColumns
    }

    /// Decode the entropy-coded segment into the scan's blocks, grouped per
    /// component (one array of blocks per component, in raster order). Throws
    /// `JPEGError` when the segment ends mid-block or a code is invalid.
    public mutating func decode(reader: inout BitReader) throws -> [[CoefficientBlock]] {
        var mcus = components.map { _ -> [CoefficientBlock] in [] }
        // Each component's DC predictor, reset to 0 at each restart marker
        // (T.81, B.2.3.1).
        var dcPredictors = [Int](repeating: 0, count: components.count)
        var mutableComponents = components
        var mcuIndex = 0
        let totalMCUs = mcuRows * mcuColumns

        for _ in 0..<totalMCUs {
            // A restart marker appears after every restartInterval MCUs
            // (§B.2.3.1, §B.2.4.1): the decoder skips its two-byte token and
            // resets each component's DC predictor.
            if restartInterval > 0 && mcuIndex > 0 && mcuIndex % restartInterval == 0 {
                try reader.skipRestartMarker()
                dcPredictors = [Int](repeating: 0, count: components.count)
            }
            // Each MCU contributes each component's H*V blocks, in the
            // component order (§B.2.3.1).
            for (cIndex, _) in components.enumerated() {
                let comp = mutableComponents[cIndex]
                let h = comp.horizontalSampling
                let v = comp.verticalSampling
                // The component's H*V blocks within the MCU, in raster order
                // within the H-by-V group (§B.2.3.1).
                for by in 0..<v {
                    for bx in 0..<h {
                        var block = CoefficientBlock(repeating: 0, count: 64)
                        // The DC coefficient: the difference from this
                        // component's prediction (§B.2.3.1).
                        var compDC = mutableComponents[cIndex].dcDecoder
                        let dcCategory = try compDC.decode(reader: &reader)
                        mutableComponents[cIndex].dcDecoder = compDC
                        if dcCategory != 0 {
                            let bits = try reader.readBits(dcCategory)
                            let difference = extendValue(bits, bits: dcCategory)
                            dcPredictors[cIndex] += difference
                        }
                        block[0] = dcPredictors[cIndex]
                        // The AC coefficients: (run, size) pairs until EOB.
                        // `position` is the zigzag index of the next slot; the
                        // block is stored in zigzag order, so the coefficient
                        // goes at block[position].
                        var position = 1
                        var ac = comp.acDecoder
                        while position < 64 {
                            let rs = try ac.decode(reader: &reader)
                            let runBits = rs >> 4
                            let sizeBits = rs & 0x0F
                            if sizeBits == 0 {
                                if runBits == 0 { break }  // EOB
                                position += 16  // ZRL
                                continue
                            }
                            position += runBits
                            guard position < 64 else {
                                throw JPEGError(rule: "the AC coefficient's run overflows the block",
                                                offset: reader.offset, section: "B.2.3.1")
                            }
                            let bits = try reader.readBits(sizeBits)
                            let value = extendValue(bits, bits: sizeBits)
                            block[position] = value
                            position += 1
                        }
                        mutableComponents[cIndex].acDecoder = ac
                        mcus[cIndex].append(block)
                        _ = by
                        _ = bx
                    }
                }
            }
            mcuIndex += 1
        }
        return mcus
    }
}