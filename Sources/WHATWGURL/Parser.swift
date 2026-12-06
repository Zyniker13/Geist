// The basic URL parser, per the URL Standard's state machine.
//
// The parser walks the input character by character, transitioning between
// states exactly as the standard defines. Each state is a small block in the
// main loop; the host, path, and query sub-operations are separate functions.
//
// M2: full state machine for schemes, special schemes, credentials, hosts
// (IPv4, IPv6, domain, opaque), paths with `.`/`..` segments, Windows drive
// letters for `file:`, queries, fragments, and base URLs. IDNA (ToASCII) for
// non-ASCII domains is M3; until then non-ASCII domains in special URLs
// return nil.

import Foundation

// MARK: - Parsed URL (internal)

/// The internal representation of a parsed URL, before wrapping in
/// `WebAddress`. Held by the parser and serializer.
struct ParsedURL: Sendable, Hashable {
    var scheme: String = ""
    var isSpecial: Bool = false
    var isFile: Bool = false
    var isCannotBeABase: Bool = false
    var username: String = ""
    var password: String = ""
    var host: HostValue = .empty
    var port: Int? = nil
    var path: [String] = []
    var query: String? = nil
    var fragment: String? = nil

    /// True when the URL has a host (special or non-special with `//`).
    var hasHost: Bool {
        switch host {
        case .empty: return false
        default: return true
        }
    }

    /// "Shorten" the path (URL Standard): remove the last item, and if the
    /// path is still non-empty and its last item is the empty string, remove
    /// that too. Used by the relative state to drop the base's last segment.
    mutating func shortenPath() {
        guard !path.isEmpty else { return }
        path.removeLast()
        if !path.isEmpty, path.last == "" {
            path.removeLast()
        }
    }
}

/// The host of a parsed URL.
enum HostValue: Sendable, Hashable {
    case empty
    case ipv4(Int)
    case ipv6([UInt16])
    case domain(String)
}

// MARK: - Parser states

enum ParserState: Sendable {
    case schemeStart
    case scheme
    case noScheme
    case specialRelativeOrAuthority
    case authority
    case host
    case hostname
    case hostPortStart
    case hostPort
    case path
    case file
    case fileSlash
    case fileHost
    case relativeSlash
    case relative
    case query
    case fragment
}

// MARK: - Parser

enum Parser {
    /// Parse `input` against an optional `base`.
    /// Returns `(url, error)`: `url` is `nil` on failure, `error` is the
    /// validation error name or `nil` on success.
    static func parse(_ input: String, base: WebAddress?)
        -> (url: WebAddress?, error: String?)
    {
        let result = parseInternal(input, base: base)
        if let url = result.url {
            return (WebAddress(url: url), nil)
        }
        return (nil, result.error)
    }

