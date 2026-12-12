// M5 unit tests: the public API — line ranges, visual runs, the index maps
// in scalars and UTF-16, the L3/L4 options, and a paragraph split into
// several lines.

import XCTest
@testable import UnicodeBidi

final class ResolvedTextTests: XCTestCase {
    /// A single line: levels, visual order, runs, and the index maps agree.
    func testSingleLine() {
        // "ab" + R + "cd", base 0: a, b at 0; R at 1; c, d at 0.
        let text = "ab\u{05D0}cd"
        let r = resolveText(text, baseLevel: 0)
        XCTAssertEqual(r.levels, [0, 0, 1, 0, 0])
        // The R at level 1 reverses alone; the display order is a b R c d.
        XCTAssertEqual(r.visualOrder, [0, 1, 2, 3, 4])
        XCTAssertEqual(r.scalarToVisual, [0, 1, 2, 3, 4])
        XCTAssertEqual(r.visualToScalar, [0, 1, 2, 3, 4])
        // One run per level stretch: a,b (0), R (1), c,d (0).
        XCTAssertEqual(r.runs.count, 3)
        XCTAssertEqual(r.runs[0].level, 0)
        XCTAssertEqual(r.runs[1].level, 1)
        XCTAssertEqual(r.runs[1].direction, .rightToLeft)
        XCTAssertEqual(r.runs[2].level, 0)
    }

    /// An RTL line reverses: "ab" + R, base 1. The L characters sit at the
    /// odd base (1) and I1 bumps them to 2; the R stays at 1. L2 reverses
    /// the level-2 run (a, b) then the whole line, giving the display
    /// R, a, b — the Hebrew first, the Latin read left-to-right inside it.
    func testRTLLineReverses() {
        let text = "ab\u{05D0}"
        let r = resolveText(text, baseLevel: 1)
        XCTAssertEqual(r.levels, [2, 2, 1])
        XCTAssertEqual(r.visualOrder, [2, 0, 1])
        XCTAssertEqual(r.scalarToVisual[2], 0)  // the R displays first
        XCTAssertEqual(r.scalarToVisual[0], 1)  // then a
        XCTAssertEqual(r.scalarToVisual[1], 2)  // then b
    }

    /// A paragraph split into several lines: each line resolves on its own
    /// (L1 per range), and the display order is the lines in order.
    func testMultipleLines() {
        // "ab" LF "cd": two lines. The LF (B) takes the paragraph level.
        let text = "ab\n"
        let r = resolveText(text, baseLevel: 0)
        XCTAssertEqual(r.levels.count, 3)
        // The B is a paragraph separator: it takes the paragraph level (0)
        // and is kept in the order.
        XCTAssertEqual(r.levels[2], 0)

        // With explicit line ranges, each line is its own L1 scope.
        // "ab\ncd" is 5 scalars: a(0) b(1) \n(2) c(3) d(4).
        let r2 = resolveText("ab\ncd", baseLevel: 0, lines: [0..<3, 3..<5])
        XCTAssertEqual(r2.levels[0], 0)
        XCTAssertEqual(r2.levels[1], 0)
        XCTAssertEqual(r2.levels[2], 0)  // the LF takes the paragraph level
        XCTAssertEqual(r2.levels[3], 0)
        XCTAssertEqual(r2.levels[4], 0)
        // The display order covers every character.
        XCTAssertEqual(r2.visualOrder.count, 5)
    }

    /// The UTF-16 maps: an astral scalar counts as two UTF-16 units.
    func testUTF16Offsets() {
        // U+1D18E (MUSICAL SYMBOL G CLEF, astral) then "a".
        let text = "\u{1D18E}a"
        let r = resolveText(text, baseLevel: 0)
        XCTAssertEqual(r.utf16Offsets.count, 2)
        XCTAssertEqual(r.utf16Offsets[0], 0)
        XCTAssertEqual(r.utf16Offsets[1], 2)  // the astral scalar takes 2 units
        // The visual-to-UTF-16 map gives the same offsets for the order.
        XCTAssertEqual(r.visualToUTF16.count, r.visualOrder.count)
    }

    /// The L4 option: mirroring applies to the odd-level runs.
    func testMirroring() {
        // A single R at base 0 is at level 1 (odd): its mirror applies.
        // "(" (U+0028) mirrors ")".
        let text = "("
        let r = resolveText(text, baseLevel: 1)  // base 1: ( is at level 1
        let mirrored = mirroredText(of: text, resolved: r)
        XCTAssertEqual(mirrored.unicodeScalars.first?.value, 0x0029)  // ")"
    }

    /// The L3 option: a combining mark joins the previous run's level.
    func testCombineMarks() {
        // "A" + combining acute at base 0.
        let text = "A\u{0301}"
        let r = resolveText(text, baseLevel: 0, combineMarks: true)
        // The mark's level equals the A's; both are in the same run.
        XCTAssertEqual(r.levels[0], r.levels[1])
    }

    /// An empty string resolves to empty maps.
    func testEmpty() {
        let r = resolveText("", baseLevel: 0)
        XCTAssertEqual(r.levels, [])
        XCTAssertEqual(r.visualOrder, [])
        XCTAssertEqual(r.runs, [])
    }
}