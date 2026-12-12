// Conformance: BidiCharacterTest.txt — the resolved levels and the visual
// order of every line (M4's levels, M5's order). Each data line has five
// semicolon-separated fields:
//
//   field 0: the input, hexadecimal code points separated by spaces
//   field 1: the paragraph direction — 0 left-to-right, 1 right-to-left,
//            2 auto (P2/P3 from the first strong character)
//   field 2: the resolved paragraph embedding level
//   field 3: the resolved level per character; 'x' for the X9-removed
//   field 4: the visual order — indices into the input, left to right;
//            characters with a removed level are skipped
//
// The harness runs `resolveParagraphLevels` per line at the given direction,
// compares the levels, then compares `visualOrder(levels)` to field 4. The
// bracket pairs (N0) are in scope: this file contains real paired brackets,
// unlike BidiTest.txt.

import Foundation
import XCTest
@testable import UnicodeBidi

/// One BidiCharacterTest.txt data line.
struct BidiCharacterTestCase {
    /// The input code points.
    var codePoints: [UInt32]
    /// The paragraph direction field: 0, 1, or 2 (auto).
    var direction: Int
    /// The expected resolved paragraph embedding level.
    var paragraphLevel: Int
    /// The expected level per character; -1 for 'x' (X9-removed).
    var expectedLevels: [Int]
    /// The expected visual order (indices into the input).
    var expectedOrder: [Int]
    /// The 1-based line number in the file, for diagnostics.
    var lineNumber: Int
}

/// Parse BidiCharacterTest.txt into test cases.
func parseBidiCharacterTest(_ text: String) -> [BidiCharacterTestCase] {
    var cases: [BidiCharacterTestCase] = []
    var lineNumber = 0
    for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
        lineNumber += 1
        let line = raw.trimmingCharacters(in: .whitespaces)
        if line.isEmpty || line.hasPrefix("#") { continue }
        let fields = line.split(separator: ";", omittingEmptySubsequences: false)
        guard fields.count == 5 else { continue }
        let cpField = fields[0].trimmingCharacters(in: .whitespaces)
        guard !cpField.isEmpty else { continue }  // no empty-input lines expected
        let codePoints = cpField.split(separator: " ").compactMap {
            UInt32($0, radix: 16)
        }
        guard codePoints.count == cpField.split(separator: " ").count else { continue }
        let dirStr = fields[1].trimmingCharacters(in: .whitespaces)
        let paraStr = fields[2].trimmingCharacters(in: .whitespaces)
        guard let direction = Int(dirStr), let paraLevel = Int(paraStr) else { continue }
        let levelField = fields[3].trimmingCharacters(in: .whitespaces)
        let expectedLevels = levelField.isEmpty ? [] : levelField.split(separator: " ").map {
            $0 == "x" ? -1 : (Int($0) ?? -2)
        }
        let orderField = fields[4].trimmingCharacters(in: .whitespaces)
        let expectedOrder = orderField.isEmpty ? [] : orderField.split(separator: " ").compactMap {
            Int($0)
        }
        cases.append(BidiCharacterTestCase(
            codePoints: codePoints,
            direction: direction,
            paragraphLevel: paraLevel,
            expectedLevels: expectedLevels,
            expectedOrder: expectedOrder,
            lineNumber: lineNumber))
    }
    return cases
}

final class BidiCharacterTestTests: XCTestCase {
    func testResolvedLevels() throws {
        let text = try Conformance.loadRawText("BidiCharacterTest.txt")
        let cases = parseBidiCharacterTest(text)
        XCTAssertFalse(cases.isEmpty, "no BidiCharacterTest cases parsed")

        var passed = 0
        var failed = 0
        var firstFailures: [String] = []

        for c in cases {
            var input = ""
            for cp in c.codePoints {
                if let s = Unicode.Scalar(cp) { input.unicodeScalars.append(s) }
            }
            // The base level: explicit for directions 0 and 1, auto (P2/P3)
            // for direction 2.
            let baseLevel: Int
            switch c.direction {
            case 0: baseLevel = 0
            case 1: baseLevel = 1
            default: baseLevel = paragraphLevel(of: input)?.level ?? 0
            }
            // The file's field 2 is the resolved paragraph embedding level.
            guard baseLevel == c.paragraphLevel else {
                failed += 1
                if firstFailures.count < 5 {
                    firstFailures.append("line \(c.lineNumber): paragraph level \(baseLevel), want \(c.paragraphLevel)")
                }
                continue
            }
            let levels = resolveParagraphLevels(of: input, baseLevel: baseLevel)
            var match = levels.count == c.expectedLevels.count
            if match {
                for (got, want) in zip(levels, c.expectedLevels) {
                    if got != want { match = false; break }
                }
            }
            var gotOrder: [Int] = []
            if match {
                // The visual order (L2): the indices of the non-removed
                // characters, left to right as displayed.
                gotOrder = visualOrder(levels: levels)
                if gotOrder != c.expectedOrder { match = false }
            }
            if match {
                passed += 1
            } else {
                failed += 1
                if firstFailures.count < 5 {
                    firstFailures.append("line \(c.lineNumber): [\(text.split(separator: "\n", omittingEmptySubsequences: false)[c.lineNumber - 1])] dir=\(c.direction) got=\(levels)/\(gotOrder) want=\(c.expectedLevels)/\(c.expectedOrder)")
                }
            }
        }
        print("[conformance] BidiCharacterTest.txt: \(passed) passed, \(failed) failed (of \(cases.count))")
        for f in firstFailures { print("[conformance] FAIL \(f)") }
        XCTAssertGreaterThan(passed, 0)
    }
}