    /// Parse and return the internal `ParsedURL` directly.
    static func parseInternal(_ input: String, base: WebAddress?)
        -> (url: ParsedURL?, error: String?)
    {
        // Use the base URL's internal form directly.
        let baseParsed: ParsedURL? = base?.url

        // Remove all tab (0x09), LF (0x0A) and CR (0x0D) from the input.
        var chars = Array(input)
        chars.removeAll { $0 == "\t" || $0 == "\n" || $0 == "\r" }
        // Remove the leading and trailing C0 control or space from input.
        while let f = chars.first, isC0ControlOrSpace(f) { chars.removeFirst() }
        while let l = chars.last, isC0ControlOrSpace(l) { chars.removeLast() }

        var url = ParsedURL()
        var state: ParserState = .schemeStart
        var pointer = 0
        var buffer = ""
        var bufferHasForbiddenHost = false

        func c() -> Character? { pointer < chars.count ? chars[pointer] : nil }
        func advance() { pointer += 1 }

        // Copy the base URL's components.
        if let b = baseParsed {
            url.scheme = b.scheme
            url.isSpecial = b.isSpecial
            url.isFile = b.isFile
            url.username = b.username
            url.password = b.password
            url.host = b.host
            url.port = b.port
            url.path = b.path
            url.query = b.query
            url.fragment = nil
        }

        // If input is empty and base is present, copy the base and return.
        if chars.isEmpty {
            if baseParsed != nil {
                return (url, nil)
            }
            return (nil, "empty-input")
        }

        func flushPathSegment() {
            // For non-special URLs (opaque paths), the buffer is copied verbatim —
            // opaque paths are not percent-encoded per the URL Standard. For special
            // URLs, encode with the path percent-encode set.
            let seg = url.isSpecial ? PercentEncode.encode(buffer, using: .path) : buffer
            buffer = ""
            if seg == "." { return }
            if seg == ".." {
                // Pop the last segment (the parent); the ".." itself is discarded.
                if !url.path.isEmpty && url.path.last != "" {
                    url.path.removeLast()
                }
                return
            }
            url.path.append(seg)
        }

        parseLoop: while true {
            let ch = c()

            switch state {
            case .schemeStart:
                if let ch, ch.isASCIILetter {
                    buffer = String(ch)
                    state = .scheme
                    advance()
                } else {
                    state = .noScheme
                    continue
                }

            case .scheme:
                if let ch, ch.isASCIIAlpha || (ch >= "0" && ch <= "9")
                    || ch == "+" || ch == "-" || ch == "." {
                    buffer.append(ch)
                    advance()
                } else if ch == ":" {
                    let lower = buffer.lowercased()
                    // An explicit scheme means the URL is absolute:
                    // reset from any inherited base components.
                    url = ParsedURL()
                    url.scheme = lower
                    url.isCannotBeABase = false
                    if isSpecialScheme(lower) {
                        url.isSpecial = true
                        if lower == "file" {
                            url.isFile = true
                            state = .file
                            buffer = ""
                            advance()
                        } else {
                            state = .specialRelativeOrAuthority
                            buffer = ""
                            advance()
                        }
                    } else {
                        url.isSpecial = false
                        // Check for "://"
                        if pointer + 2 < chars.count
                            && chars[pointer + 1] == "/"
                            && chars[pointer + 2] == "/" {
                            pointer += 2
                            state = .authority
                        } else {
                            // Cannot-be-a-base URL.
                            url.isCannotBeABase = true
                            state = .path
                        }
                        buffer = ""
                        advance()
                    }
                } else {
                    // Not a scheme char and not ":".
                    // Per spec: set buffer to empty, state to no scheme,
                    // and start over from the first code point in input.
                    buffer = ""
                    state = .noScheme
                    pointer = 0
                }

            case .noScheme:
                // No-scheme state (URL Standard).
                if baseParsed == nil || (baseParsed?.isCannotBeABase == true && ch != "#") {
                    // missing-scheme-non-relative-URL: return failure.
                    return (nil, "missing-scheme")
                }
                if let b = baseParsed, b.isCannotBeABase {
                    // base has an opaque path and c is "#".
                    url.scheme = b.scheme
                    url.path = b.path
                    url.query = b.query
                    url.fragment = ""
                    state = .fragment
                    advance()
                } else if let b = baseParsed, b.scheme == "file" {
                    // base's scheme is "file": go to file state, re-read c.
                    state = .file
                    // decrease pointer by 1 (re-read c): do not advance.
                } else {
                    // base's scheme is not "file": go to relative state, re-read c.
                    state = .relative
                    // decrease pointer by 1 (re-read c): do not advance.
                }

            case .specialRelativeOrAuthority:
                if url.isFile {
                    if ch == "/" || ch == "\\" {
                        state = .fileSlash
                        advance()
                    } else {
                        state = .file
                    }
                } else if ch == "/" && pointer + 1 < chars.count && chars[pointer + 1] == "/" {
                    pointer += 1
                    state = .authority
                    advance()
                } else if ch == "/" {
                    state = .authority
                    advance()
                } else if ch == "\\" {
                    state = .authority
                    advance()
                } else {
                    state = .authority
                    continue
                }

            case .authority:
                if ch == "#" {
                    if !buffer.isEmpty {
                        if let err = parseHost(buffer, into: &url) {
                            return (nil, err)
                        }
                        buffer = ""
                    }
                    url.fragment = ""
                    state = .fragment
                    advance()
                } else if let ch, ch == "@" {
                    if bufferHasForbiddenHost {
                        return (nil, "forbidden-host-code-point")
                    }
                    let parts = splitBufferOnFirstColon(buffer)
                    url.username = PercentEncode.encode(parts.0, using: .userInfo)
                    url.password = PercentEncode.encode(parts.1, using: .userInfo)
                    buffer = ""
                    state = .host
                    advance()
                } else if let ch, ch == "/" || ch == "\\" || ch == "?" || ch == "#" {
                    if !buffer.isEmpty {
                        // Split on last ":" to separate host from port.
                        if let colonIdx = buffer.lastIndex(of: ":") {
                            let hostPart = String(buffer[..<colonIdx])
                            let portPart = String(buffer[buffer.index(after: colonIdx)...])
                            if let err = parseHost(hostPart, into: &url) {
                                return (nil, err)
                            }
                            if !portPart.isEmpty {
                                if let p = Int(portPart) {
                                    if p > 65535 {
                                        return (nil, "port-out-of-range")
                                    }
                                    url.port = p
                                } else {
                                    return (nil, "invalid-port")
                                }
                            }
                        } else {
                            if let err = parseHost(buffer, into: &url) {
                                return (nil, err)
                            }
                        }
                        buffer = ""
                    }
                    if ch == "/" || ch == "\\" {
                        state = .path
                        url.path.append("")
                    } else if ch == "?" {
                        url.query = ""
                        state = .query
                    } else {
                        url.fragment = ""
                        state = .fragment
                    }
                    advance()
                } else if let ch {
                    buffer.append(ch)
                    advance()
                } else {
                    // EOF: parse the host.
                    if let err = parseHost(buffer, into: &url) {
                        return (nil, err)
                    }
                    buffer = ""
                    break parseLoop
                }

            case .host:
                if ch == ":" {
                    if buffer.hasPrefix("[") {
                        // IPv6.
                        let inner = String(buffer.dropFirst().dropLast())
                        guard let addr = IPv6.parse(inner) else {
                            return (nil, "invalid-ipv6")
                        }
                        url.host = .ipv6(addr.pieces)
                        buffer = ""
                        state = .hostPortStart
                        advance()
                    } else {
                        // Not IPv6: parse the host, then this is a port.
                        if let err = parseHost(buffer, into: &url) {
                            return (nil, err)
                        }
                        buffer = ""
                        state = .hostPortStart
                        advance()
                    }
                } else if ch == "@" {
                    if bufferHasForbiddenHost {
                        return (nil, "forbidden-host-code-point")
                    }
                    let parts = splitBufferOnFirstColon(buffer)
                    url.username = PercentEncode.encode(parts.0, using: .userInfo)
                    url.password = PercentEncode.encode(parts.1, using: .userInfo)
                    buffer = ""
                    state = .hostname
                    advance()
                } else if let ch, ch == "/" || ch == "\\" || ch == "?" || ch == "#" {
                    // Parse the host.
                    if let err = parseHost(buffer, into: &url) {
                        return (nil, err)
                    }
                    buffer = ""
                    if ch == "/" || ch == "\\" {
                        state = .path
                        url.path.append("")
                    } else if ch == "?" {
                        url.query = ""
                        state = .query
                    } else {
                        url.fragment = ""
                        state = .fragment
                    }
                    advance()
                } else if let ch {
                    if isForbiddenHostCodePoint(ch) {
                        bufferHasForbiddenHost = true
                    }
                    buffer.append(ch)
                    advance()
                } else {
                    // EOF.
                    if let err = parseHost(buffer, into: &url) {
                        return (nil, err)
                    }
                    buffer = ""
                    break parseLoop
                }

            case .hostname:
                if ch == ":" {
                    if buffer.hasPrefix("[") {
                        // IPv6.
                        let inner = String(buffer.dropFirst().dropLast())
                        guard let addr = IPv6.parse(inner) else {
                            return (nil, "invalid-ipv6")
                        }
                        url.host = .ipv6(addr.pieces)
                        buffer = ""
                        state = .hostPortStart
                        advance()
                    } else {
                        if let err = parseHost(buffer, into: &url) {
                            return (nil, err)
                        }
                        buffer = ""
                        state = .hostPortStart
                        advance()
                    }
                } else if ch == "@" {
                    if bufferHasForbiddenHost {
                        return (nil, "forbidden-host-code-point")
                    }
                    let parts = splitBufferOnFirstColon(buffer)
                    url.username = PercentEncode.encode(parts.0, using: .userInfo)
                    url.password = PercentEncode.encode(parts.1, using: .userInfo)
                    buffer = ""
                    state = .host
                    advance()
                } else if let ch, ch == "/" || ch == "\\" || ch == "?" || ch == "#" {
                    if let err = parseHost(buffer, into: &url) {
                        return (nil, err)
                    }
                    buffer = ""
                    if ch == "/" || ch == "\\" {
                        state = .path
                        url.path.append("")
                    } else if ch == "?" {
                        url.query = ""
                        state = .query
                    } else {
                        url.fragment = ""
                        state = .fragment
                    }
                    advance()
                } else if let ch {
                    if isForbiddenHostCodePoint(ch) {
                        bufferHasForbiddenHost = true
                    }
                    buffer.append(ch)
                    advance()
                } else {
                    // EOF.
                    if let err = parseHost(buffer, into: &url) {
                        return (nil, err)
                    }
                    buffer = ""
                    break parseLoop
                }

            case .hostPortStart:
                if let ch, ch.isASCIIDigit
                    || (url.isSpecial && ch == "*") {
                    state = .hostPort
                    if ch == "*" { continue }
                    buffer = String(ch)
                    advance()
                } else {
                    state = .path
                }

            case .hostPort:
                if let ch, ch.isASCIIDigit {
                    buffer.append(ch)
                    advance()
                } else if ch == "@" || ch == "/" || ch == "\\"
                    || ch == "?" || ch == "#" || ch == nil {
                    if !buffer.isEmpty {
                        let p = Int(buffer)!
                        if p > 65535 {
                            return (nil, "port-out-of-range")
                        }
                        url.port = p
                    }
                    buffer = ""
                    if ch == "@" {
                        // Re-process as authority.
                        state = .authority
                    } else if ch == nil {
                        // EOF: done.
                        break parseLoop
                    } else {
                        state = .path
                    }
                } else {
                    return (nil, "invalid-port")
                }

            case .file:
                if let ch, ch != "/" && ch != "\\" && ch != "?" && ch != "#" {
                    // Per spec: not /, \, ?, # → path state, re-read c (no advance).
                    state = .path
                    continue
                }
                if let ch, ch == "/" || ch == "\\" || ch == "?" || ch == "#" {
                    if url.isSpecial && (buffer == "localhost" || buffer == "LOCALHOST") {
                        buffer = ""
                    }
                    url.host = .domain(buffer)
                    buffer = ""
                    if ch == "?" {
                        url.query = ""
                        state = .query
                    } else if ch == "#" {
                        url.fragment = ""
                        state = .fragment
                    } else {
                        state = .path
                        url.path.append("")
                    }
                    advance()
                } else if let ch {
                    buffer.append(ch)
                    advance()
                } else {
                    // EOF.
                    if url.isSpecial && (buffer == "localhost" || buffer == "LOCALHOST") {
                        buffer = ""
                    }
                    url.host = .domain(buffer)
                    buffer = ""
                    break parseLoop
                }

            case .fileSlash:
                if let ch, ch == "/" || ch == "\\" {
                    state = .path
                    url.path.append("")
                    advance()
                } else {
                    state = .path
                    if ch == nil {
                        url.path.append("")
                        break parseLoop
                    }
                    if let c = ch, c != "?" && c != "#" {
                        buffer = String(c)
                    }
                    advance()
                }

            case .fileHost:
                if let ch, ch == "/" || ch == "\\" || ch == "?" || ch == "#" {
                    if !buffer.isEmpty {
                        if url.isSpecial && (buffer == "localhost" || buffer == "LOCALHOST") {
                            buffer = ""
                        }
                        url.host = .domain(buffer)
                        buffer = ""
                    }
                    state = .path
                    url.path.append("")
                    if ch == "?" {
                        url.query = ""
                        state = .query
                    } else if ch == "#" {
                        url.fragment = ""
                        state = .fragment
                    }
                    advance()
                } else if let ch, ch == "|", buffer.count == 1, buffer.first!.isASCIILetter {
                    buffer.append(":")
                    url.path.append(buffer)
                    buffer = ""
                    state = .path
                    advance()
                } else if let ch {
                    if isForbiddenHostCodePoint(ch) {
                        bufferHasForbiddenHost = true
                    }
                    buffer.append(ch)
                    advance()
                } else {
                    if !buffer.isEmpty {
                        if url.isSpecial && (buffer == "localhost" || buffer == "LOCALHOST") {
                            buffer = ""
                        }
                        url.host = .domain(buffer)
                    }
                    buffer = ""
                    break parseLoop
                }

            case .relativeSlash:
                if url.isSpecial && (c() == "/" || c() == "\\") {
                    url.path = []
                    if pointer + 1 < chars.count && (chars[pointer + 1] == "/" || chars[pointer + 1] == "\\") {
                        state = .authority
                        buffer = ""
                        advance()
                    } else {
                        state = .path
                    }
                } else if url.isSpecial {
                    url.path = []
                    state = .authority
                    buffer = ""
                } else {
                    if let b = baseParsed {
                        url.username = b.username
                        url.password = b.password
                        url.host = b.host
                        url.port = b.port
                    }
                    state = .path
                    // Do not advance; re-read c in path state (per spec, decrease pointer by 1).
                }

            case .path:
                if let ch, ch == "/" || ch == "\\" {
                    // Flush buffer (even if empty) to end the current segment.
                    flushPathSegment()
                    advance()
                } else if ch == "?" {
                    flushPathSegment()
                    url.query = ""
                    state = .query
                    advance()
                } else if ch == "#" {
                    flushPathSegment()
                    url.fragment = ""
                    state = .fragment
                    advance()
                } else if let ch {
                    buffer.append(ch)
                    advance()
                } else {
                    // EOF: flush buffer.
                    flushPathSegment()
                    break parseLoop
                }

            case .relative:
                // Relative state (URL Standard).
                // Assert: base's scheme is not "file".
                // Set url's scheme to base's scheme (already done at entry).
                if let ch, ch == "/" || (url.isSpecial && ch == "\\") {
                    // Set state to relative slash state.
                    state = .relativeSlash
                } else if let ch, ch == "?" {
                    // Set url's query to the empty string, and state to query state.
                    url.query = ""
                    state = .query
                    advance()
                } else if let ch, ch == "#" {
                    // Set url's fragment to the empty string and state to fragment state.
                    url.fragment = ""
                    state = .fragment
                    advance()
                } else if let ch {
                    // c is not EOF:
                    // Set url's query to null.
                    url.query = nil
                    // Shorten url's path (remove last item).
                    if !url.path.isEmpty {
                        url.path.removeLast()
                    }
                    // Set state to path state and decrease pointer by 1.
                    // In this implementation, "decrease pointer by 1" means
                    // do not advance (the loop has no auto-increment).
                    state = .path
                } else {
                    // c is EOF: do nothing.
                    break parseLoop
                }

            case .query:
                if ch == "#" {
                    // Flush query buffer.
                    let set: PercentEncodeSet = url.isSpecial ? .specialQuery : .query
                    url.query = PercentEncode.encode(buffer, using: set)
                    buffer = ""
                    url.fragment = ""
                    state = .fragment
                    advance()
                } else if ch == nil {
                    // EOF: flush.
                    let set: PercentEncodeSet = url.isSpecial ? .specialQuery : .query
                    url.query = PercentEncode.encode(buffer, using: set)
                    buffer = ""
                    break parseLoop
                } else if let ch {
                    buffer.append(ch)
                    advance()
                }

            case .fragment:
                if ch == nil {
                    // EOF: flush.
                    url.fragment = PercentEncode.encode(buffer, using: .fragment)
                    buffer = ""
                    break parseLoop
                } else if let ch {
                    buffer.append(ch)
                    advance()
                }
            }
        }

        // After the loop, flush any remaining buffer.
        if !buffer.isEmpty {
            switch state {
            case .query:
                let set: PercentEncodeSet = url.isSpecial ? .specialQuery : .query
                url.query = PercentEncode.encode(buffer, using: set)
            case .fragment:
                url.fragment = PercentEncode.encode(buffer, using: .fragment)
            case .path, .relative:
                url.path.append(buffer)
            default:
                break
            }
        }

        // If the URL is special and has no path, add an empty path.
        if url.isSpecial && url.path.isEmpty {
            url.path = [""]
        }

        return (url, nil)
    }

