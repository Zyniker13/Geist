// Domain (host) handling and IDNA ToASCII.
//
// The URL Standard's "domain to ASCII" operation: for a non-IP host, apply
// IDNA (UTS #46) ToASCII. M0 provides the type and a stub; M1 implements
// ToASCII against the vendored toascii.json.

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
/// M0: stub returning `nil` (not implemented). M1 implements this against the
/// vendored `toascii.json` oracle.
public enum DomainToASCII {
    /// Convert a domain name to its ASCII form. Returns `nil` on failure.
    public static func toASCII(_ input: String) -> String? {
        // M0 stub: not implemented.
        _ = input
        return nil
    }
}
