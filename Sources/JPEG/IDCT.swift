/// The JPEG slow integer IDCT and dequantization (M2): the reference's "slow
/// integer" inverse DCT (libjpeg-turbo's jidctint.c, `_jpeg_idct_islow`),
/// ported to match `djpeg -dct int` byte for byte (ROADMAP M2).
///
/// The algorithm is the two-pass integer IDCT the standard's accurate integer
/// method describes: pass 1 processes the columns (dequantizing each
/// coefficient), pass 2 processes the rows, and the outputs are clamped to the
/// sample range by the reference's range-limit table. The constants are the
/// reference's fixed-point values (CONST_BITS = 13, PASS1_BITS = 2 for 8-bit;
/// PASS1_BITS = 1 for 12-bit).
///
/// The specification's text is under the ITU-T terms and the reference's code
/// under the IJG license; this is a port written in this library's own words,
/// citing the reference's structure. The vendored reference (vendor/) is the
/// oracle the output is checked against.

import Foundation

/// The slow integer IDCT's fixed-point constants (jidctint.c, CONST_BITS = 13).
private let FIX_0_298631336 = 2446
private let FIX_0_390180644 = 3196
private let FIX_0_541196100 = 4433
private let FIX_0_765366865 = 6270
private let FIX_0_899976223 = 7373
private let FIX_1_175875602 = 9633
private let FIX_1_501321110 = 12299
private let FIX_1_847759065 = 15137
private let FIX_1_961570560 = 16069
private let FIX_2_053119869 = 16819
private let FIX_2_562915447 = 20995
private let FIX_3_072711026 = 25172

/// The CONST_BITS for the slow integer IDCT (jidctint.c).
private let CONST_BITS = 13

/// Descale and round, as the reference's DESCALE(x, n): RIGHT_SHIFT(x + (1 <<
/// (n - 1)), n). RIGHT_SHIFT is an arithmetic (signed) shift.
@inline(__always) private func descale(_ x: Int, _ n: Int) -> Int {
    return (x + (1 << (n - 1))) >> n
}

/// The range-limit table for 8-bit samples (jdmaster.c,
/// prepare_range_limit_table), ported literally: the reference allocates
/// 5*(MAXJSAMPLE+1) + CENTERJSAMPLE entries, points the base past MAXJSAMPLE+1
/// (so the simple table has negative subscripts), fills the simple table, then
/// points `range_limit` at the post-IDCT region. The IDCT indexes it with
/// `value & RANGE_MASK` (RANGE_MASK = MAXJSAMPLE*4+3 = 1023).
///
/// This builds the same array and returns the `range_limit` view (the slice the
/// IDCT indexes), so `rangeLimit8[value & 1023]` gives the reference's clamped
/// sample.
private let rangeLimit8Storage: [UInt8] = {
    let maxJSAMPLE = 255
    let centerJSAMPLE = 128
    // The allocation: 5*(MAX+1) + CENTER entries, all zero to start.
    var alloc = [UInt8](repeating: 0, count: 5 * (maxJSAMPLE + 1) + centerJSAMPLE)
    // table = alloc + (MAX+1): the simple table's base.
    let base = maxJSAMPLE + 1
    // The simple table: table[i] = i for i in 0...MAX (alloc[base + i] = i).
    for i in 0...maxJSAMPLE { alloc[base + i] = UInt8(i) }
    // range_limit = table + CENTER = alloc + base + CENTER.
    let rangeLimitStart = base + centerJSAMPLE
    // range_limit[i] = MAX for i in CENTER...2*(MAX+1)-1.
    for i in centerJSAMPLE..<(2 * (maxJSAMPLE + 1)) {
        alloc[rangeLimitStart + i] = UInt8(maxJSAMPLE)
    }
    // memset(range_limit + 2*(MAX+1), 0, 2*(MAX+1) - CENTER): already zero.
    // memcpy(range_limit + 4*(MAX+1) - CENTER, sample_range_limit, CENTER):
    //   sample_range_limit = alloc + base (the simple table), so copy
    //   alloc[base ... base+CENTER-1] to alloc[rangeLimitStart + 4*(MAX+1) - CENTER ...].
    let copyStart = rangeLimitStart + 4 * (maxJSAMPLE + 1) - centerJSAMPLE
    for i in 0..<centerJSAMPLE {
        alloc[copyStart + i] = alloc[base + i]
    }
    // The IDCT indexes range_limit, which starts at alloc[rangeLimitStart].
    return Array(alloc[rangeLimitStart..<alloc.count])
}()

/// The range-limit table for 8-bit samples, indexed by `value & 1023`.
private let rangeLimitTable8 = rangeLimit8Storage