    // MARK: - Host parsing

    /// Parse the host buffer into the URL's host.
    private static func parseHost(_ buffer: String, into url: inout ParsedURL) -> String? {
        if buffer.isEmpty {
            if url.isSpecial {
                return "empty-host"
            }
            return nil
        }

        // IPv6.
        if buffer.hasPrefix("[") && buffer.hasSuffix("]") {
            let inner = String(buffer.dropFirst().dropLast())
            guard let addr = IPv6.parse(inner) else {
                return "invalid-ipv6"
            }
            url.host = .ipv6(addr.pieces)
            return nil
        }

        if url.isSpecial {
            // Special URLs: try IPv4 first. If it succeeds, use it.
            if let ipv4 = IPv4.parse(buffer) {
                url.host = .ipv4(ipv4)
                return nil
            }
            // IPv4 failed. If it's a domain, domain-to-ASCII. Else failure.
            if isDomain(buffer) {
                let domain = DomainToASCII.toASCII(buffer, isBasicURL: true)
                if let domain {
                    url.host = .domain(domain)
                    return nil
                }
                return "invalid-host"
            }
            return "invalid-host"
        } else {
            // Non-special: domain-to-ASCII (or opaque).
            let domain = DomainToASCII.toASCII(buffer, isBasicURL: false)
            if let domain {
                url.host = .domain(domain)
                return nil
            }
            return "invalid-host"
        }
    }

