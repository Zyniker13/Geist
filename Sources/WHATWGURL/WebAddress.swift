// WebAddress — the main type of swift-url.
//
// A WHATWG URL, value-typed. Parsing follows the URL Standard's basic URL
// parser; serialization follows the URL serializer. This file holds the type
// and its public component accessors. The parser and serializer live in their
// own files (Parser.swift, Serializer.swift) so each stays small.
//
// M0: the parser is a stub that reports failure for every input. It is
// implemented milestone by milestone (M1–M3). The public shape is final so
// the conformance harness and later milestones build on it without churn.

import Foundation

/// A parsed WHATWG URL. Value type, `Hashable`, `Sendable`, `Codable` (as the
/// serialized string). Never uses Foundation's `URL` for parsing.
public struct WebAddress: Hashable, Sendable {
    /// The scheme, without the trailing colon (e.g. `"http"`).
    public var scheme: String
    /// The username, percent-decoded form as stored.
    public var username: String
    /// The password, percent-decoded form as stored.
    public var password: String
    /// The host, serialized (IPv6 in brackets, IPv4 as-is, domain as-is).
    public var host: String
    /// The port, as a string; empty when the port is the scheme's default.
    public var port: String
    /// The path, serialized (leading `/` for special URLs).
    public var path: String
    /// The query, without the leading `?`; empty when there is no query.
    public var query: String
    /// The fragment, without the leading `#`; empty when there is no fragment.
    public var fragment: String
    /// True for the special schemes (http, https, ftp, file, ws, wss).
    public var isSpecial: Bool
    /// True when the scheme is `file`.
    public var isFile: Bool

    // MARK: Parsing

    /// Parse `input` against an optional `base`, per the URL Standard.
    /// Returns `nil` when the input is invalid.
    public init?(_ input: String, base: WebAddress? = nil) {
        let result = Parser.parse(input, base: base)
        guard let url = result.url else { return nil }
        self = url
    }

    /// Parse `input` against an optional `base`, reporting the validation
    /// error name alongside the result. `url` is `nil` on failure; `error`
    /// is `nil` on success.
    public static func parse(_ input: String, base: WebAddress? = nil)
        -> (url: WebAddress?, error: String?)
    {
        let r = Parser.parse(input, base: base)
        return (r.url, r.error)
    }

    // MARK: Serialization

    /// The serialized URL (the `href`).
    public var href: String {
        Serializer.serialize(self)
    }

    /// The origin, per the URL Standard's origin rules.
    public var origin: String {
        Serializer.origin(self)
    }

    // MARK: Component accessors (URLUtils members)

    /// The scheme with its trailing colon (e.g. `"http:"`). Named
    /// `protocolString` because `protocol` is a Swift keyword.
    public var protocolString: String { scheme + ":" }
    /// The host with brackets for IPv6 (same as `host` here).
    public var hostname: String { host }
    /// The path with its leading `/` for special URLs (same as `path`).
    public var pathname: String { path }
    /// The query with its leading `?`; empty string when there is no query.
    public var search: String { query.isEmpty ? "" : "?" + query }
    /// The fragment with its leading `#`; empty string when there is none.
    public var hash: String { fragment.isEmpty ? "" : "#" + fragment }
}
