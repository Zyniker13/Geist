// The URL serializer, per the URL Standard.
//
// M2: the full serializer. Produces the `href` and the component accessors
// (host, port, pathname) from the structured `ParsedURL` form the parser
// builds. Special-URL rules, default-port suppression, and opaque-path
// handling are all implemented here.

import Foundation

enum Serializer {
    // MARK: href

    /// Serialize `url` to its `href` form.
    static func serialize(_ url: ParsedURL) -> String {
        var s = url.scheme + ":"
        let hasAuthority = url.isSpecial || url.host != .empty
            || !url.username.isEmpty || !url.password.isEmpty
        if hasAuthority {
            s += "//"
            if !url.username.isEmpty || !url.password.isEmpty {
                s += url.username
                if !url.password.isEmpty { s += ":" + url.password }
                s += "@"
            }
            s += host(url)
            let p = port(url)
            if !p.isEmpty { s += ":" + p }
        }
        s += path(url)
        if let q = url.query { s += "?" + q }
        if let f = url.fragment { s += "#" + f }
        return s
    }

    // MARK: origin

    /// The origin, per the URL Standard's origin rules.
    static func origin(_ url: ParsedURL) -> String {
        guard url.isSpecial else { return "null" }
        var s = url.scheme + "://" + host(url)
        let p = port(url)
        if !p.isEmpty { s += ":" + p }
        return s
    }

    // MARK: component accessors

    /// The host only (the WHATWG `hostname` accessor; IPv6 in brackets).
    static func host(_ url: ParsedURL) -> String {
        switch url.host {
        case .empty:
            return ""
        case .ipv4(let v):
            return IPv4.serialize(v)
        case .ipv6(let pieces):
            return "[" + IPv6.serialize(IPv6.Address(pieces)) + "]"
        case .domain(let d):
            return d
        }
    }

    /// The port as a string; empty when the port is the scheme's default
    /// (special URLs only). Non-special URLs always keep their port.
    static func port(_ url: ParsedURL) -> String {
        guard let p = url.port else { return "" }
        if url.isSpecial, let def = Parser.defaultPort(for: url.scheme), p == def {
            return ""
        }
        return String(p)
    }

    /// The path (the WHATWG `pathname` accessor). Special URLs always have a
    /// leading `/`; the parser stores the first segment as `""` for them, so
    /// joining with `/` reproduces it.
    static func path(_ url: ParsedURL) -> String {
        if url.isSpecial {
            // Special URLs always have a leading "/". The parser stores the
            // first segment as "", so joining with "/" and prepending the
            // slash reproduces the spec shape (empty path -> "/").
            guard let first = url.path.first else { return "/" }
            let rest = url.path.dropFirst().joined(separator: "/")
            return "/" + rest
        }
        return url.path.joined(separator: "/")
    }
}