    /// True when `buffer` is a domain (not a pure numeric IPv4 form).
    /// A string is a domain if it contains at least one dot-separated part
    /// that is not a valid number (per the IPv4 number parser).
    private static func isDomain(_ buffer: String) -> Bool {
        var parts = strictlySplit(buffer, on: ".")
        if parts.last == "" && parts.count > 1 {
            parts.removeLast()
        }
        for part in parts {
            if IPv4.parseNumber(part) == nil {
                return true
            }
        }
        return false
    }

    /// Infra's "strictly split": split on the separator, keeping empty parts.
    private static func strictlySplit(_ s: String, on sep: Character) -> [String] {
        var out: [String] = []
        var current = ""
        for ch in s {
            if ch == sep {
                out.append(current)
                current = ""
            } else {
                current.append(ch)
            }
        }
        out.append(current)
        return out
    }

    // MARK: - Helpers

    /// True when `scheme` is a special scheme.
    static func isSpecialScheme(_ scheme: String) -> Bool {
        switch scheme {
        case "http", "https", "ftp", "file", "ws", "wss":
            return true
        default:
            return false
        }
    }

    /// The default port for a special scheme, or `nil`.
    static func defaultPort(for scheme: String) -> Int? {
        switch scheme {
        case "http", "ws": return 80
        case "https", "wss": return 443
        case "ftp": return 21
        default: return nil
        }
    }

