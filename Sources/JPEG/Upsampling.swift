/// The JPEG fancy (triangle-filter) upsampling (M2): ported from the reference's
/// jdsample.c, matching `djpeg -dct int` byte for byte (ROADMAP M2).
///
/// The reference upsamples a subsampled component to full resolution with a
/// triangle filter (linear interpolation between component centers), with an
/// ordered-dither bias so that 0.5 rounds up or down at alternate pixels rather
/// than always up. The three common cases are ported here:
///
/// - h2v1 (4:2:2): 2:1 horizontal, 1:1 vertical. Each output pair interpolates
///   between two input samples: the first of a pair is (3*nearer + further + 1)
///   >> 2, the second (3*nearer + further + 2) >> 2, so 0.5 alternates.
/// - h1v2 (4:4:0): 1:1 horizontal, 2:1 vertical. Each output row interpolates
///   vertically between the nearest and next-nearest input row.
/// - h2v2 (4:2:0): 2:1 horizontal and 2:1 vertical. A 2D triangle filter
///   (9/16, 3/16, 3/16, 1/16) with the bias (... + 8) >> 4 and (... + 7) >> 4
///   alternating.
///
/// The reference's code is under the IJG license; this is a port written in this
/// library's own words.

import Foundation

/// A JPEG sample type: 8-bit (UInt8) or 12-bit (UInt16). The upsampling filters
/// compute in Int and convert to the sample type, so they are generic over this.
public protocol JPEGSample: BinaryInteger {}
extension UInt8: JPEGSample {}
extension UInt16: JPEGSample {}

/// Upsample one component's samples from (fromW, fromH) to (toW, toH) with the
/// reference's triangle filter, matching jdsample.c's h2v1_fancy_upsample,
/// h1v2_fancy_upsample, and h2v2_fancy_upsample. The horizontal and vertical
/// upsampling factors come from the component's sampling factors over the
/// frame's maximum (not from the size ratio, which is not an integer when the
/// image dimensions are not multiples of the MCU).
public func upsampleFancy<S: JPEGSample>(_ grid: [[S]], fromW: Int, fromH: Int,
                          toW: Int, toH: Int, hFactor: Int, vFactor: Int) -> [[S]] {
    switch (hFactor, vFactor) {
    case (2, 1):
        return h2v1Fancy(grid, toW: toW)
    case (1, 2):
        return h1v2Fancy(grid, toH: toH)
    case (2, 2):
        return h2v2Fancy(grid, toW: toW, toH: toH)
    default:
        return grid
    }
}

/// h2v1_fancy_upsample (jdsample.c): 2:1 horizontal, 1:1 vertical. The output
/// row has twice the input width. The reference writes, per input row:
///   out[0] = in[0]
///   out[1] = (in[0]*3 + in[1] + 2) >> 2
///   for each middle input i: out[2i] = (in[i]*3 + in[i-1] + 1) >> 2,
///                            out[2i+1] = (in[i]*3 + in[i+1] + 2) >> 2
///   out[2n-2] = (in[n-1]*3 + in[n-2] + 1) >> 2
///   out[2n-1] = in[n-1]
/// where n is the input width.
private func h2v1Fancy<S: JPEGSample>(_ grid: [[S]], toW: Int) -> [[S]] {
    var out = [[S]](repeating: [S](repeating: 0, count: toW), count: grid.count)
    for (row, inRow) in grid.enumerated() {
        let n = inRow.count
        var outRow = out[row]
        // First column.
        outRow[0] = inRow[0]
        outRow[1] = S((Int(inRow[0]) * 3 + Int(inRow[1]) + 2) >> 2)
        // General case: for input index i from 1 to n-2, the pair at output
        // positions 2i and 2i+1... the reference's loop runs over the middle
        // inputs, writing out[2i] and out[2i+1] from in[i], in[i-1], in[i+1].
        var i = 1
        while i < n - 1 {
            let v = Int(inRow[i]) * 3
            outRow[2 * i] = S((v + Int(inRow[i - 1]) + 1) >> 2)
            outRow[2 * i + 1] = S((v + Int(inRow[i + 1]) + 2) >> 2)
            i += 1
        }
        // Last column.
        outRow[2 * (n - 1)] = S((Int(inRow[n - 1]) * 3 + Int(inRow[n - 2]) + 1) >> 2)
        outRow[2 * (n - 1) + 1] = inRow[n - 1]
        out[row] = outRow
    }
    return out
}

