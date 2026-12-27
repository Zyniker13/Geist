/// The JPEG marker parser (ITU-T T.81, Annex B): the marker codes, their
/// segments, and the segment lengths — M1.
///
/// A JPEG file is a sequence of segments. Each starts with the 0xFF marker
/// byte followed by a marker code byte (T.81 Table B.1); most markers are
/// followed by a two-byte length (counting the two length bytes but not the
/// marker). The parser walks the file's markers, checks each segment's length
/// against the remaining input, and yields the segments in order.
///
/// The specification's text is under the ITU-T terms and is never copied
/// here; the rules are written in this library's own words and cited by
/// section and annex number.

import Foundation

/// A JPEG marker and its segment (T.81, Annex B, Table B.1).
public struct JPEGMarker: Sendable, Hashable {
    /// The marker code (the byte after 0xFF), or nil for the standalone
    /// markers (no length, no data): RSTn, SOI, EOI.
    public let code: UInt8
    /// The segment's data (the bytes after the two-byte length), or nil for a
    /// standalone marker.
    public let data: [UInt8]?
    /// The byte offset of the marker's 0xFF in the input.
    public let offset: Int

    public init(code: UInt8, data: [UInt8]?, offset: Int) {
        self.code = code
        self.data = data
        self.offset = offset
    }

    /// True when the marker is a standalone marker (no length, no data):
    /// RSTn (0xD0...0xD7), SOI (0xD8), EOI (0xD9).
    public var isStandalone: Bool {
        switch code {
        case 0xD0...0xD9: return true
        default: return false
        }
    }
}

/// The marker parser: walks a JPEG file's markers, checking each segment's
/// length against the remaining input (T.81, Annex B).
public struct MarkerParser {
    /// The input bytes.
    let bytes: [UInt8]
    /// The current byte offset.
    var position: Int = 0
    /// The configurable limits (ROADMAP M0: marker size, total markers).
    let limits: JPEGLimits

    public init(_ bytes: [UInt8], limits: JPEGLimits = .default) {
        self.bytes = bytes
        self.limits = limits
    }

    /// Read the next marker (§B.1.1): the 0xFF byte, the marker code, and —
    /// for a segment marker — the two-byte length and the segment's data.
    /// Throws `JPEGError` when the input ends mid-marker, when a segment's
    /// length runs past the end, or when a marker size limit is exceeded.
    public mutating func nextMarker() throws -> JPEGMarker? {
        // The first marker must be the SOI (§B.1.1): the input starts with the
        // two-byte signature 0xFF 0xD8.
        if position == 0 {
            guard bytes.count >= 2, bytes[0] == 0xFF, bytes[1] == 0xD8 else {
                throw JPEGError(rule: "the input does not start with the SOI marker",
                                offset: 0, section: "B.1.1")
            }
            position = 2
            return JPEGMarker(code: 0xD8, data: nil, offset: 0)
        }
        // Find the 0xFF marker byte. Fill bytes before it are entropy-coded
        // data or padding; the caller (the entropy decoder) consumes those, so
        // here we just skip to the next 0xFF.
        guard position < bytes.count else { return nil }
        // Skip any non-0xFF bytes (this is the marker scanner's view; the
        // entropy decoder reads the scan data separately).
        while position < bytes.count && bytes[position] != 0xFF {
            position += 1
        }
        guard position < bytes.count else { return nil }
        let markerOffset = position
        // The marker code follows the 0xFF. JPEG allows fill 0xFF bytes before
        // a marker; skip them (§B.1.1).
        position += 1
        while position < bytes.count && bytes[position] == 0xFF {
            position += 1
        }
        guard position < bytes.count else {
            throw JPEGError(rule: "the input ends after the 0xFF marker byte",
                            offset: markerOffset, section: "B.1")
        }
        let code = bytes[position]
        position += 1

        // Standalone markers: no length, no data (§B.1.1).
        if isStandaloneMarkerCode(code) {
            return JPEGMarker(code: code, data: nil, offset: markerOffset)
        }

        // A segment marker: the two-byte length follows (§B.1.1.2).
        guard position + 2 <= bytes.count else {
            throw JPEGError(rule: "the input ends before the segment length",
                            offset: markerOffset, section: "B.1.1.2")
        }
        let length = (Int(bytes[position]) << 8) | Int(bytes[position + 1])
        position += 2
        // The length counts the two length bytes but not the marker (§B.1.1.2).
        guard length >= 2 else {
            throw JPEGError(rule: "segment length \(length) is less than 2",
                            offset: markerOffset, section: "B.1.1.2")
        }
        // The marker size limit (ROADMAP M0: a huge marker must fail).
        guard length - 2 <= limits.maxMarkerDataLength else {
            throw JPEGError(rule: "marker data length \(length - 2) exceeds the limit",
                            offset: markerOffset, section: "B.1.1.2")
        }
        let dataStart = position
        let dataEnd = dataStart + (length - 2)
        guard dataEnd <= bytes.count else {
            throw JPEGError(rule: "segment length \(length) runs past the end of the input",
                            offset: markerOffset, section: "B.1.1.2")
        }
        let data = Array(bytes[dataStart..<dataEnd])
        position = dataEnd
        return JPEGMarker(code: code, data: data, offset: markerOffset)
    }

    /// True for the standalone marker codes (§B.1.1): RSTn (0xD0...0xD7),
    /// SOI (0xD8), EOI (0xD9), and the TEM/RES markers (0x01, 0xFF is fill).
    public func isStandaloneMarkerCode(_ code: UInt8) -> Bool {
        switch code {
        case 0x01, 0xD0...0xD9: return true
        default: return false
        }
    }
}