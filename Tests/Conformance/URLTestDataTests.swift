// Conformance: urltestdata.json
//
// Each object case is parsed (with its `base`, if present) and the resulting
// components are compared to the expected values. A `failure: true` case must
// fail to parse. The `searchParams` field (when present) is the query without
// the leading `?`.

import Foundation
import XCTest
import WHATWGURL

// A single urltestdata case, decoded.
private struct URLTestEntry: Decodable {
    let input: String
    let base: String?
    let failure: Bool?
    let href: String?
    let origin: String?
    let protocolString: String?
    let username: String?
    let password: String?
    let host: String?
    let hostname: String?
    let port: String?
    let pathname: String?
    let search: String?
    let hash: String?
    let searchParams: String?

    private enum CodingKeys: String, CodingKey {
        case input, base, failure, href, origin, username, password, host,
             hostname, port, pathname, search, hash, searchParams
        case protocolString = "protocol"
    }
}

final class URLTestDataTests: XCTestCase {
    func testURLTestData() throws {
        let entries: [(index: Int, entry: URLTestEntry)] = try Conformance.loadObjects("urltestdata.json")
        let expected = try Conformance.loadExpectedFailures()

        var results: [Conformance.CaseResult] = []
        for (index, e) in entries {
            let key = "urltestdata.json#\(index)"
            results.append(runOne(e, key: key))
        }
        runSuite("urltestdata.json", expected: expected, cases: results)
    }

    private func runOne(_ e: URLTestEntry, key: String) -> Conformance.CaseResult {
        // Parse the base first if present.
        var base: WebAddress? = nil
        if let b = e.base, !b.isEmpty {
            base = WebAddress(b)
        }
        let (url, err) = WebAddress.parse(e.input, base: base)

        if e.failure == true {
            // Must fail to parse.
            if url == nil {
                return .init(key: key, passed: true, detail: "expected failure, got failure")
            }
            return .init(key: key, passed: false, detail: "expected failure but parsed: \(url!.href)")
        }

        // Must parse.
        guard let url else {
            return .init(key: key, passed: false, detail: "expected parse, got failure (error: \(err ?? "?"))")
        }

        var problems: [String] = []
        func check(_ got: String, _ want: String?, _ name: String) {
            if let want, got != want {
                problems.append("\(name): got \(got.debugDescription), want \(want.debugDescription)")
            }
        }
        check(url.href, e.href, "href")
        check(url.origin, e.origin, "origin")
        check(url.protocolString, e.protocolString, "protocol")
        check(url.username, e.username, "username")
        check(url.password, e.password, "password")
        check(url.host, e.host, "host")
        check(url.hostname, e.hostname, "hostname")
        check(url.port, e.port, "port")
        check(url.pathname, e.pathname, "pathname")
        check(url.search, e.search, "search")
        check(url.hash, e.hash, "hash")
        if let sp = e.searchParams {
            check(url.query, sp, "searchParams")
        }

        if problems.isEmpty {
            return .init(key: key, passed: true, detail: "ok")
        }
        return .init(key: key, passed: false, detail: problems.joined(separator: "; "))
    }
}