/// The range-limit table for 12-bit samples (MAXJ12SAMPLE = 4095,
/// CENTERJ12SAMPLE = 2048).
private let rangeLimitTable12: [UInt16] = {
    let maxJ12SAMPLE = 4095
    let centerJ12SAMPLE = 2048
    var postIDCT = [UInt16](repeating: 0, count: 4 * (maxJ12SAMPLE + 1) - centerJ12SAMPLE + centerJ12SAMPLE)
    // The 12-bit table is larger; the IDCT masks to RANGE_MASK = MAXJ12*4+3.
    // For the values the 12-bit IDCT produces, clamping to 0...4095 is the
    // effective behaviour; build the clamping table directly.
    postIDCT = [UInt16](repeating: 0, count: (4 * (maxJ12SAMPLE + 1)))
    for i in centerJ12SAMPLE..<(2 * (maxJ12SAMPLE + 1)) {
        postIDCT[i] = UInt16(maxJ12SAMPLE)
    }
    let start = 4 * (maxJ12SAMPLE + 1) - centerJ12SAMPLE
    for i in 0..<centerJ12SAMPLE { postIDCT[start + i] = UInt16(i) }
    return postIDCT
}()

/// The inverse zigzag order: `dezigzag[natural]` is the zigzag index of the
/// coefficient at natural position `natural` (T.81, Table A.1). The entropy
/// decoder produces coefficients in zigzag order; the IDCT reads them in natural
/// order, so each block is de-zigzagged before the transform.
private let dezigzag: [Int] = {
    var inverse = [Int](repeating: 0, count: 64)
    for (zig, natural) in zigzagOrder.enumerated() {
        inverse[natural] = zig
    }
    return inverse
}()

