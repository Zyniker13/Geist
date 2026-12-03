// The URL serializer, per the URL Standard.
//
// M0: minimal. Produces a best-effort serialization from the stored
// components. The full serializer (special-URL rules, default-port
// suppression, opaque paths, etc.) is completed in M2 alongside the parser.

import Foundation

enum Serializer {
    /// Serialize `url` to its `href` form.
    static func serialize(_ url: WebAddress) -> String {
        var s = url.scheme + ":"
        if url.isSpecial {
            s += "//"
            if !url.username.isEmpty || !url.password.isEmpty {
                s += url.username
                if !url.password.isEmpty { s += ":" + url.password }
                s += "@"
            }
            s += url.host
            if !url.port.isEmpty { s += ":" + url.port }
        }
        s += url.path
        if !url.query.isEmpty { s += "?" + url.query }
        if !url.fragment.isEmpty { s += "#" + url.fragment }
        return s
    }

    /// The origin, per the URL Standard's origin rules.
    static func origin(_ url: WebAddress) -> String {
        guard url.isSpecial else { return "null" }
        var s = url.scheme + "://" + url.host
        if !url.port.isEmpty { s += ":" + url.port }
        return s
    }
}
