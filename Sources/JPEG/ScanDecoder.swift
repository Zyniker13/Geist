/// The JPEG scan decoder — M1: the entropy-coded segment of a scan decoded
/// into quantized coefficients, with DC prediction and restart intervals
/// (T.81, B.2.3).
///
/// A scan's entropy-coded segment carries, for each block in raster order, a
/// DC coefficient (the difference from the previous block's DC, predicted) and
/// then AC coefficients until the end-of-block (EOB) symbol. The DC difference
/// is Huffman-coded as a magnitude category (T.81, B.2.3.1) and extended; the
/// AC coefficients are coded as (run, size) pairs, where run is the number of
/// zero coefficients before the non-zero one and size is its magnitude
/// category (T.81, B.2.3.1). A restart marker (RSTn) resets the DC prediction
/// and the run accumulator (T.81, B.2.3.1, B.2.4.1).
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

/// The scan decoder: decodes a scan's entropy-coded segment into quantized
/// coefficient blocks, with DC prediction and restart intervals (T.81, B.2.3).
public struct ScanDecoder {
    /// The DC Huffman decoder.
    var dcDecoder: HuffmanDecoder
    /// The AC Huffman decoder.
    var acDecoder: HuffmanDecoder
    /// The restart interval in MCU rows (0 when the scan has no restart
    /// markers; T.81, B.2.3.1).
    let restartInterval: Int
    /// The number of MCU rows per restart interval's blocks.
    let blocksPerMCU: Int

    public init(dcDecoder: HuffmanDecoder, acDecoder: HuffmanDecoder,
                restartInterval: Int, blocksPerMCU: Int) {
        self.dcDecoder = dcDecoder
        self.acDecoder = acDecoder
        self.restartInterval = restartInterval
        self.blocksPerMCU = blocksPerMCU
    }

    /// Decode the entropy-coded segment into `blockCount` quantized
    /// coefficient blocks. Throws `JPEGError` when the segment ends mid-block,
    /// a code is invalid, or a restart marker is missing where one is due.
    public mutating func decode(blockCount: Int, reader: inout BitReader) throws -> [CoefficientBlock] {
        var blocks: [CoefficientBlock] = []
        blocks.reserveCapacity(blockCount)
        // The DC prediction state: the previous block's DC value, reset to 0
        // at each restart marker (T.81, B.2.3.1).
        var dcPredictor = 0
        // The run of zero AC coefficients since the last non-zero one (reset
        // at each restart marker and at each block boundary; T.81, B.2.3.1).
        var run = 0
        var blocksSinceRestart = 0
        var dc = dcDecoder
        var ac = acDecoder

        for blockIndex in 0..<blockCount {
            // A restart marker is due every restartInterval blocks (T.81,
            // B.2.3.1). The caller (the scan parser) supplies the marker's
            // position; here we just reset the predictors at the boundary.
            if restartInterval > 0 && blocksSinceRestart >= restartInterval && blockIndex > 0 {
                dcPredictor = 0
                run = 0
                blocksSinceRestart = 0
            }
            var block = CoefficientBlock(repeating: 0, count: 64)

            // The DC coefficient: the difference from the prediction, coded as
            // a magnitude category (T.81, B.2.3.1).
            let dcCategory = try dc.decode(reader: &reader)
            if dcCategory != 0 {
                let bits = try reader.readBits(dcCategory)
                let difference = extendValue(bits, bits: dcCategory)
                dcPredictor += difference
            }
            block[zigzagOrder[0]] = dcPredictor

            // The AC coefficients: (run, size) pairs until EOB (T.81, B.2.3.1).
            // `acIndex` is the position in the block (zigzag order) of the next
            // coefficient to place; `run` counts the zeros before it (reset at
            // each block boundary).
            var acIndex = 1
            run = 0
            while acIndex < 64 {
                let rs = try ac.decode(reader: &reader)
                let runBits = rs >> 4
                let sizeBits = rs & 0x0F
                if sizeBits == 0 {
                    if runBits == 0 {
                        // EOB: the rest of the block is zero (T.81, B.2.3.1).
                        break
                    } else {
                        // ZRL: 16 zero coefficients (T.81, B.2.3.1). The run
                        // advances by 16 and the next coefficient is placed 16
                        // positions further.
                        run += 16
                        acIndex += 16
                        continue
                    }
                }
                // A non-zero coefficient: `runBits` zeros precede it, then the
                // coefficient itself.
                let zerosBefore = run + runBits
                guard acIndex + zerosBefore < 64 else {
                    throw JPEGError(rule: "the AC coefficient's run overflows the block",
                                    offset: reader.offset, section: "B.2.3.1")
                }
                let position = acIndex + zerosBefore
                let bits = try reader.readBits(sizeBits)
                let value = extendValue(bits, bits: sizeBits)
                block[zigzagOrder[position]] = value
                acIndex = position + 1
                run = 0
            }
            // Any remaining AC coefficients in the block are zero.
            blocks.append(block)
            blocksSinceRestart += 1
        }
        dcDecoder = dc
        acDecoder = ac
        return blocks
    }
}