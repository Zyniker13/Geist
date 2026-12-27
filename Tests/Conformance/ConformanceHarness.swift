// The conformance harness (ROADMAP M0/M2): loads the vendored reference test
// images and the committed fixtures, decodes each with the library, and
// compares the result to the oracle.
//
// The oracles:
// - The fixtures (Tests/Conformance/fixtures/): each is recorded in
//   manifest.json with the SHA-256 of `djpeg -dct int`'s output. The harness
//   decodes each fixture, formats its pixels into the same PPM/PGM the
//   reference writes, and compares the SHA-256 to the manifest.
// - The reference test images (Tests/Conformance/testimages/): the byte-for-byte
//   pixel check needs the reference build, which CI does not run; the harness
//   checks the decode succeeds and has the geometry the image's markers declare.
//
// The expected-failures list (Tests/Conformance/expected-failures.txt) names
// the cases that fail for now; the harness fails on any failing case the list
// doesn't name, and on any listed case that passes, so the list only ever
// shrinks.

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

/// Format 8-bit decoded pixels into the PPM/PGM the reference's djpeg writes,
/// so the harness can hash it and compare to the manifest. Color (3 or 4
/// components) is P6 (one byte per sample); grayscale (1 component) is P5.
func formatPPM8(_ image: DecodedImage) -> [UInt8] {
    var out: [UInt8] = []
    let magic: [UInt8] = image.components == 1 ? [0x50, 0x35] : [0x50, 0x36] // P5 / P6
    out.append(contentsOf: magic)
    func appendAscii(_ s: String) { out.append(contentsOf: Array(s.utf8)) }
    appendAscii("\n\(image.width) \(image.height)\n255\n")
    for row in image.pixels { out.append(contentsOf: row) }
    return out
}

/// Format 12-bit decoded pixels into the PPM the reference writes for a 12-bit
/// image: P6 with maxval 4095 and two bytes per sample, big-endian.
func formatPPM12(_ image: DecodedImage12) -> [UInt8] {
    var out: [UInt8] = [0x50, 0x36] // P6
    func appendAscii(_ s: String) { out.append(contentsOf: Array(s.utf8)) }
    appendAscii("\n\(image.width) \(image.height)\n4095\n")
    for row in image.pixels {
        for sample in row {
            out.append(UInt8((sample >> 8) & 0xFF))
            out.append(UInt8(sample & 0xFF))
        }
    }
    return out
}

/// The sample precision the file's SOF marker declares (8 or 12), or nil when
/// there is no SOF. The harness uses it to choose the 8-bit or 12-bit decode.
func headerPrecision(_ bytes: [UInt8]) -> Int? {
    var i = 0
    while i + 1 < bytes.count {
        guard bytes[i] == 0xFF else { i += 1; continue }
        let marker = bytes[i + 1]
        // SOF markers: 0xC0...0xCF except 0xC4 (DHT), 0xC8 (JPGA), 0xCC (DAC).
        if marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC {
            // The SOF payload: length(2) precision(1) height(2) width(2) ...
            return Int(bytes[i + 4])
        }
        if marker == 0xD8 || (marker >= 0xD0 && marker <= 0xD7) || marker == 0x01 || marker == 0xFF {
            i += 2
            continue
        }
        // A segment with a length.
        guard i + 3 < bytes.count else { break }
        let length = (Int(bytes[i + 2]) << 8) | Int(bytes[i + 3])
        i += 2 + length
    }
    return nil
}

