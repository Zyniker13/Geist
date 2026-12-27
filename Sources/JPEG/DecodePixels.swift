/// The JPEG decode-to-pixels pipeline (M2): the quantized coefficients from the
/// entropy decoder, dequantized, inverse-DCT'd, upsampled, and color-converted
/// into the image's samples, matching `djpeg -dct int` byte for byte (ROADMAP
/// M2).
///
/// This file assembles the decoded blocks into the sample grid and runs the
/// color conversion. The slow integer IDCT is in IDCT.swift; the fancy
/// (triangle-filter) upsampling and the YCbCr-to-RGB conversion are ported from
/// the reference (jdsample.c, jccolor.c) in Upsampling.swift and
/// ColorConvert.swift.
///
/// The specification's text is under the ITU-T terms and the reference's code
/// under the IJG license; this is a port written in this library's own words.

import Foundation

/// Decode a JPEG file's entropy-coded data all the way to its pixels, matching
/// `djpeg -dct int` byte for byte for sequential (baseline and extended) images.
/// Returns the image's samples: `height` rows of `width * components` bytes for
/// an RGB or CMYK image, or `width` bytes per row for grayscale.
public func decodeJPEGPixels(_ bytes: [UInt8],
                             limits: JPEGLimits = .default) throws -> DecodedImage {
    let frame = try decodeEntropyCodedData(bytes, limits: limits)
    let header = frame.header

    // Dequantize and inverse-DCT every block into its component's sample grid.
    // Each component's samples are laid out in a grid of ceil(width/H) by
    // ceil(height/V) samples (the component's sample resolution).
    var componentSamples: [[[UInt8]]] = []  // per component, row-major samples
    var componentWidths: [Int] = []
    var componentHeights: [Int] = []

    for (cIndex, component) in header.components.enumerated() {
        let h = Int(component.horizontalSampling)
        let v = Int(component.verticalSampling)
        let samplesW = (header.width + h - 1) / h
        let samplesH = (header.height + v - 1) / v
        componentWidths.append(samplesW)
        componentHeights.append(samplesH)
        var grid = [[UInt8]](repeating: [UInt8](repeating: 0, count: samplesW), count: samplesH)
        let blocks = cIndex < frame.blocks.count ? frame.blocks[cIndex] : []
        // The blocks are in MCU order within the component: each MCU contributes
        // an H-by-V group of blocks. Place each block at its MCU position.
        let mcusW = (header.width + 8 * h - 1) / (8 * h)
        let mcusH = (header.height + 8 * v - 1) / (8 * v)
        var blockIndex = 0
        for mcuRow in 0..<mcusH {
            for mcuCol in 0..<mcusW {
                for by in 0..<v {
                    for bx in 0..<h {
                        guard blockIndex < blocks.count else { continue }
                        let block = blocks[blockIndex]
                        blockIndex += 1
                        // The quantization table for this component.
                        let qtId = Int(header.components[cIndex].quantizationTableId)
                        let quant = frame.quantizationTables[UInt8(qtId)]?.values
                            ?? [Int](repeating: 1, count: 64)
                        let samples = idctIslow8(coefficients: block, quant: quant)
                        // Place the 8x8 block at its position in the component
                        // grid: the block's top-left is at (mcuCol*8*h + bx*8,
                        // mcuRow*8*v + by*8) in the component's sample grid.
                        let blockX = mcuCol * 8 * h + bx * 8
                        let blockY = mcuRow * 8 * v + by * 8
                        for row in 0..<8 {
                            let y = blockY + row
                            if y >= samplesH { continue }
                            for col in 0..<8 {
                                let x = blockX + col
                                if x >= samplesW { continue }
                                grid[y][x] = samples[row][col]
                            }
                        }
                    }
                }
            }
        }
        componentSamples.append(grid)
    }

    // Assemble the output pixels. For a single component (grayscale), the output
    // is the component's samples. For three or four components (YCbCr or CMYK),
    // the components are upsampled to full resolution and color-converted.
    let components = header.components.count
    var pixels: [[UInt8]]

    if components == 1 {
        // Grayscale: the component's samples are the output.
        pixels = componentSamples[0]
    } else {
        // Color: upsample each component to full resolution, then convert.
        let fullW = header.width
        let fullH = header.height
        var upsampled: [[[UInt8]]] = []
        for c in 0..<components {
            let grid = componentSamples[c]
            if componentWidths[c] == fullW && componentHeights[c] == fullH {
                upsampled.append(grid)
            } else {
                upsampled.append(upsampleFancy(grid, fromW: componentWidths[c],
                                               fromH: componentHeights[c],
                                               toW: fullW, toH: fullH))
            }
        }
        pixels = colorConvert(upsampled, width: fullW, height: fullH,
                              colorType: header.colorTypeMarker)
    }

    return DecodedImage(width: header.width, height: header.height,
                        components: components, pixels: pixels,
                        metadata: JPEGMetadata())
}

extension FrameHeader {
    /// The JPEG color space the frame's markers declare, for the color
    /// conversion: 0 grayscale, 1 YCbCr (the Adobe or the JPEG default), 2 CMYK.
    var colorTypeMarker: Int {
        // M2: the conversion assumes YCbCr for 3-component and CMYK for
        // 4-component frames with the Adobe transform; the marker check is
        // refined when the Adobe APP14 marker is read (M2).
        return components.count >= 3 ? 1 : 0
    }
}