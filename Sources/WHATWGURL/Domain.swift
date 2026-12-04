// Domain (host) handling and IDNA ToASCII.
//
// The URL Standard's "domain to ASCII" operation: for a non-IP host, apply
// IDNA (UTS #46) ToASCII. M2 handles ASCII domains (lowercased, validated);
// non-ASCII domains return nil until M3 implements IDNA against the vendored
// toascii.json and IdnaTestV2.txt oracles.

import Foundation

/// A parsed host, either an IP literal or a domain name.
public enum Domain: Sendable, Hashable {
    /// An IPv4 address (four dotted octets).
    case ipv4(Int, Int, Int, Int)
    /// An IPv6 address (16 bytes).
    case ipv6([UInt8])
    /// A domain name (the raw, not-yet-IDNA'd string).
    case domain(String)

    /// True when this is an IP literal.
    public var isIP: Bool {
        switch self {
        case .ipv4, .ipv6: return true
        case .domain: return false
        }
    }
}

/// IDNA ToASCII, per UTS #46.
///
/// M2: ASCII domains are lowercased and validated; non-ASCII domains return
/// nil (not implemented). M3 implements the full UTS #46 mapping against the
/// vendored `toascii.json` and `IdnaTestV2.txt` oracles.
public enum DomainToASCII {
    /// Convert a domain name to its ASCII form, per the URL Standard's
    /// "domain to ASCII" operation.
    ///
    /// - Parameters:
    ///   - input: The domain name (already lowercased by the parser for
    ///     special URLs; not lowercased for non-special URLs).
    ///   - isBasicURL: True when the URL is special. Affects whether a
    ///     pure-ASCII domain with a dot still goes through IDNA.
    /// - Returns: The ASCII domain, or `nil` on failure (forbidden code
    ///   point, or a non-ASCII domain before M3).
    public static func toASCII(_ input: String, isBasicURL: Bool) -> String? {
        // Step 1: strip and remove leading and trailing C0 control or space.
        var domain = input
        while let f = domain.first, isC0ControlOrSpace(f) { domain.removeFirst() }
        while let l = domain.last, isC0ControlOrSpace(l) { domain.removeLast() }

        // Step 2: a forbidden domain code point is a failure.
        if domain.contains(where: HostCodePoint.isForbiddenDomain) { return nil }

        // Step 3: remove a trailing U+002E (.).
        if domain.hasSuffix(".") { domain.removeLast() }

        // Step 4: a non-ASCII domain needs IDNA (M3).
        if domain.unicodeScalars.contains(where: { $0.value > 0x7E }) { return nil }

        // Step 5: for special URLs, a domain ending in a digit, dot, or
        // hyphen is a failure.
        if isBasicURL {
            if let last = domain.last {
                if let a = last.asciiValue {
                    if (a >= 0x30 && a <= 0x39) || a == 0x2E || a == 0x2D {
                        return nil
                    }
                }
            }
        }

        // Step 6: return the (ASCII) domain.
        return domain
    }

    /// True when `c` is a C0 control (U+0000–U+001F) or a space (U+0020).
    private static func isC0ControlOrSpace(_ c: Character) -> Bool {
        guard let a = c.asciiValue else { return false }
        return a <= 0x20
    }
}
