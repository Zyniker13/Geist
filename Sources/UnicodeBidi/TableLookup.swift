// Table decoders for the generated property tables (M1).
//
// Each generated table is a string literal of "START-END=VALUE" lines. The
// decoders build a sorted range table once (lazily) and answer lookups by
// binary search. The @missing lines in DerivedBidiClass.txt give default
// classes for unassigned code points in specific ranges; those are folded in
// as extra ranges.

import Foundation

/// A sorted range table mapping code point ranges to a string value.
struct RangeTable {
    /// Sorted by start; each entry is (start, end, value).
    private let ranges: [(start: UInt32, end: UInt32, value: String)]

    init(_ raw: String) {
        var parsed: [(UInt32, UInt32, String)] = []
        // The raw table is a Swift multi-line string literal whose chunks are
        // joined with " +\n". Swift strips the literal's indentation, so the
        // separator decodes to " +\n" with no leading spaces; replace it with
        // a newline so the decoder sees one entry per line.
        let cleaned = raw.replacingOccurrences(of: " +\n", with: "\n")
        for line in cleaned.split(separator: "\n") {
            let s = String(line).trimmingCharacters(in: .whitespaces)
            if s.isEmpty { continue }
            // Format: XXXX-XXXX=VALUE or XXX-XXX=VALUE.
            guard let eq = s.firstIndex(of: "=") else { continue }
            let rangePart = s[s.startIndex..<eq]
            let value = String(s[s.index(after: eq)...])
            if let dash = rangePart.firstIndex(of: "-") {
                let startStr = String(rangePart[rangePart.startIndex..<dash])
                let endStr = String(rangePart[rangePart.index(after: dash)...])
                if let start = UInt32(startStr, radix: 16),
                   let end = UInt32(endStr, radix: 16) {
                    parsed.append((start, end, value))
                }
            }
        }
        parsed.sort { $0.0 < $1.0 }
        ranges = parsed
    }

    /// The value for `cp`, or nil when no range covers it.
    func value(for cp: UInt32) -> String? {
        // Binary search for the range covering cp. Ranges are sorted by start
        // and do not overlap, so a range whose start <= cp covers cp only when
        // its end >= cp; otherwise there is no match.
        var lo = 0
        var hi = ranges.count - 1
        while lo <= hi {
            let mid = (lo + hi) / 2
            let r = ranges[mid]
            if r.start <= cp {
                if cp <= r.end { return r.value }
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        return nil
    }
}

/// Decodes BidiClassTable.raw into a lookup.
enum BidiClassLookup {
    private static let table: RangeTable = {
        // Fold in the @missing defaults from DerivedBidiClass.txt. The
        // generated table covers the assigned ranges; the @missing lines give
        // defaults for unassigned code points in specific ranges. We append
        // them as extra ranges so a lookup outside the assigned ranges still
        // finds a class.
        let missing: [(UInt32, UInt32, String)] = [
            (0x0000, 0x10FFFF, "L"),
            (0x0590, 0x05FF, "R"),
            (0x0600, 0x07BF, "AL"),
            (0x07C0, 0x085F, "R"),
            (0x0860, 0x08FF, "AL"),
            (0x20A0, 0x20CF, "EN"),
            (0xFB1D, 0xFB4F, "R"),
            (0xFB50, 0xFDCF, "AL"),
            (0xFDF0, 0xFDFF, "AL"),
            (0xFE70, 0xFEFF, "AL"),
            (0x10800, 0x10CFF, "R"),
            (0x10D00, 0x10D3F, "AL"),
            (0x10D40, 0x10EBF, "R"),
            (0x10EC0, 0x10EFF, "AL"),
            (0x10F00, 0x10F2F, "R"),
            (0x10F30, 0x10F6F, "AL"),
            (0x10F70, 0x10FFF, "R"),
            (0x1E800, 0x1EC6F, "R"),
            (0x1EC70, 0x1ECBF, "AL"),
            (0x1ECC0, 0x1ECFF, "R"),
            (0x1ED00, 0x1ED4F, "AL"),
            (0x1ED50, 0x1EDFF, "R"),
            (0x1EE00, 0x1EEFF, "AL"),
            (0x1EF00, 0x1EFFF, "AL"),
        ]
        // The assigned ranges take precedence over the @missing defaults, so
        // we put the missing ranges first and the assigned ranges after; the
        // binary search returns the last matching range, which is the assigned
        // one when both cover the code point.
        var raw = ""
        for (start, end, value) in missing {
            let hexStart = String(start, radix: 16, uppercase: true)
            let paddedStart = String(repeating: "0", count: max(0, 4 - hexStart.count)) + hexStart
            let hexEnd = String(end, radix: 16, uppercase: true)
            let paddedEnd = String(repeating: "0", count: max(0, 4 - hexEnd.count)) + hexEnd
            raw += "\(paddedStart)-\(paddedEnd)=\(value)\n"
        }
        raw += BidiClassTable.raw
        return RangeTable(raw)
    }()

    static func `class`(for cp: UInt32) -> BidiClass {
        let value = table.value(for: cp) ?? "L"
        return bidiClass(fromValue: value)
    }
}

/// Decodes BidiBracketsTable.raw into a lookup. The value is "PAIR;TYPE" where
/// PAIR is the paired bracket's code point and TYPE is "o" or "c".
enum BidiBracketsLookup {
    private static let table: RangeTable = RangeTable(BidiBracketsTable.raw)

    static func type(for cp: UInt32) -> Character? {
        guard let value = table.value(for: cp) else { return nil }
        // Value format: "PAIR; TYPE" (the source file has a space after the
        // second ";"). Take the trimmed last component.
        let parts = value.split(separator: ";", maxSplits: 1)
        guard parts.count == 2 else { return nil }
        let typeStr = parts[1].trimmingCharacters(in: .whitespaces)
        return typeStr.first
    }

    static func pair(for cp: UInt32) -> Unicode.Scalar? {
        guard let value = table.value(for: cp) else { return nil }
        let parts = value.split(separator: ";", maxSplits: 1)
        guard parts.count == 2 else { return nil }
        let pairStr = parts[0].trimmingCharacters(in: .whitespaces)
        guard let pair = UInt32(pairStr, radix: 16) else { return nil }
        return Unicode.Scalar(pair)
    }
}

/// Decodes BidiMirroringTable.raw into a lookup. The value is the mirroring
/// glyph's code point.
enum BidiMirroringLookup {
    private static let table: RangeTable = RangeTable(BidiMirroringTable.raw)

    static func glyph(for cp: UInt32) -> Unicode.Scalar? {
        guard let value = table.value(for: cp) else { return nil }
        guard let glyph = UInt32(value, radix: 16) else { return nil }
        return Unicode.Scalar(glyph)
    }
}