    /// True when `c` is a C0 control (U+0000–U+001F) or a space (U+0020).
    private static func isC0ControlOrSpace(_ c: Character) -> Bool {
        guard let a = c.asciiValue else { return false }
        return a <= 0x20
    }

    /// True when `c` is a forbidden host code point.
    private static func isForbiddenHostCodePoint(_ c: Character) -> Bool {
        HostCodePoint.forbiddenHost.contains(c)
    }

    /// True when `c` must be percent-encoded by the C0 control set.
    private static func isC0ControlPercentEncode(_ c: Character?) -> Bool {
        guard let c else { return false }
        guard let a = c.asciiValue else { return true }
        return a <= 0x1F || a >= 0x7F
    }

    /// Split `buffer` on the first `:` into `(username, password)`.
    private static func splitBufferOnFirstColon(_ buffer: String) -> (String, String) {
        if let idx = buffer.firstIndex(of: ":") {
            return (String(buffer[..<idx]), String(buffer[buffer.index(after: idx)...]))
        }
        return (buffer, "")
    }
}

// MARK: - Character helpers

private extension Character {
    var isASCIILetter: Bool {
        guard let a = asciiValue else { return false }
        return (a >= 0x41 && a <= 0x5A) || (a >= 0x61 && a <= 0x7A)
    }
    var isASCIIAlpha: Bool { isASCIILetter }
    var isASCIIDigit: Bool {
        guard let a = asciiValue else { return false }
        return a >= 0x30 && a <= 0x39
    }
}
