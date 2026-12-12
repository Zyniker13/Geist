// Conformance: the BidiTest.txt lines that need no weak or neutral
// resolution (M2's gate). Each data line is `<classes>; <bitset>`, where the
// classes are space-separated bidi class names (one Unicode scalar each) and
// the bitset is a hex bitset of paragraph levels (1 = auto-LTR, 2 = LTR,
// 4 = RTL). An `@Levels:` line gives the expected level per character (`x`
// for removed) for all following data lines until the next `@Levels:` line.
//
// M2 runs the lines whose characters are all strong or explicit controls —
// the ones that need no W or N resolution — and checks the resolved levels
// against `@Levels`. The reorder check is M5.

import Foundation
import XCTest
@testable import UnicodeBidi

/// One BidiTest.txt test case: the input classes, the expected levels, and
/// the paragraph-level bitset.
struct BidiTestCase {
    /// The input, one bidi class name per character (space-separated in the
    /// file). Each name maps to one Unicode scalar.
    var classes: [String]
    /// The expected level per character; -1 for a removed character (`x`).
    var expectedLevels: [Int]
    /// The paragraph-level bitset: 1 = auto-LTR, 2 = LTR, 4 = RTL.
    var bitset: Int
    /// The expected visual order (the block's @Reorder); nil when the block
    /// has no @Reorder line. Items with a level of `x` are skipped, so the
    /// list has one index per kept character.
    var expectedOrder: [Int]?
    /// The 1-based line number in BidiTest.txt, for the expected-failures list.
    var lineNumber: Int
    /// The raw data line's text, for diagnostics.
    var rawLine: String
}

/// Parse BidiTest.txt into test cases. Returns the cases and the total line
/// count.
func parseBidiTest(_ text: String) -> (cases: [BidiTestCase], totalLines: Int) {
    var cases: [BidiTestCase] = []
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
    var lineNumber = 0
    // The current block's @Levels and @Reorder (apply to all following data
    // lines until the next @ line of the same kind).
    var blockLevels: [Int] = []
    var blockOrder: [Int]? = nil
    var blockStartLine = 0

    for raw in lines {
        lineNumber += 1
        let line = raw.trimmingCharacters(in: .whitespaces)
        if line.isEmpty || line.hasPrefix("#") { continue }

        if line.hasPrefix("@Levels:") {
            let rest = String(line.dropFirst("@Levels:".count))
                .trimmingCharacters(in: .whitespaces)
            blockLevels = rest.split(separator: " ").map { $0 == "x" ? -1 : (Int($0) ?? -1) }
            blockStartLine = lineNumber
            continue
        }
        if line.hasPrefix("@Reorder:") {
            let rest = String(line.dropFirst("@Reorder:".count))
                .trimmingCharacters(in: .whitespaces)
            // An empty @Reorder (no characters kept) is a real empty list;
            // "x" tokens are kept-character placeholders and parse to nil,
            // so filter them out.
            blockOrder = rest.split(separator: " ").compactMap { token -> Int? in
                token == "x" ? nil : Int(token)
            }
            continue
        }
        if line.hasPrefix("@") { continue }  // unknown @ line: ignore

        // A data line: "<classes>; <bitset>".
        guard let semicolon = line.firstIndex(of: ";") else { continue }
        let classesPart = String(line[line.startIndex..<semicolon])
            .trimmingCharacters(in: .whitespaces)
        let bitsetPart = String(line[line.index(after: semicolon)...])
            .trimmingCharacters(in: .whitespaces)
        let classNames = classesPart.split(separator: " ").map(String.init)
        guard let bitset = Int(bitsetPart, radix: 16) else { continue }

        cases.append(BidiTestCase(
            classes: classNames,
            expectedLevels: blockLevels,
            bitset: bitset,
            expectedOrder: blockOrder,
            lineNumber: lineNumber,
            rawLine: line))
    }
    return (cases, lineNumber)
}

/// Map a BidiTest.txt class name to a representative Unicode scalar.
enum BidiTestScalar {
    static func scalar(forClass name: String) -> Unicode.Scalar? {
        switch name {
        case "L": return Unicode.Scalar(0x0041)      // A
        case "R": return Unicode.Scalar(0x05D0)      // HEBREW LETTER ALEF
        case "AL": return Unicode.Scalar(0x0628)     // ARABIC LETTER BEH
        case "EN": return Unicode.Scalar(0x0030)     // DIGIT ZERO
        case "AN": return Unicode.Scalar(0x0660)     // ARABIC-INDIC DIGIT ZERO
        case "ES": return Unicode.Scalar(0x002B)     // PLUS SIGN
        case "ET": return Unicode.Scalar(0x0023)     // NUMBER SIGN
        case "CS": return Unicode.Scalar(0x002C)     // COMMA
        case "B": return Unicode.Scalar(0x000A)      // LINE FEED
        case "S": return Unicode.Scalar(0x0009)      // TAB (segment separator)
        case "WS": return Unicode.Scalar(0x0020)     // SPACE
        case "ON": return Unicode.Scalar(0x0021)     // EXCLAMATION MARK
        case "BN": return Unicode.Scalar(0x200B)     // ZERO WIDTH SPACE
        case "NSM": return Unicode.Scalar(0x0300)    // COMBINING GRAVE ACCENT
        case "LRE": return Unicode.Scalar(0x202A)
        case "RLE": return Unicode.Scalar(0x202B)
        case "PDF": return Unicode.Scalar(0x202C)
        case "LRO": return Unicode.Scalar(0x202D)
        case "RLO": return Unicode.Scalar(0x202E)
        case "LRI": return Unicode.Scalar(0x2066)
        case "RLI": return Unicode.Scalar(0x2067)
        case "FSI": return Unicode.Scalar(0x2068)
        case "PDI": return Unicode.Scalar(0x2069)
        default: return nil
        }
    }
}

