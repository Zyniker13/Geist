// Percent-encoding, per the URL Standard.
//
// The percent-encode sets and the UTF-8 percent-encode/decode operations.
// These are the building blocks the parser uses to encode each component.
//
// The sets are defined exactly as in the URL Standard's "Percent-encode set"
// section. The legacy (non-UTF-8) query encodings used by the form-urlencoded
// parser's charset handling are built in M5 alongside that parser.

import Foundation

/// A percent-encode set: the code points that must be percent-encoded when
/// encoding a component of a given kind.
public struct PercentEncodeSet: Sendable, Hashable {
    /// The set of code points to encode.
    public let codePoints: Set<Int>

    public init(_ codePoints: Set<Int>) {
        self.codePoints = codePoints
    }

    /// True when `cp` must be encoded by this set.
    public func contains(_ cp: Int) -> Bool {
        codePoints.contains(cp)
    }

    // MARK: Named sets (dot-shorthand access, e.g. `PercentEncode.encode(s, using: .query)`)

    public static let c0Control = PercentEncode.c0Control
    public static let fragment = PercentEncode.fragment
    public static let query = PercentEncode.query
    public static let specialQuery = PercentEncode.specialQuery
    public static let path = PercentEncode.path
    public static let userInfo = PercentEncode.userInfo
    public static let component = PercentEncode.component
    public static let formUrlEncoded = PercentEncode.formUrlEncoded
}

/// The URL Standard's percent-encode sets.
public enum PercentEncode {
    // MARK: Set definitions (per the URL Standard)

    /// The C0 control percent-encode set: C0 controls (U+0000 to U+001F and
    /// U+007F) and all code points greater than U+007E.
    public static let c0Control: PercentEncodeSet = makeSet { cp in
        cp <= 0x1F || cp >= 0x7F
    }

    /// The fragment percent-encode set: the C0 control set and
    /// U+0020 (SPACE), U+0022 ("), U+003C (<), U+003E (>), U+0060 (`).
    public static let fragment: PercentEncodeSet = makeSet { cp in
        c0Control.contains(cp) || [0x20, 0x22, 0x3C, 0x3E, 0x60].contains(cp)
    }

    /// The query percent-encode set: the C0 control set and
    /// U+0020 (SPACE), U+0022 ("), U+0023 (#), U+003C (<), U+003E (>).
    public static let query: PercentEncodeSet = makeSet { cp in
        c0Control.contains(cp) || [0x20, 0x22, 0x23, 0x3C, 0x3E].contains(cp)
    }

    /// The special query percent-encode set: the query set and U+0027 (').
    public static let specialQuery: PercentEncodeSet = makeSet { cp in
        query.contains(cp) || cp == 0x27
    }

    /// The path percent-encode set: the query set and
    /// U+003F (?), U+005E (^), U+0060 (`), U+007B ({), U+007D (}).
    public static let path: PercentEncodeSet = makeSet { cp in
        query.contains(cp) || [0x3F, 0x5E, 0x60, 0x7B, 0x7D].contains(cp)
    }

    /// The userinfo percent-encode set: the path set and
    /// U+002F (/), U+003A (:), U+003B (;), U+003D (=), U+0040 (@),
    /// U+005B ([) to U+005D (]) inclusive, U+007C (|).
    public static let userInfo: PercentEncodeSet = makeSet { cp in
        path.contains(cp)
            || [0x2F, 0x3A, 0x3B, 0x3D, 0x40, 0x5B, 0x5C, 0x5D, 0x7C].contains(cp)
    }

    /// The component percent-encode set: the userinfo set and
    /// U+0024 ($) to U+0026 (&) inclusive, U+002B (+), U+002C (,).
    public static let component: PercentEncodeSet = makeSet { cp in
        userInfo.contains(cp)
            || [0x24, 0x25, 0x26, 0x2B, 0x2C].contains(cp)
    }

    /// The application/x-www-form-urlencoded percent-encode set: the
    /// component set and U+0021 (!), U+0027 (') to U+0029 (RIGHT PARENTHESIS)
    /// inclusive, U+007E (~).
    public static let formUrlEncoded: PercentEncodeSet = makeSet { cp in
        component.contains(cp) || [0x21, 0x27, 0x28, 0x29, 0x7E].contains(cp)
    }

    private static func makeSet(_ predicate: (Int) -> Bool) -> PercentEncodeSet {
        var s = Set<Int>()
        for cp in 0x00...0x10FFFF {
            if predicate(cp) { s.insert(cp) }
        }
        return PercentEncodeSet(s)
    }

    // MARK: UTF-8 percent-encoding

    /// Percent-encode `input` (UTF-8) using `set`. Code points in `set` are
    /// encoded as `%XX` per UTF-8 byte; others pass through.
    public static func encode(_ input: String, using set: PercentEncodeSet) -> String {
        var out = ""
        out.reserveCapacity(input.count)
        for scalar in input.unicodeScalars {
            let cp = Int(scalar.value)
            if set.contains(cp) {
                for byte in utf8Bytes(of: scalar) {
                    out.append("%")
                    out.append(upperHex(Int(byte) >> 4))
                    out.append(upperHex(Int(byte) & 0x0F))
                }
            } else {
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    /// Percent-decode `input`: each `%XX` becomes a byte; the bytes are
    /// interpreted as UTF-8 (invalid sequences become U+FFFD).
    public static func decode(_ input: String) -> String {
        var bytes: [UInt8] = []
        let scalars = Array(input.unicodeScalars)
        var i = 0
        while i < scalars.count {
            let s = scalars[i]
            if s.value == 0x25, i + 2 < scalars.count {
                let h1 = hexValue(scalars[i + 1].value)
                let h2 = hexValue(scalars[i + 2].value)
                if let h1, let h2 {
                    bytes.append(UInt8((h1 << 4) | h2))
                    i += 3
                    continue
                }
            }
            for b in utf8Bytes(of: s) { bytes.append(b) }
            i += 1
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    // MARK: Helpers

    private static func utf8Bytes(of scalar: Unicode.Scalar) -> [UInt8] {
        let s = String(scalar)
        return Array(s.utf8)
    }

    private static func upperHex(_ n: Int) -> Character {
        Array("0123456789ABCDEF")[n]
    }

    private static func hexValue(_ cp: UInt32) -> Int? {
        switch cp {
        case 0x30...0x39: return Int(cp - 0x30)
        case 0x41...0x46: return Int(cp - 0x41 + 10)
        case 0x61...0x66: return Int(cp - 0x61 + 10)
        default: return nil
        }
    }
}
