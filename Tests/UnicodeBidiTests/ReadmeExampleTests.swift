// M7: the README's API examples, verified against the real API. Every code
// example in README.md that shows a concrete result is asserted here, so a
// change to the API or the algorithm that breaks an example fails this test.

import XCTest
@testable import UnicodeBidi

final class ReadmeExampleTests: XCTestCase {
    /// "Resolve the levels of a paragraph": "abc\u{05D0}def" has base 0 (the
    /// first strong is L) and levels [0, 0, 0, 1, 0, 0, 0].
    func testResolveLevelsExample() {
        let text = "abc\u{05D0}def"
        let base = paragraphLevel(of: text)?.level ?? 0
        XCTAssertEqual(base, 0)
        let levels = resolveParagraphLevels(of: text, baseLevel: base)
        XCTAssertEqual(levels, [0, 0, 0, 1, 0, 0, 0])
    }

    /// "Resolve a whole paragraph": resolveText("ab\u{05D0}cd", baseLevel: 1)
    /// gives levels [2, 2, 1, 2, 2] and visual order [3, 4, 2, 0, 1].
    func testResolveTextExample() {
        let text = "ab\u{05D0}cd"
        let resolved = resolveText(text, baseLevel: 1)
        XCTAssertEqual(resolved.levels, [2, 2, 1, 2, 2])
        XCTAssertEqual(resolved.visualOrder, [3, 4, 2, 0, 1])
        // The index maps are consistent with the order.
        for (display, scalar) in resolved.visualOrder.enumerated() {
            XCTAssertEqual(resolved.scalarToVisual[scalar], display)
        }
    }

    /// "Visual order of resolved levels": visualOrder([0, 0, 1, 0, 0]) is
    /// [0, 1, 2, 3, 4] — the single level-1 character does not move.
    func testVisualOrderExample() {
        XCTAssertEqual(visualOrder(levels: [0, 0, 1, 0, 0]), [0, 1, 2, 3, 4])
    }

    /// "Split paragraphs and find the paragraph direction".
    func testParagraphSplitExample() {
        XCTAssertEqual(splitParagraphs("a\u{000A}b\u{000D}\u{000A}c"), ["a", "b", "c"])
        XCTAssertEqual(paragraphLevel(of: "\u{0628}c")?.level, 1)
        XCTAssertEqual(paragraphLevel(of: "abc")?.level, 0)
    }

    /// "Properties of a code point".
    func testCodePointPropertiesExample() {
        XCTAssertEqual(bidiClass(of: Unicode.Scalar(0x05D0)!), .rightToLeft)
        XCTAssertEqual(pairedBracketType(of: Unicode.Scalar(0x0028)!), "o")
        XCTAssertEqual(pairedBracket(of: Unicode.Scalar(0x0028)!), Unicode.Scalar(0x0029))
        XCTAssertEqual(mirroringGlyph(of: Unicode.Scalar(0x0028)!), Unicode.Scalar(0x0029))
    }

    /// "Mirroring (rule L4)": mirroredText("(", baseLevel: 1) is ")".
    func testMirroringExample() {
        let resolved = resolveText("(", baseLevel: 1)
        let mirrored = mirroredText(of: "(", resolved: resolved)
        XCTAssertEqual(mirrored.unicodeScalars.first?.value, 0x0029)
    }
}