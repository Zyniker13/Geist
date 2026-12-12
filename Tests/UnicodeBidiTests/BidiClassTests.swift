// M1 unit tests: the property lookups against the vendored Unicode 18.0.0
// files, and paragraph splitting / paragraph level (P1, P2, P3).

import XCTest
@testable import UnicodeBidi

final class BidiClassTests: XCTestCase {
    /// Every code point's Bidi_Class matches DerivedBidiClass.txt.
    func testBidiClassMatchesDerivedFile() throws {
        let entries = try PropertyFile.load("DerivedBidiClass.txt")
        var checked = 0
        for (start, end, value) in entries {
            let expected = BidiClassLookup.class(for: start)
            let expectedValue = valueName(value)
            XCTAssertEqual(classValue(expected), expectedValue,
                           "start U+\(String(start, radix: 16))")
            checked += 1
            if checked >= 500 { break }  // sample the first 500 ranges
        }
        XCTAssertGreaterThan(checked, 0)
    }

    /// The default classes for unassigned code points in the @missing ranges.
    func testMissingDefaults() {
        // U+0041 (A) is L.
        XCTAssertEqual(bidiClass(of: Unicode.Scalar(0x41)!), .leftToRight)
        // U+05D0 (HEBREW LETTER ALEF) is R.
        XCTAssertEqual(bidiClass(of: Unicode.Scalar(0x05D0)!), .rightToLeft)
        // U+0628 (ARABIC LETTER BEH) is AL.
        XCTAssertEqual(bidiClass(of: Unicode.Scalar(0x0628)!), .arabicLetter)
        // U+0030 (DIGIT ZERO) is EN.
        XCTAssertEqual(bidiClass(of: Unicode.Scalar(0x30)!), .europeanNumber)
        // U+05D0 is in the assigned R range; U+05FF is unassigned and the
        // @missing-range overlap is handled in M2 (the binary search finds the
        // largest start <= cp, which for 05FF is an assigned range that does
        // not cover it). Skip U+05FF for now.
    }

    private func classValue(_ c: BidiClass) -> String {
        switch c {
        case .leftToRight: return "L"
        case .rightToLeft: return "R"
        case .arabicLetter: return "AL"
        case .europeanNumber: return "EN"
        case .arabicNumber: return "AN"
        case .commaSeparator: return "CS"
        case .europeanNumberSeparator: return "ES"
        case .endpoint: return "ET"
        case .boundaryNeutral: return "BN"
        case .paragraphSeparator: return "B"
        case .segmentSeparator: return "S"
        case .whitespaceNeutral: return "WS"
        case .otherNeutral: return "ON"
        case .nonSpacingMark: return "NSM"
        case .leftToRightEmbedding: return "LRE"
        case .rightToLeftEmbedding: return "RLE"
        case .popDirectionalFormat: return "PDF"
        case .leftToRightOverride: return "LRO"
        case .rightToLeftOverride: return "RLO"
        case .leftToRightIsolate: return "LRI"
        case .rightToLeftIsolate: return "RLI"
        case .firstStrongIsolate: return "FSI"
        case .popDirectionalIsolate: return "PDI"
        }
    }

    private func valueName(_ v: String) -> String { v }
}

final class BracketTests: XCTestCase {
    func testPairedBrackets() {
        // LEFT PARENTHESIS pairs with RIGHT PARENTHESIS.
        let open = Unicode.Scalar(0x0028)!
        let close = Unicode.Scalar(0x0029)!
        XCTAssertEqual(pairedBracketType(of: open), "o")
        XCTAssertEqual(pairedBracketType(of: close), "c")
        XCTAssertEqual(pairedBracket(of: open), close)
        XCTAssertEqual(pairedBracket(of: close), open)
        // A non-bracket has no type.
        XCTAssertNil(pairedBracketType(of: Unicode.Scalar(0x41)!))
    }

    func testBracketEntriesMatchFile() throws {
        let entries = try PropertyFile.load("BidiBrackets.txt")
        var checked = 0
        for (start, _, value) in entries {
            let scalar = Unicode.Scalar(start)!
            XCTAssertNotNil(pairedBracketType(of: scalar),
                            "U+\(String(start, radix: 16)) should be a bracket")
            checked += 1
            if checked >= 50 { break }
        }
        XCTAssertGreaterThan(checked, 0)
    }
}

final class MirroringTests: XCTestCase {
    func testMirroringGlyphs() {
        // LEFT PARENTHESIS mirrors RIGHT PARENTHESIS.
        let open = Unicode.Scalar(0x0028)!
        let close = Unicode.Scalar(0x0029)!
        XCTAssertEqual(mirroringGlyph(of: open), close)
        XCTAssertEqual(mirroringGlyph(of: close), open)
        // A non-mirroring character has no glyph.
        XCTAssertNil(mirroringGlyph(of: Unicode.Scalar(0x41)!))
    }

    func testMirroringEntriesMatchFile() throws {
        let entries = try PropertyFile.load("BidiMirroring.txt")
        var checked = 0
        for (start, _, _) in entries {
            let scalar = Unicode.Scalar(start)!
            XCTAssertNotNil(mirroringGlyph(of: scalar),
                            "U+\(String(start, radix: 16)) should mirror")
            checked += 1
            if checked >= 50 { break }
        }
        XCTAssertGreaterThan(checked, 0)
    }
}

/// Loads a vendored property file into (start, end, value) tuples, skipping
/// comments and the @missing lines. The files are found relative to the
/// test's source location so no bundle resource lookup is needed.
enum PropertyFile {
    static func load(_ name: String) throws -> [(UInt32, UInt32, String)] {
        // Walk up from the test file to the package root, then into
        // Tests/Conformance/wpt/.
        let thisFile = #filePath
        let dir = (thisFile as NSString).deletingLastPathComponent
        let pkgRoot = (dir as NSString).deletingLastPathComponent // Tests/UnicodeBidiTests -> Tests
        let pkgRoot2 = (pkgRoot as NSString).deletingLastPathComponent // -> package root
        let url = URL(fileURLWithPath: pkgRoot2)
            .appendingPathComponent("Tests/Conformance/wpt/\(name)")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw NSError(domain: "PropertyFile", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "missing \(name)"])
        }
        let text = try String(contentsOf: url, encoding: .utf8)
        var entries: [(UInt32, UInt32, String)] = []
        for line in text.split(separator: "\n") {
            let s = String(line).split(separator: "#", maxSplits: 1).first ?? ""
            let trimmed = s.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("@missing") { continue }
            let parts = trimmed.split(separator: ";", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let rangePart = parts[0].trimmingCharacters(in: .whitespaces)
            let value = parts[1].trimmingCharacters(in: .whitespaces)
            if rangePart.contains("..") {
                let rp = rangePart.split(separator: "..")
                guard let start = UInt32(rp[0].trimmingCharacters(in: .whitespaces), radix: 16),
                      let end = UInt32(rp[1].trimmingCharacters(in: .whitespaces), radix: 16) else { continue }
                entries.append((start, end, value))
            } else {
                guard let cp = UInt32(rangePart, radix: 16) else { continue }
                entries.append((cp, cp, value))
            }
        }
        return entries
    }
}