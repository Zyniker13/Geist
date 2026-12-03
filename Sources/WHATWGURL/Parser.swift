// The basic URL parser, per the URL Standard's state machine.
//
// M0: stub. Reports a failure for every input so the conformance harness has
// something to run against. The real state machine is built in M1–M3, one
// state at a time, each a small separately-tested function.

import Foundation

enum Parser {
    /// Parse `input` against an optional `base`.
    /// Returns `(url, error)`: `url` is `nil` on failure, `error` is the
    /// validation error name (e.g. `"missing-scheme"`) or `nil` on success.
    static func parse(_ input: String, base: WebAddress?)
        -> (url: WebAddress?, error: String?)
    {
        // M0 stub: nothing parses yet.
        return (nil, "not-implemented")
    }
}