/// h1v2_fancy_upsample (jdsample.c): 1:1 horizontal, 2:1 vertical. Each output
/// row interpolates vertically between the nearest and next-nearest input row,
/// with the bias 1 for the row above and 2 for the row below.
private func h1v2Fancy<S: JPEGSample>(_ grid: [[S]], toH: Int) -> [[S]] {
    let w = grid[0].count
    var out = [[S]](repeating: [S](repeating: 0, count: w), count: toH)
    var inrow = 0
    var outrow = 0
    while outrow < toH {
        for v in 0..<2 {
            guard outrow < toH else { break }
            let row0 = grid[min(inrow, grid.count - 1)]
            let row1: [S]
            let bias: Int
            if v == 0 {
                row1 = grid[max(inrow - 1, 0)]
                bias = 1
            } else {
                row1 = grid[min(inrow + 1, grid.count - 1)]
                bias = 2
            }
            var outRow = [S](repeating: 0, count: w)
            for col in 0..<w {
                let thiscolsum = Int(row0[col]) * 3 + Int(row1[col])
                outRow[col] = S((thiscolsum + bias) >> 2)
            }
            out[outrow] = outRow
            outrow += 1
        }
        inrow += 1
    }
    return out
}

/// h2v2_fancy_upsample (jdsample.c): 2:1 horizontal and 2:1 vertical. A 2D
/// triangle filter (9/16, 3/16, 3/16, 1/16) with the ordered-dither bias. The
/// reference processes each output row by interpolating horizontally between
/// two vertically-interpolated column sums.
private func h2v2Fancy<S: JPEGSample>(_ grid: [[S]], toW: Int, toH: Int) -> [[S]] {
    let inW = grid[0].count
    // The reference produces 2*inW output columns per row and the image crops
    // the last when 2*inW exceeds the output width (an odd input width), so
    // build the full row and crop to toW.
    let fullW = 2 * inW
    var out = [[S]](repeating: [S](repeating: 0, count: toW), count: toH)
    var inrow = 0
    var outrow = 0
    while outrow < toH {
        for v in 0..<2 {
            guard outrow < toH else { break }
            let row0 = grid[min(inrow, grid.count - 1)]
            let row1 = v == 0 ? grid[max(inrow - 1, 0)] : grid[min(inrow + 1, grid.count - 1)]
            var outRow = [S](repeating: 0, count: fullW)
            // The reference walks the input columns, maintaining thiscolsum,
            // lastcolsum, nextcolsum (each a vertical interpolation of two
            // input columns), and writes two output samples per step.
            var thiscolsum = Int(row0[0]) * 3 + Int(row1[0])
            var nextcolsum = Int(row0[1]) * 3 + Int(row1[1])
            outRow[0] = S((thiscolsum * 4 + 8) >> 4)
            outRow[1] = S((thiscolsum * 3 + nextcolsum + 7) >> 4)
            var lastcolsum = thiscolsum
            thiscolsum = nextcolsum
            var col = 2
            while col < inW {
                nextcolsum = Int(row0[col]) * 3 + Int(row1[col])
                outRow[col * 2 - 2] = S((thiscolsum * 3 + lastcolsum + 8) >> 4)
                outRow[col * 2 - 1] = S((thiscolsum * 3 + nextcolsum + 7) >> 4)
                lastcolsum = thiscolsum
                thiscolsum = nextcolsum
                col += 1
            }
            outRow[fullW - 2] = S((thiscolsum * 3 + lastcolsum + 8) >> 4)
            outRow[fullW - 1] = S((thiscolsum * 4 + 7) >> 4)
            // Crop to the output width.
            for x in 0..<toW { out[outrow][x] = outRow[x] }
            outrow += 1
        }
        inrow += 1
    }
    return out
}

/// The reference's int_upsample (box filter) for other integral sampling
/// ratios: replicate each input sample hFactor times horizontally and
/// duplicate rows vFactor times vertically.
private func boxUpsample(_ grid: [[UInt8]], toW: Int, toH: Int,
                         hFactor: Int, vFactor: Int) -> [[UInt8]] {
    var out = [[UInt8]](repeating: [UInt8](repeating: 0, count: toW), count: toH)
    for outRow in 0..<toH {
        let inRow = min(outRow / max(vFactor, 1), grid.count - 1)
        for outCol in 0..<toW {
            let inCol = min(outCol / max(hFactor, 1), grid[inRow].count - 1)
            out[outRow][outCol] = grid[inRow][inCol]
        }
    }
    return out
}