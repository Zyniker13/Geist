/// The JPEG YCbCr-to-RGB and CMYK-to-RGB color conversion (M2): ported from the
/// reference's jdcolor.c, matching `djpeg -dct int` byte for byte (ROADMAP M2).
///
/// The reference converts YCbCr to RGB with precomputed fixed-point tables
/// (SCALEBITS = 16) and clamps the result with the sample range-limit table.
/// For each pixel, with x = Cb - 128 or Cr - 128:
///   R = Y + round(1.40200 * (Cr - 128))
///   G = Y + round(-0.34414 * (Cb - 128) - 0.71414 * (Cr - 128))
///   B = Y + round(1.77200 * (Cb - 128))
/// each clamped to 0...255. The reference precomputes the constant times each
/// possible Cb/Cr value (0...255) into a table, so the inner loop is a table
/// lookup and an add; this port builds the same tables. Y is used as-is (the
/// reference does not subtract CENTERJSAMPLE from it).
///
/// The reference's code is under the IJG license; this is a port written in this
/// library's own words.

import Foundation

/// The reference's fixed-point scale (jdcolor.c, SCALEBITS = 16).
private let SCALE_BITS = 16
private let ONE_HALF: Int = 1 << (SCALE_BITS - 1)

/// FIX(x): the reference's fixed-point constant, x scaled by 2^16 and rounded.
@inline(__always) private func fix(_ x: Double) -> Int {
    return Int((x * Double(1 << SCALE_BITS)) + 0.5)
}

/// The reference's YCbCr→RGB tables (jdcolor.c, build_ycc_rgb_table), indexed
/// by the raw Cb or Cr value (0...255). `crRTab` and `cbBTab` are rounded to
/// integers; `crGTab` and `cbGTab` are left scaled up (the G terms are added
/// before rounding), and `cbGTab` carries the ONE_HALF.
private let crRTab: [Int] = {
    var t = [Int](repeating: 0, count: 256)
    for i in 0..<256 {
        let x = i - 128
        t[i] = (fix(1.40200) * x + ONE_HALF) >> SCALE_BITS
    }
    return t
}()
private let cbBTab: [Int] = {
    var t = [Int](repeating: 0, count: 256)
    for i in 0..<256 {
        let x = i - 128
        t[i] = (fix(1.77200) * x + ONE_HALF) >> SCALE_BITS
    }
    return t
}()
private let crGTab: [Int] = {
    var t = [Int](repeating: 0, count: 256)
    for i in 0..<256 {
        let x = i - 128
        t[i] = (-fix(0.71414)) * x
    }
    return t
}()
private let cbGTab: [Int] = {
    var t = [Int](repeating: 0, count: 256)
    for i in 0..<256 {
        let x = i - 128
        t[i] = (-fix(0.34414)) * x + ONE_HALF
    }
    return t
}()

/// Clamp a color-conversion index (y + table value) to a sample, as the
/// reference's sample_range_limit does. The reference's simple table maps x to
/// clamp(x, 0, 255); the conversion's index (y in 0...255 plus a table value
/// roughly -180...180) is in [-180, 435], so a clamp over that range is
/// equivalent. Offset by 256 to handle negatives.
@inline(__always) private func colorClamp(_ index: Int) -> UInt8 {
    if index <= 0 { return 0 }
    if index >= 255 { return 255 }
    return UInt8(index)
}

/// Convert the upsampled YCbCr components to RGB, matching the reference's
/// ycc_rgb_convert for 8-bit samples. `components` is [Y, Cb, Cr], each a
/// (height, width) grid of samples; the result is (height, width*3) RGB.
public func yccToRGB(_ components: [[[UInt8]]], width: Int, height: Int) -> [[UInt8]] {
    var out = [[UInt8]](repeating: [UInt8](repeating: 0, count: width * 3), count: height)
    let y = components[0], cb = components[1], cr = components[2]
    for row in 0..<height {
        for col in 0..<width {
            let yy = Int(y[row][col])
            let cbv = Int(cb[row][col])
            let crv = Int(cr[row][col])
            // The reference's fixed-point conversion with precomputed tables.
            let r = colorClamp(yy + crRTab[crv])
            let g = colorClamp(yy + ((cbGTab[cbv] + crGTab[crv]) >> SCALE_BITS))
            let b = colorClamp(yy + cbBTab[cbv])
            out[row][col * 3 + 0] = r
            out[row][col * 3 + 1] = g
            out[row][col * 3 + 2] = b
        }
    }
    return out
}