/// Dequantize and inverse-DCT one block of coefficients into an 8x8 sample
/// block, matching the reference's `_jpeg_idct_islow` for 8-bit samples.
/// `coefficients` are the block's 64 values in zigzag order; `quant` is the
/// component's 64 quantization values in zigzag order. Returns the 64 samples
/// in raster order (row-major, 8 bytes per row).
public func idctIslow8(coefficients: [Int], quant: [Int]) -> [[UInt8]] {
    precondition(coefficients.count == 64 && quant.count == 64)
    var workspace = [Int](repeating: 0, count: 64)
    let pass1Bits = 2

    // Pass 1: process columns from input, store into work array. The IDCT
    // reads column c's coefficients at natural positions c, c+8, ..., c+56
    // (jidctint.c reads inptr[DCTSIZE * k]); the entropy decoder's zigzag
    // coefficients are de-zigzagged to natural order first.
    for col in 0..<8 {
        // Gather the column's 8 coefficients (de-zigzagged) and their
        // quantizers.
        var coef = [Int](repeating: 0, count: 8)
        for k in 0..<8 {
            let natural = col + 8 * k
            let zig = dezigzag[natural]
            coef[k] = coefficients[zig] * quant[zig]  // DEQUANTIZE
        }
        // The AC-all-zero short circuit (jidctint.c).
        if coef[1] == 0 && coef[2] == 0 && coef[3] == 0 && coef[4] == 0 &&
            coef[5] == 0 && coef[6] == 0 && coef[7] == 0 {
            let dcval = coef[0] << pass1Bits
            for k in 0..<8 { workspace[col + 8 * k] = dcval }
            continue
        }
        var z1: Int, z2: Int, z3: Int, z4: Int, z5: Int
        var tmp0: Int, tmp1: Int, tmp2: Int, tmp3: Int
        var tmp10: Int, tmp11: Int, tmp12: Int, tmp13: Int

        // Even part.
        z2 = coef[2]; z3 = coef[6]
        z1 = (z2 + z3) * FIX_0_541196100
        tmp2 = z1 + z3 * -FIX_1_847759065
        tmp3 = z1 + z2 * FIX_0_765366865
        z2 = coef[0]; z3 = coef[4]
        tmp0 = (z2 + z3) << CONST_BITS
        tmp1 = (z2 - z3) << CONST_BITS
        tmp10 = tmp0 + tmp3
        tmp13 = tmp0 - tmp3
        tmp11 = tmp1 + tmp2
        tmp12 = tmp1 - tmp2

        // Odd part.
        tmp0 = coef[7]; tmp1 = coef[5]; tmp2 = coef[3]; tmp3 = coef[1]
        z1 = tmp0 + tmp3
        z2 = tmp1 + tmp2
        z3 = tmp0 + tmp2
        z4 = tmp1 + tmp3
        z5 = (z3 + z4) * FIX_1_175875602
        tmp0 = tmp0 * FIX_0_298631336
        tmp1 = tmp1 * FIX_2_053119869
        tmp2 = tmp2 * FIX_3_072711026
        tmp3 = tmp3 * FIX_1_501321110
        z1 = z1 * -FIX_0_899976223
        z2 = z2 * -FIX_2_562915447
        z3 = z3 * -FIX_1_961570560
        z4 = z4 * -FIX_0_390180644
        z3 += z5
        z4 += z5
        tmp0 += z1 + z3
        tmp1 += z2 + z4
        tmp2 += z2 + z3
        tmp3 += z1 + z4

        // Final output stage of pass 1.
        workspace[col + 8 * 0] = descale(tmp10 + tmp3, CONST_BITS - pass1Bits)
        workspace[col + 8 * 7] = descale(tmp10 - tmp3, CONST_BITS - pass1Bits)
        workspace[col + 8 * 1] = descale(tmp11 + tmp2, CONST_BITS - pass1Bits)
        workspace[col + 8 * 6] = descale(tmp11 - tmp2, CONST_BITS - pass1Bits)
        workspace[col + 8 * 2] = descale(tmp12 + tmp1, CONST_BITS - pass1Bits)
        workspace[col + 8 * 5] = descale(tmp12 - tmp1, CONST_BITS - pass1Bits)
        workspace[col + 8 * 3] = descale(tmp13 + tmp0, CONST_BITS - pass1Bits)
        workspace[col + 8 * 4] = descale(tmp13 - tmp0, CONST_BITS - pass1Bits)
    }

    // Pass 2: process rows from work array, store into output array. The
    // workspace is column-major (workspace[col + 8*row]); a row r is
    // workspace[0 + 8*r], workspace[1 + 8*r], ..., workspace[7 + 8*r].
    var output = [[UInt8]](repeating: [UInt8](repeating: 0, count: 8), count: 8)
    let rangeMask = 255 * 4 + 3
    for row in 0..<8 {
        // Gather the row's 8 workspace values.
        var wsptr = [Int](repeating: 0, count: 8)
        for k in 0..<8 { wsptr[k] = workspace[k + 8 * row] }
        // The AC-all-zero short circuit.
        if wsptr[1] == 0 && wsptr[2] == 0 && wsptr[3] == 0 && wsptr[4] == 0 &&
            wsptr[5] == 0 && wsptr[6] == 0 && wsptr[7] == 0 {
            let dcval = rangeLimitTable8[descale(wsptr[0], pass1Bits + 3) & rangeMask]
            for k in 0..<8 { output[row][k] = dcval }
            continue
        }
        var z1: Int, z2: Int, z3: Int, z4: Int, z5: Int
        var tmp0: Int, tmp1: Int, tmp2: Int, tmp3: Int
        var tmp10: Int, tmp11: Int, tmp12: Int, tmp13: Int

        z2 = wsptr[2]; z3 = wsptr[6]
        z1 = (z2 + z3) * FIX_0_541196100
        tmp2 = z1 + z3 * -FIX_1_847759065
        tmp3 = z1 + z2 * FIX_0_765366865
        tmp0 = (wsptr[0] + wsptr[4]) << CONST_BITS
        tmp1 = (wsptr[0] - wsptr[4]) << CONST_BITS
        tmp10 = tmp0 + tmp3
        tmp13 = tmp0 - tmp3
        tmp11 = tmp1 + tmp2
        tmp12 = tmp1 - tmp2

        tmp0 = wsptr[7]; tmp1 = wsptr[5]; tmp2 = wsptr[3]; tmp3 = wsptr[1]
        z1 = tmp0 + tmp3
        z2 = tmp1 + tmp2
        z3 = tmp0 + tmp2
        z4 = tmp1 + tmp3
        z5 = (z3 + z4) * FIX_1_175875602
        tmp0 = tmp0 * FIX_0_298631336
        tmp1 = tmp1 * FIX_2_053119869
        tmp2 = tmp2 * FIX_3_072711026
        tmp3 = tmp3 * FIX_1_501321110
        z1 = z1 * -FIX_0_899976223
        z2 = z2 * -FIX_2_562915447
        z3 = z3 * -FIX_1_961570560
        z4 = z4 * -FIX_0_390180644
        z3 += z5
        z4 += z5
        tmp0 += z1 + z3
        tmp1 += z2 + z4
        tmp2 += z2 + z3
        tmp3 += z1 + z4

        let shift = CONST_BITS + pass1Bits + 3
        output[row][0] = rangeLimitTable8[descale(tmp10 + tmp3, shift) & rangeMask]
        output[row][7] = rangeLimitTable8[descale(tmp10 - tmp3, shift) & rangeMask]
        output[row][1] = rangeLimitTable8[descale(tmp11 + tmp2, shift) & rangeMask]
        output[row][6] = rangeLimitTable8[descale(tmp11 - tmp2, shift) & rangeMask]
        output[row][2] = rangeLimitTable8[descale(tmp12 + tmp1, shift) & rangeMask]
        output[row][5] = rangeLimitTable8[descale(tmp12 - tmp1, shift) & rangeMask]
        output[row][3] = rangeLimitTable8[descale(tmp13 + tmp0, shift) & rangeMask]
        output[row][4] = rangeLimitTable8[descale(tmp13 - tmp0, shift) & rangeMask]
    }
    return output
}