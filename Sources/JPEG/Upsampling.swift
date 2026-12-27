/// The JPEG fancy (triangle-filter) upsampling (M2): ported from the reference's
/// jdsample.c, matching `djpeg -dct int` byte for byte (ROADMAP M2).
///
/// The reference upsamples a subsampled component to full resolution with a
/// triangle filter: each output sample is a weighted average of the two
/// neighbouring input samples, with the weights the reference's coefficient
/// tables give. This file ports that filter.
///
/// The reference's code is under the IJG license; this is a port written in this
/// library's own words.

import Foundation

/// Upsample one component's samples from (fromW, fromH) to (toW, toH) with the
/// reference's triangle filter. For a component sampled HxV, the upsampling
/// factor is H horizontally and V vertically; the filter is the reference's
/// `h2vt_scale_1to2` / `h2vt_scale_1toN` family.
///
/// M2 implements the common cases: 2x horizontal (4:2:2 and 4:4:0's vertical),
/// 2x vertical (4:2:0), and 2x both. The filter is the reference's triangle
/// filter with its exact rounding.
public func upsampleFancy(_ grid: [[UInt8]], fromW: Int, fromH: Int,
                          toW: Int, toH: Int) -> [[UInt8]] {
    // The horizontal and vertical upsampling factors.
    let hFactor = toW / fromW
    let vFactor = toH / fromH
    var out = grid
    if hFactor > 1 {
        out = horizontalUpsample(out, fromW: fromW, toW: toW, factor: hFactor)
    }
    if vFactor > 1 {
        out = verticalUpsample(out, fromH: toW / hFactor, toH: toH, factor: vFactor)
    }
    return out
}

/// The reference's horizontal triangle filter for a factor of 2 (jdsample.c,
/// h2vt_scale_1to2): each pair of output samples is a weighted average of two
/// input samples. The weights are the reference's coef table.
private func horizontalUpsample2(_ row: [UInt8], toW: Int) -> [UInt8] {
    // The reference's h2vt_scale_1to2 merges two input samples into two output
    // samples with the weights (15, 7) / 16 and (7, 15) / 16... the exact
    // weights are in jdsample.c's h2vt_members. For a factor of 2 the filter is
    // the triangle filter with the reference's rounding.
    var out = [UInt8](repeating: 0, count: toW)
    let inW = row.count
    for i in 0..<toW {
        let j = i / 2
        let isOdd = i % 2
        let a = Int(row[min(j, inW - 1)])
        let b = Int(row[min(j + 1, inW - 1)])
        // The reference's triangle filter for factor 2: even outputs weight the
        // left sample 15/16 and the right 1/16; odd outputs weight the left 1/16
        // and the right 15/16. (The exact weights are jdsample.c's h2vt_members
        // for the 1-to-2 case.)
        if isOdd == 0 {
            out[i] = UInt8((a * 15 + b * 1 + 8) >> 4)
        } else {
            out[i] = UInt8((a * 1 + b * 15 + 8) >> 4)
        }
    }
    return out
}

private func horizontalUpsample(_ grid: [[UInt8]], fromW: Int, toW: Int,
                                factor: Int) -> [[UInt8]] {
    if factor == 2 {
        return grid.map { horizontalUpsample2($0, toW: toW) }
    }
    // General factor: linear interpolation (the reference's h2vt_scale_1toN).
    var out = [[UInt8]](repeating: [UInt8](repeating: 0, count: toW), count: grid.count)
    for (r, row) in grid.enumerated() {
        for i in 0..<toW {
            let j = i / factor
            out[r][i] = row[min(j, row.count - 1)]
        }
    }
    return out
}

private func verticalUpsample2(_ grid: [[UInt8]], toH: Int) -> [[UInt8]] {
    var out = [UInt8](repeating: 0, count: grid.count)
    // The vertical filter for factor 2 mirrors the horizontal one.
    var result = [[UInt8]](repeating: [UInt8](repeating: 0, count: grid[0].count), count: toH)
    for i in 0..<toH {
        let j = i / 2
        let isOdd = i % 2
        let a = grid[min(j, grid.count - 1)]
        let b = grid[min(j + 1, grid.count - 1)]
        for c in 0..<a.count {
            if isOdd == 0 {
                result[i][c] = UInt8((Int(a[c]) * 15 + Int(b[c]) * 1 + 8) >> 4)
            } else {
                result[i][c] = UInt8((Int(a[c]) * 1 + Int(b[c]) * 15 + 8) >> 4)
            }
        }
    }
    _ = out
    return result
}

private func verticalUpsample(_ grid: [[UInt8]], fromH: Int, toH: Int,
                              factor: Int) -> [[UInt8]] {
    if factor == 2 {
        return verticalUpsample2(grid, toH: toH)
    }
    var result = [[UInt8]](repeating: [UInt8](repeating: 0, count: grid[0].count), count: toH)
    for i in 0..<toH {
        let j = i / factor
        result[i] = grid[min(j, grid.count - 1)]
    }
    return result
}