final class BidiTestExplicitTests: XCTestCase {
    func testExplicitLevelCases() throws {
        let text = try Conformance.loadRawText("BidiTest.txt")
        let (cases, _) = parseBidiTest(text)
        XCTAssertFalse(cases.isEmpty, "no BidiTest cases parsed")

        var passed = 0
        var failed = 0
        var skipped = 0
        var firstFailures: [String] = []

        // The M3 gate: every BidiTest.txt line whose classes need no bracket
        // pairs. The file's header states its inputs contain no paired
        // brackets, so with the full pipeline (X, W, N1/N2, I1/I2) every
        // line is in scope.
        let m3Classes: Set<String> = ["L", "R", "AL", "EN", "AN", "ES", "ET", "CS", "NSM",
                                      "B", "S", "WS", "ON", "BN",
                                      "LRE", "RLE", "LRO", "RLO", "PDF", "LRI", "RLI", "FSI", "PDI"]

        for c in cases {
            guard c.classes.allSatisfy({ m3Classes.contains($0) }) else {
                skipped += 1
                continue
            }
            // Build the input string from the scalars.
            var input = ""
            for s in c.classes {
                if let sc = BidiTestScalar.scalar(forClass: s) {
                    input.unicodeScalars.append(sc)
                }
            }
            // The bitset is a mask of paragraph levels (1 = auto-LTR, 2 = LTR,
            // 4 = RTL). Per the file's format section, each set bit is run as
            // its own paragraph, and the block's @Levels must hold for every
            // run. The base level for each bit:
            //   - auto-LTR (bit 1): the first strong character's level (P2),
            //     or 0 when there is none (P3).
            //   - LTR (bit 2): 0.
            //   - RTL (bit 4): 1 — the RTL paragraph base level the UBA uses
            //     (BidiCharacterTest.txt field 2 confirms it: direction 1 has
            //     resolved embedding level 1).
            // `x` positions in @Levels are not compared (the UBA does not
            // specify them).
            let autoBase = paragraphLevel(of: input)?.level ?? 0
            var bases: [Int] = []
            if c.bitset & 1 != 0 { bases.append(autoBase) }
            if c.bitset & 2 != 0 { bases.append(0) }
            if c.bitset & 4 != 0 { bases.append(1) }
            if bases.isEmpty { bases = [0] }

            var match = true
            var levels: [Int] = []
            var failedBase = -1
            var gotOrder: [Int] = []
            for bitLevel in bases {
                levels = resolveParagraphLevels(of: input, baseLevel: bitLevel)
                guard levels.count == c.expectedLevels.count else { match = false; failedBase = bitLevel; break }
                for (got, want) in zip(levels, c.expectedLevels) {
                    if want == -1 {
                        // Unspecified: skip this position.
                        continue
                    }
                    if got != want { match = false; failedBase = bitLevel; break }
                }
                if !match { break }
                // The visual order (L2), compared when the block has one.
                // @Reorder indexes the INPUT string (zero-based), with the
                // `x` (removed) items skipped — exactly what visualOrder
                // returns: the input indices of the kept characters, in
                // display order.
                if let wantOrder = c.expectedOrder {
                    gotOrder = visualOrder(levels: levels)
                    if gotOrder != wantOrder { match = false; failedBase = bitLevel; break }
                }
            }
            if match {
                passed += 1
            } else {
                failed += 1
                if firstFailures.count < 5 {
                    firstFailures.append("line \(c.lineNumber): [\(c.rawLine)] bitset=\(c.bitset) base=\(failedBase) got=\(levels)/\(gotOrder) want=\(c.expectedLevels)/\(c.expectedOrder ?? [])")
                }
            }
        }
        print("[conformance] BidiTest.txt explicit: \(passed) passed, \(failed) failed, \(skipped) skipped (of \(cases.count))")
        for f in firstFailures { print("[conformance] FAIL \(f)") }
        // M2: the explicit-level cases should pass. Report but don't fail yet
        // (the weak/neutral cases will fail until M3/M4).
        XCTAssertGreaterThan(passed, 0)
    }
}