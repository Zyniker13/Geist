// Host miscellaneous: forbidden code points and opaque hosts.
//
// Per the URL Standard, section "Host miscellaneous". A host is either an IP
// literal (IPv4/IPv6) or a domain name. For non-special schemes the host may
// be "opaque": it is not IDNA-processed and is kept as-is, but it must not
// contain a forbidden host code point.

import Foundation

/// Code points that may not appear in a host.
public enum HostCodePoint {
    /// A forbidden host code point: U+0000 NULL, U+0009 TAB, U+000A LF,
    /// U+000D CR, U+0020 SPACE, U+0023 (#), U+002F (/), U+003A (:), U+003C
    /// (<), U+003E (>), U+003F (?), U+0040 (@), U+005B ([), U+005C (\),
    /// U+005D (]), U+005E (^), or U+007C (|).
    public static let forbiddenHost: Set<Character> = [
        "\0", "\t", "\n", "\r", " ", "#", "/", ":", "<", ">", "?", "@",
        "[", "\\", "]", "^", "|",
    ]

    /// A forbidden domain code point is a forbidden host code point, a C0
    /// control (U+0000–U+001F), U+0025 (%), or U+007F DELETE.
    public static func isForbiddenDomain(_ c: Character) -> Bool {
        if forbiddenHost.contains(c) { return true }
        if let a = c.asciiValue {
            if a <= 0x1F { return true }        // C0 controls
            if a == 0x25 { return true }        // %
            if a == 0x7F { return true }        // DELETE
        }
        return false
    }

    /// True when `host` contains a forbidden host code point.
    public static func containsForbiddenHost(_ host: String) -> Bool {
        host.contains { forbiddenHost.contains($0) }
    }

    /// True when `host` contains a forbidden domain code point.
    public static func containsForbiddenDomain(_ host: String) -> Bool {
        host.contains { isForbiddenDomain($0) }
    }
}

/// Whether a host is opaque.
///
/// An opaque host is the host of a URL that is not special. It is not
/// IDNA-processed and is serialized as-is (with percent-encoding applied by
/// the serializer). A host is opaque when the URL is not special and the
/// host is not an IP literal.
public enum OpaqueHost {
    /// True when `host` is an opaque host: the URL is not special and the
    /// host is not an IP literal.
    public static func isOpaque(isSpecial: Bool, host: String) -> Bool {
        if isSpecial { return false }
        // IP literals are never opaque.
        if host.hasPrefix("[") && host.hasSuffix("]") { return false }
        if IPv4.parse(host) != nil { return false }
        return true
    }
}
