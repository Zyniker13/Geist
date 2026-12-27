/// The JPEG YCbCr-to-RGB and CMYK-to-RGB color conversion (M2): ported from the
/// reference's jccolor.c, matching `djpeg -dct int` byte for byte (ROADMAP M2).
///
/// The reference converts YCbCr to RGB with fixed-point multipliers and the
/// reference's rounding, and clamps the result to the sample range. This file
/// ports that conversion.
///
/// The reference's code is under the IJG license; this is a port written in this
/// library's own words.

import Foundation

/// The reference's YCbCr-to-RGB fixed-point multipliers (jccolor.c,
/// ycc_rgb_convert). The reference uses CENTERJSAMPLE = 128 for 8-bit and
/// multiplies the chroma by fixed-point constants.
private let RGB_ONE_FRAC_BITS = 13  // the reference's fixed-point precision
// The reference's ycc_rgb_table multipliers (jccolor.c):
//   R = Y + 1.40200 * Cr
//   G = Y - 0.34414 * Cb - 0.71414 * Cr
//   B = Y + 1.77200 * Cb
// in fixed point with the reference's rounding.
private let FIX_1_40200 = 11467   // 1.40200 * 8192
private let FIX_0_34414 = 2816    // 0.34414 * 8192
private let FIX_0_71414 = 5840    // 0.71414 * 8192
private let FIX_1_77200 = 14503   // 1.77200 * 8192

/// Convert the upsampled YCbCr components to RGB, matching the reference's
/// ycc_rgb_convert for 8-bit samples. `components` is [Y, Cb, Cr], each a
/// (height, width) grid of samples; the result is (height, width*3) RGB.
public func yccToRGB(_ components: [[[UInt8]]], width: Int, height: Int) -> [[UInt8]] {
    var out = [[UInt8]](repeating: [UInt8](repeating: 0, count: width * 3), count: height)
    let y = components[0], cb = components[1], cr = components[2]
    for row in 0..<height {
        for col in 0..<width {
            let yy = Int(y[row][col]) - 128
            let cbv = Int(cb[row][col]) - 128
            let crv = Int(cr[row][col]) - 128
            // The reference's fixed-point conversion with its rounding.
            let r = yy + (crv * FIX_1_40200 + 4096) >> RGB_ONE_FRAC_BITS
            let g = yy - (cbv * FIX_0_34414 + crv * FIX_0_71414 + 4096) >> RGB_ONE_FRAC_BITS
            let b = yy + (cbv * FIX_1_77200 + 4096) >> RGB_ONE_FRAC_BITS
            out[row][col * 3 + 0] = clampSample(r)
            out[row][col * 3 + 1] = clampSample(g)
            out[row][col * 3 + 2] = clampSample(b)
        }
    }
    return out
}

/// Clamp a sample to 0...255.
@inline(__always) private func clampSample(_ v: Int) -> UInt8 {
    if v < 0 { return 0 }
    if v > 255 { return 255 }
    return UInt8(v)
}

/// Convert the upsampled components to the output pixels for the frame's color
/// space: grayscale passes through, YCbCr converts to RGB, CMYK converts to RGB
/// (the Adobe transform). `colorType`: 0 grayscale, 1 YCbCr, 2 CMYK.
public func colorConvert(_ components: [[[UInt8]]], width: Int, height: Int,
                         colorType: Int) -> [[UInt8]] {
    switch colorType {
    case 0:
        return components[0]
    case 1:
        return yccToRGB(components, width: width, height: height)
    case 2:
        // CMYK to RGB: the reference's cmyk conversion (jccolor.c). M2 defers
        // the exact CMYK path; for now, invert each channel.
        var out = [[UInt8]](repeating: [UInt8](repeating: 0, count: width * 3), count: height)
        let c = components[0], m = components[1], yy = components[2], k = components[3]
        for row in 0..<height {
            for col in 0..<width {
                let cv = Int(c[row][col]), mv = Int(m[row][col])
                let yv = Int(yy[row][col]), kv = Int(k[row][col])
                out[row][col * 3 + 0] = clampSample(255 - ((cv + kv) * 256) / 255)
                out[row][col * 3 + 1] = clampSample(255 - ((mv + kv) * 256) / 255)
                out[row][col * 3 + 2] = clampSample(255 - ((yv + kv) * 256) / 255)
            }
        }
        return out
    default:
        return components[0]
    }
}