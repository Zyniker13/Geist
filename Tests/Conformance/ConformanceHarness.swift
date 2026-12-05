// Conformance harness: loads every vendored WPT case, runs it against the
// library, and reports pass/fail per file. Cases expected to fail are listed
// in `expected-failures.txt` (one `<suite>#<index>: <reason>` per line). The
// harness FAILS if a listed case starts passing (the list only ever shrinks)
// and FAILS if an unlisted case fails.
//
// Suite keys are `<filename>#<objectIndex>` where objectIndex is the 0-based
// index of the JSON object in the file, skipping string (comment) entries.

import Foundation
import XCTest
import WHATWGURL

enum Conformance {
    // MARK: Resource loading

    static func wptURL(_ name: String) -> URL? {
        Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "wpt")
    }

    /// Look up a resource at the bundle root (not in the `wpt` subdirectory).
    static func rootURL(_ name: String) -> URL? {
        Bundle.module.url(forResource: name, withExtension: nil)
    }

    static func loadJSON<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
        guard let url = wptURL(name) else {
            throw HarnessError.missingResource(name)
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(type, from: data)
    }

    static func loadRaw(_ name: String) throws -> Data {
        guard let url = wptURL(name) else { throw HarnessError.missingResource(name) }
        return try Data(contentsOf: url)
    }

    // MARK: Mixed-array loading

    /// A WPT file entry: either a string comment or a JSON object.
    enum WPTEntry<T: Decodable>: Decodable {
        case comment(String)
        case object(T)

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let s = try? c.decode(String.self) {
                self = .comment(s)
            } else {
                self = .object(try c.decode(T.self))
            }
        }
    }

    /// Load the object entries of a WPT file, indexed 0-based over objects
    /// only (string comments are skipped). Returns `(index, entry)` pairs.
    static func loadObjects<T: Decodable>(_ name: String) throws -> [(index: Int, entry: T)] {
        let data = try loadRaw(name)
        let entries = try JSONDecoder().decode([WPTEntry<T>].self, from: data)
        var out: [(index: Int, entry: T)] = []
        var index = 0
        for e in entries {
            if case .object(let o) = e {
                out.append((index, o))
                index += 1
            }
        }
        return out
    }

    // MARK: Expected-failures list

    /// Returns the set of expected-failure keys and a map of key -> reason.
    static func loadExpectedFailures() throws -> (set: Set<String>, reasons: [String: String]) {
        guard let url = rootURL("expected-failures.txt") else {
            // No list: nothing is expected to fail.
            return (Set<String>(), [:])
        }
        let text = try String(contentsOf: url, encoding: .utf8)
        var set = Set<String>()
        var reasons: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            // Format: <key>: <reason>
            if let colon = trimmed.firstIndex(of: ":") {
                let key = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces)
                let reason = String(trimmed[trimmed.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                set.insert(key)
                reasons[key] = reason
            } else {
                set.insert(trimmed)
            }
        }
        return (set, reasons)
    }

    // MARK: Result model

    struct CaseResult {
        let key: String
        let passed: Bool
        let detail: String
    }

    enum HarnessError: Error {
        case missingResource(String)
    }
}

// MARK: - Runner

/// Run a suite of cases, check against the expected-failures list, and
/// record XCTest assertions. Prints a per-file summary line.
func runSuite(
    _ name: String,
    expected: (set: Set<String>, reasons: [String: String]),
    cases: [Conformance.CaseResult]
) {
    var passed = 0
    var failed = 0
    var unexpectedPass = 0
    var unexpectedFail = 0

    for c in cases {
        let isExpectedFail = expected.set.contains(c.key)
        if c.passed {
            passed += 1
            if isExpectedFail {
                // A listed case started passing: the list must shrink.
                unexpectedPass += 1
                XCTFail("\(name): \(c.key) is listed as an expected failure but now passes — remove it from expected-failures.txt. \(c.detail)")
            }
        } else {
            failed += 1
            if !isExpectedFail {
                unexpectedFail += 1
                XCTFail("\(name): \(c.key) failed but is not listed in expected-failures.txt. \(c.detail)")
            }
        }
    }

    print("[conformance] \(name): \(passed) passed, \(failed) failed, \(unexpectedPass) unexpected-pass, \(unexpectedFail) unexpected-fail (of \(cases.count))")

    if ProcessInfo.processInfo.environment["DUMP_FAILURES"] != nil {
        for c in cases where !c.passed {
            print("FAIL \(c.key): \(c.detail)")
        }
    }
}
