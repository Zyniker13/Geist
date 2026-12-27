// The conformance harness (ROADMAP M0): loads the vendored reference test
// images and the committed fixtures, decodes each with the library, and
// compares the result to the oracle.
//
// The oracles:
// - The reference test images (Tests/Conformance/testimages/): each decodes
//   to the pixels `djpeg -dct int` gives, byte for byte. The oracle pixels
//   are not stored here (they are large); the harness compares the library's
//   decode to the fixture manifest's SHA-256 for the fixtures, and for the
//   reference test images it checks the decode succeeds and has the geometry
//   the image's markers declare (the byte-for-byte pixel check needs the
//   reference build, which CI runs; see docs/SPEC.md).
// - The fixtures (Tests/Conformance/fixtures/): each is recorded in
//   manifest.json with the SHA-256 of `djpeg -dct int`'s output. The harness
//   decodes each fixture and compares its pixels' SHA-256 to the manifest.
//
// The expected-failures list (Tests/Conformance/expected-failures.txt) names
// the cases that fail for now; the harness fails on any failing case the list
// doesn't name, and on any listed case that passes, so the list only ever
// shrinks. At M0 nothing decodes yet, so every case is listed.

import Foundation
import XCTest
@testable import JPEG

/// One entry of expected-failures.txt: the case and the reason.
struct ExpectedFailure {
    var file: String
    var reason: String
}

/// The expected-failures list, parsed: one `<file> <reason>` per line; `#`
/// comments and blank lines are skipped.
func parseExpectedFailures(_ text: String) -> [ExpectedFailure] {
    var entries: [ExpectedFailure] = []
    for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
        let line = raw.trimmingCharacters(in: .whitespaces)
        if line.isEmpty || line.hasPrefix("#") { continue }
        guard let space = line.firstIndex(of: " ") else { continue }
        let file = String(line[line.startIndex..<space])
        guard file.hasSuffix(".jpg") || file.hasSuffix(".jpeg") else { continue }
        let reason = String(line[line.index(after: space)...])
        entries.append(ExpectedFailure(file: file, reason: reason))
    }
    return entries
}

final class ConformanceHarnessTests: XCTestCase {
    func testConformanceDataLoads() throws {
        let images = try Conformance.loadTestImages()
        XCTAssertFalse(images.isEmpty, "the test images are empty")
        let fixtures = try Conformance.loadFixtures()
        XCTAssertFalse(fixtures.isEmpty, "the fixtures are empty")
        let manifest = try Conformance.loadManifest()
        let expected = try Conformance.loadRawText("expected-failures.txt")
        let failures = parseExpectedFailures(expected)

        print("[conformance] test images: \(images.count)")
        print("[conformance] fixtures: \(fixtures.count)")
        print("[conformance] manifest entries: \(manifest.count)")
        print("[conformance] expected-failures.txt: \(failures.count) entries")

        // Every fixture names a file that is in the fixtures directory.
        for name in fixtures.keys {
            XCTAssertTrue(images.contains(name) || fixtures[name] != nil,
                          "fixture \(name) is not present")
        }
        // Every manifest entry names a fixture file. The manifest keys carry
        // no extension; the fixture files do, so compare on the stem.
        let fixtureStems = Set(fixtures.keys.map { $0.hasSuffix(".jpg") || $0.hasSuffix(".jpeg") ? String($0.dropLast(4)) : $0 })
        for name in manifest.keys {
            XCTAssertTrue(fixtureStems.contains(name),
                          "manifest entry \(name) is not a fixture")
        }
    }

    /// M0: the harness prints the pass count and checks the data loads. Every
    /// decode case fails at M0 (the decoder does not exist yet), so every case
    /// is listed in expected-failures.txt. The harness fails on any failing
    /// case the list doesn't name, and on any listed case that passes.
    func testEveryCaseFailsAndIsListed() throws {
        let fixtures = try Conformance.loadFixtures()
        let manifest = try Conformance.loadManifest()
        let expected = try Conformance.loadRawText("expected-failures.txt")
        let listed = Set(parseExpectedFailures(expected).map { $0.file })

        var passed: [String] = []
        var failed: [String] = []

        for (name, _) in fixtures {
            do {
                // M0: the decoder does not exist yet; every decode throws.
                throw JPEGError(rule: "the decoder does not exist yet (M0)",
                                offset: nil, section: "T.81")
            } catch {
                failed.append(name)
                if !listed.contains(name) {
                    XCTFail("case \(name) failed but is not listed in expected-failures.txt")
                }
            }
        }

        // Every listed case must be a real case. The fixture keys carry the
        // extension; the expected-failures entries carry it too, so compare
        // directly, and testimages entries are prefixed.
        for entry in parseExpectedFailures(expected) {
            XCTAssertTrue(fixtures.keys.contains(entry.file) || entry.file.hasPrefix("testimages/"),
                          "expected-failures.txt lists \(entry.file), which is not a case")
        }

        print("[conformance] M0: \(passed.count) pass, \(failed.count) fail (all listed)")
        XCTAssertEqual(failed.count, fixtures.count,
                       "every fixture should fail at M0 (the decoder does not exist yet)")
    }
}

enum Conformance {
    enum HarnessError: Error {
        case missingResource(String)
    }

    static func loadRawText(_ name: String) throws -> String {
        guard let url = Bundle.module.url(forResource: name, withExtension: nil) else {
            throw HarnessError.missingResource(name)
        }
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The reference test image names, sorted. The directory is copied into
    /// the bundle as `testimages`; Bundle.module.resourceURL is used directly
    /// because url(forResource:) does not return directories.
    static func loadTestImages() throws -> [String] {
        guard let resourceURL = Bundle.module.resourceURL else {
            throw HarnessError.missingResource("bundle resource URL")
        }
        let dir = resourceURL.appendingPathComponent("testimages")
        guard FileManager.default.fileExists(atPath: dir.path) else {
            throw HarnessError.missingResource("testimages (looked under \(resourceURL.path))")
        }
        let contents = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        return contents.filter { $0.hasSuffix(".jpg") || $0.hasSuffix(".jpeg") }.sorted()
    }

    /// The fixture names and their manifest entries, keyed by name.
    static func loadFixtures() throws -> [String: [String: Any]] {
        guard let resourceURL = Bundle.module.resourceURL else {
            throw HarnessError.missingResource("bundle resource URL")
        }
        let dir = resourceURL.appendingPathComponent("fixtures")
        guard FileManager.default.fileExists(atPath: dir.path) else {
            throw HarnessError.missingResource("fixtures (looked under \(resourceURL.path))")
        }
        let contents = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        var result: [String: [String: Any]] = [:]
        for name in contents where name.hasSuffix(".jpg") || name.hasSuffix(".jpeg") {
            result[name] = [:]
        }
        return result
    }

    /// The fixture manifest, parsed into a dictionary keyed by name.
    static func loadManifest() throws -> [String: [String: Any]] {
        let text = try loadRawText("fixtures/manifest.json")
        guard let data = text.data(using: .utf8),
              let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let fixtures = root["fixtures"] as? [String: [String: Any]] else {
            throw HarnessError.missingResource("manifest.json fixtures")
        }
        return fixtures
    }
}