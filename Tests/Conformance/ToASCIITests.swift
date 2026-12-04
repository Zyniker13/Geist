// Conformance: toascii.json
//
// The WPT toascii.json oracle for IDNA (UTS #46) ToASCII. Each object entry
// has an `input` and an `output`: a string (the expected ASCII form) or null
// (the input must fail). This test checks the library's `DomainToASCII.toASCII`
// against it.
//
// M0: `toASCII` is a stub returning nil, so every non-null case is an expected
// failure and every null case passes. The list only ever shrinks as M1
// implements ToASCII.

import Foundation
import XCTest
import WHATWGURL

private struct ToASCIIEntry: Decodable {
    let input: String
    let output: String?
    let comment: String?
    let urlStandardOnly: Bool?
}

final class ToASCIITests: XCTestCase {
    func testToASCII() throws {
        let entries: [(index: Int, entry: ToASCIIEntry)] = try Conformance.loadObjects("toascii.json")
        let expected = try Conformance.loadExpectedFailures()

        var results: [Conformance.CaseResult] = []
        for (index, e) in entries {
            let key = "toascii.json#\(index)"
            let got = DomainToASCII.toASCII(e.input, isBasicURL: false)
            let passed: Bool
            let detail: String
            if let want = e.output {
                passed = (got == want)
                detail = passed ? "ok" : "got \(got.map { $0.debugDescription } ?? "nil"), want \(want.debugDescription)"
            } else {
                // null output: the input must fail.
                passed = (got == nil)
                detail = passed ? "ok (failed as expected)" : "got \(got!.debugDescription), want failure"
            }
            results.append(.init(key: key, passed: passed, detail: detail))
        }
        runSuite("toascii.json", expected: expected, cases: results)
    }
}