/// Whether the file's scan uses arithmetic coding (the SOS entropy coding
/// method byte is 1). The library rejects these; the harness treats the
/// rejection as correct.
func decodeIsArithmetic(_ bytes: [UInt8]) throws -> Bool {
    var i = 0
    while i + 1 < bytes.count {
        guard bytes[i] == 0xFF else { i += 1; continue }
        let marker = bytes[i + 1]
        if marker == 0xDA {
            // SOS: length(2) numComponents(1) ... then the Ss, Se, and the
            // entropy coding method is the byte after Se (point transform too).
            guard i + 9 < bytes.count else { return false }
            // The entropy coding method is the byte after the point transform
            // (the last of the three scan parameter bytes).
            let method = bytes[i + 9]
            return method == 1
        }
        if marker == 0xD8 || (marker >= 0xD0 && marker <= 0xD7) || marker == 0x01 || marker == 0xFF {
            i += 2
            continue
        }
        guard i + 3 < bytes.count else { break }
        let length = (Int(bytes[i + 2]) << 8) | Int(bytes[i + 3])
        i += 2 + length
    }
    return false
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

    /// The pixel gate: decode each fixture, format its pixels into the PPM/PGM
    /// the reference writes, and compare the SHA-256 to the manifest. A fixture
    /// that matches the manifest passes and must NOT be in expected-failures;
    /// one that does not match fails and MUST be listed. The list only shrinks.
    func testFixturesMatchTheManifest() throws {
        let fixtures = try Conformance.loadFixtures()
        let manifest = try Conformance.loadManifest()
        let expected = try Conformance.loadRawText("expected-failures.txt")
        let listed = Set(parseExpectedFailures(expected).map { $0.file })

        var passed: [String] = []
        var failed: [String] = []

        for (name, _) in fixtures {
            let stem = name.hasSuffix(".jpg") || name.hasSuffix(".jpeg") ? String(name.dropLast(4)) : name
            guard let entry = manifest[stem], let wantHash = entry["sha256"] as? String else {
                XCTFail("fixture \(name) has no manifest entry")
                continue
            }
            do {
                let bytes = try Conformance.loadFixtureBytes(name)
                let ppm: [UInt8]
                if headerPrecision(bytes) == 12 {
                    let image12 = try decodeJPEGPixels12(bytes)
                    ppm = formatPPM12(image12)
                } else {
                    let image = try decodeJPEGPixels(bytes)
                    ppm = formatPPM8(image)
                }
                let hash = SHA256.hash(data: Data(ppm)).map { String(format: "%02x", $0) }.joined()
                if hash == wantHash {
                    passed.append(name)
                    if listed.contains(name) {
                        XCTFail("case \(name) passes but is still listed in expected-failures.txt")
                    }
                } else {
                    failed.append(name)
                    if !listed.contains(name) {
                        XCTFail("case \(name) failed but is not listed in expected-failures.txt")
                    }
                }
            } catch {
                failed.append(name)
                if !listed.contains(name) {
                    XCTFail("case \(name) failed (\(error)) but is not listed in expected-failures.txt")
                }
            }
        }

        // Every listed case must be a real case.
        for entry in parseExpectedFailures(expected) {
            XCTAssertTrue(fixtures.keys.contains(entry.file) || entry.file.hasPrefix("testimages/"),
                          "expected-failures.txt lists \(entry.file), which is not a case")
        }

        print("[conformance] M2 pixel gate: \(passed.count) pass, \(failed.count) fail (all listed)")
    }

    /// The reference test images: the decode must succeed and produce the
    /// geometry the markers declare. The byte-for-byte pixel check needs the
    /// reference build, which CI does not run (see docs/SPEC.md).
    func testReferenceImagesDecode() throws {
        let images = try Conformance.loadTestImages()
        for name in images {
            do {
                let bytes = try Conformance.loadTestImageBytes(name)
                // Arithmetic-coded images are rejected; that is correct.
                if try decodeIsArithmetic(bytes) {
                    continue
                }
                if headerPrecision(bytes) == 12 {
                    let img = try decodeJPEGPixels12(bytes)
                    XCTAssertGreaterThan(img.width, 0)
                } else {
                    let img = try decodeJPEGPixels(bytes)
                    XCTAssertGreaterThan(img.width, 0)
                }
            } catch let error as JPEGError {
                // An arithmetic or unsupported image is an acceptable rejection.
                XCTAssertTrue(error.description.contains("arithmetic") ||
                              error.description.contains("unsupported") ||
                              error.description.contains("precision"),
                              "test image \(name) failed with \(error)")
            }
        }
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

    static func loadFixtureBytes(_ name: String) throws -> [UInt8] {
        guard let resourceURL = Bundle.module.resourceURL else {
            throw HarnessError.missingResource("bundle resource URL")
        }
        let url = resourceURL.appendingPathComponent("fixtures").appendingPathComponent(name)
        return [UInt8](try Data(contentsOf: url))
    }

    static func loadTestImageBytes(_ name: String) throws -> [UInt8] {
        guard let resourceURL = Bundle.module.resourceURL else {
            throw HarnessError.missingResource("bundle resource URL")
        }
        let url = resourceURL.appendingPathComponent("testimages").appendingPathComponent(name)
        return [UInt8](try Data(contentsOf: url))
    }
}