// Conformance: percent-encoding.json
//
// The WPT test percent-encoding.window.js puts each input in the query of a
// special (https) URL and checks the percent-encoded form. The `utf-8` output
// is the UTF-8 special-query percent-encoding of the input. This test checks
// that against the library's UTF-8 encoder.
//
// The legacy (non-UTF-8) encodings in the file (big5, windows-1252, ...) are
// out of scope for the library, which is UTF-8 only; they are exercised by the
// form-urlencoded parser's charset handling in M5.

import Foundation
import XCTest
import WHATWGURL

private struct PercentEncodingEntry: Decodable {
    let input: String
    let output: [String: String]
}

final class PercentEncodingTests: XCTestCase {
    func testPercentEncodingUTF8() throws {
        let entries: [(index: Int, entry: PercentEncodingEntry)] = try Conformance.loadObjects("percent-encoding.json")
        let expected = try Conformance.loadExpectedFailures()

        var results: [Conformance.CaseResult] = []
        for (index, e) in entries {
            let key = "percent-encoding.json#\(index)"
            guard let want = e.output["utf-8"] else {
                // No utf-8 output: nothing to check.
                results.append(.init(key: key, passed: true, detail: "no utf-8 output"))
                continue
            }
            let got = PercentEncode.encode(e.input, using: .specialQuery)
            results.append(.init(
                key: key,
                passed: got == want,
                detail: got == want ? "ok" : "got \(got.debugDescription), want \(want.debugDescription)"
            ))
        }
        runSuite("percent-encoding.json", expected: expected, cases: results)
    }
}
