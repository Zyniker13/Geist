// WebAddress — the main type of swift-url.
//
// A WHATWG URL, value-typed. Parsing follows the URL Standard's basic URL
// parser; serialization follows the URL serializer. This file holds the type
// and its public component accessors. The parser and serializer live in their
// own files (Parser.swift, Serializer.swift) so each stays small.
//
// The type holds the internal structured form (`ParsedURL`) and exposes the
// WHATWG component accessors, each of which serializes from that form. The
// public shape is final so the conformance harness and later milestones build
// on it without churn.

import Foundation

/// A parsed WHATWG URL. Value type, `Hashable`, `Sendable`. Never uses
/// Foundation's `URL` for parsing.
public struct WebAddress: Hashable, Sendable {
    /// The internal structured form. Internal so the public API is the
    /// serialized accessors below.
    let url: ParsedURL

    // MARK: Parsing

    /// Parse `input` against an optional `base`, per the URL Standard.
    /// Returns `nil` when the input is invalid.
    public init?(_ input: String, base: WebAddress? = nil) {
        let result = Parser.parseInternal(input, base: base)
        guard let url = result.url else { return nil }
        self.url = url
    }

    /// Internal: wrap an already-parsed `ParsedURL`.
    init(url: ParsedURL) {
        self.url = url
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
        Serializer.serialize(url)
    }

    /// The origin, per the URL Standard's origin rules.
    public var origin: String {
        Serializer.origin(url)
    }

    // MARK: Component accessors (URLUtils members)

    /// The scheme, without the trailing colon (e.g. `"http"`).
    public var scheme: String { url.scheme }
    /// The username, as stored (percent-encoded).
    public var username: String { url.username }
    /// The password, as stored (percent-encoded).
    public var password: String { url.password }
    /// The host with the port (the WHATWG `host` accessor: host, then `:`
    /// and the port when the port is not the scheme's default).
    public var host: String {
        let h = Serializer.host(url)
        let p = Serializer.port(url)
        return p.isEmpty ? h : h + ":" + p
    }
    /// The host only (the WHATWG `hostname` accessor; IPv6 in brackets).
    public var hostname: String { Serializer.host(url) }
    /// The port as a string; empty when the port is the scheme's default.
    public var port: String { Serializer.port(url) }
    /// The path (the WHATWG `pathname` accessor; leading `/` for special
    /// URLs).
    public var pathname: String { Serializer.path(url) }
    /// The query, without the leading `?`; empty when there is no query.
    public var query: String { url.query ?? "" }
    /// The query with its leading `?`; empty string when there is no query.
    public var search: String {
        guard let q = url.query, !q.isEmpty else { return "" }
        return "?" + q
    }
    /// The fragment, without the leading `#`; empty when there is none.
    public var fragment: String { url.fragment ?? "" }
    /// The fragment with its leading `#`; empty string when there is none.
    public var hash: String {
        guard let f = url.fragment, !f.isEmpty else { return "" }
        return "#" + f
    }
    /// True for the special schemes (http, https, ftp, file, ws, wss).
    public var isSpecial: Bool { url.isSpecial }
    /// True when the scheme is `file`.
    public var isFile: Bool { url.isFile }
    /// The scheme with its trailing colon (e.g. `"http:"`). Named
    /// `protocolString` because `protocol` is a Swift keyword.
    public var protocolString: String { url.scheme + ":" }
}