/// Convert the upsampled components to the output pixels for the frame's color
/// space: grayscale passes through, YCbCr converts to RGB, CMYK converts to RGB
/// (the reference's ycck_cmyk_convert). `colorType`: 0 grayscale, 1 YCbCr,
/// 2 CMYK.
public func colorConvert(_ components: [[[UInt8]]], width: Int, height: Int,
                         colorType: Int) -> [[UInt8]] {
    switch colorType {
    case 0:
        return components[0]
    case 1:
        return yccToRGB(components, width: width, height: height)
    case 2:
        // CMYK to RGB (jdcolor.c, ycck_cmyk_convert): R = 255 - (C + K), etc.,
        // clamped; K passes through as the alpha (not part of the RGB output).
        var out = [[UInt8]](repeating: [UInt8](repeating: 0, count: width * 3), count: height)
        let c = components[0], m = components[1], yy = components[2], k = components[3]
        for row in 0..<height {
            for col in 0..<width {
                let cv = Int(c[row][col]), mv = Int(m[row][col])
                let yv = Int(yy[row][col]), kv = Int(k[row][col])
                out[row][col * 3 + 0] = colorClamp(255 - (cv + kv))
                out[row][col * 3 + 1] = colorClamp(255 - (mv + kv))
                out[row][col * 3 + 2] = colorClamp(255 - (yv + kv))
            }
        }
        return out
    default:
        return components[0]
    }
}

// MARK: - 12-bit path

/// The 12-bit YCbCr→RGB tables (jdcolor.c, build_ycc_rgb_table with
/// CENTERJSAMPLE = 2048 and a 0...4095 index), built with the same FIX
/// constants as the 8-bit tables. `crRTab` and `cbBTab` are rounded to
/// integers; `crGTab` and `cbGTab` are left scaled up, and `cbGTab` carries the
/// ONE_HALF.
private let crRTab12: [Int] = {
    var t = [Int](repeating: 0, count: 4096)
    for i in 0..<4096 {
        let x = i - 2048
        t[i] = (fix(1.40200) * x + ONE_HALF) >> SCALE_BITS
    }
    return t
}()
private let cbBTab12: [Int] = {
    var t = [Int](repeating: 0, count: 4096)
    for i in 0..<4096 {
        let x = i - 2048
        t[i] = (fix(1.77200) * x + ONE_HALF) >> SCALE_BITS
    }
    return t
}()
private let crGTab12: [Int] = {
    var t = [Int](repeating: 0, count: 4096)
    for i in 0..<4096 {
        let x = i - 2048
        t[i] = (-fix(0.71414)) * x
    }
    return t
}()
private let cbGTab12: [Int] = {
    var t = [Int](repeating: 0, count: 4096)
    for i in 0..<4096 {
        let x = i - 2048
        t[i] = (-fix(0.34414)) * x + ONE_HALF
    }
    return t
}()

/// Clamp a 12-bit color-conversion index to a sample (0...4095).
@inline(__always) private func colorClamp12(_ index: Int) -> UInt16 {
    if index <= 0 { return 0 }
    if index >= 4095 { return 4095 }
    return UInt16(index)
}

/// Convert the upsampled YCbCr components to RGB for 12-bit samples, matching
/// the reference's ycc_rgb_convert. `components` is [Y, Cb, Cr], each a
/// (height, width) grid of 12-bit samples; the result is (height, width*3).
public func yccToRGB12(_ components: [[[UInt16]]], width: Int, height: Int) -> [[UInt16]] {
    var out = [[UInt16]](repeating: [UInt16](repeating: 0, count: width * 3), count: height)
    let y = components[0], cb = components[1], cr = components[2]
    for row in 0..<height {
        for col in 0..<width {
            let yy = Int(y[row][col])
            let cbv = Int(cb[row][col])
            let crv = Int(cr[row][col])
            let r = colorClamp12(yy + crRTab12[crv])
            let g = colorClamp12(yy + ((cbGTab12[cbv] + crGTab12[crv]) >> SCALE_BITS))
            let b = colorClamp12(yy + cbBTab12[cbv])
            out[row][col * 3 + 0] = r
            out[row][col * 3 + 1] = g
            out[row][col * 3 + 2] = b
        }
    }
    return out
}

/// Convert the upsampled components to the output pixels for 12-bit samples:
/// grayscale passes through, YCbCr converts to RGB.
public func colorConvert12(_ components: [[[UInt16]]], width: Int, height: Int,
                           colorType: Int) -> [[UInt16]] {
    switch colorType {
    case 0:
        return components[0]
    case 1:
        return yccToRGB12(components, width: width, height: height)
    default:
        return components[0]
    }
}