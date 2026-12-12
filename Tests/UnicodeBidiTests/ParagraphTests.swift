// M1 unit tests: paragraph splitting (P1) and the paragraph level (P2, P3),
// including isolates and a never-closed isolate.

import XCTest
@testable import UnicodeBidi

final class ParagraphTests: XCTestCase {
    /// P1: split at LF, CR, FILE/GROUP/RECORD SEPARATOR, NEL, PARAGRAPH
    /// SEPARATOR; a trailing CR+LF is one separator.
    func testSplitParagraphs() {
        XCTAssertEqual(splitParagraphs("a\nb"), ["a", "b"])
        XCTAssertEqual(splitParagraphs("a\rb"), ["a", "b"])
        XCTAssertEqual(splitParagraphs("a\r\nb"), ["a", "b"])  // CR+LF one sep
        XCTAssertEqual(splitParagraphs("a\u{001C}b"), ["a", "b"])
        XCTAssertEqual(splitParagraphs("a\u{001D}b"), ["a", "b"])
        XCTAssertEqual(splitParagraphs("a\u{001E}b"), ["a", "b"])
        XCTAssertEqual(splitParagraphs("a\u{0085}b"), ["a", "b"])
        XCTAssertEqual(splitParagraphs("a\u{2029}b"), ["a", "b"])
        // Multiple separators give empty paragraphs.
        XCTAssertEqual(splitParagraphs("a\n\nb"), ["a", "", "b"])
        // No separators: one paragraph.
        XCTAssertEqual(splitParagraphs("abc"), ["abc"])
        // Empty input: one empty paragraph.
        XCTAssertEqual(splitParagraphs(""), [""])
    }

    /// P2: the level comes from the first strong character.
    func testParagraphLevelFromFirstStrong() {
        XCTAssertEqual(paragraphLevel(of: "abc")?.level, 0)       // L
        XCTAssertEqual(paragraphLevel(of: "\u{05D0}bc")?.level, 1) // R (Hebrew alef)
        XCTAssertEqual(paragraphLevel(of: "\u{0628}c")?.level, 1)  // AL (Arabic beh)
        // Neutrals before the first strong do not set the level.
        XCTAssertEqual(paragraphLevel(of: "123abc")?.level, 0)
        XCTAssertEqual(paragraphLevel(of: "123\u{05D0}")?.level, 1)
    }

    /// P3: no strong character -> nil (the caller applies the default).
    func testParagraphLevelNoStrong() {
        XCTAssertNil(paragraphLevel(of: "123"))
        XCTAssertNil(paragraphLevel(of: ""))
        XCTAssertNil(paragraphLevel(of: "   "))
    }

    /// P2 with isolates: a strong character inside an isolate does not set
    /// the paragraph level; the first strong outside it does.
    func testParagraphLevelSkipsIsolates() {
        // FSI + Hebrew + PDI, then Latin: the paragraph is LTR (the Latin
        // is the first strong outside the isolate).
        let text = "\u{2068}\u{05D0}\u{2069}abc"
        XCTAssertEqual(paragraphLevel(of: text)?.level, 0)
        // RLI + Latin + PDI, then Hebrew: the paragraph is RTL.
        let text2 = "\u{2067}abc\u{2069}\u{05D0}"
        XCTAssertEqual(paragraphLevel(of: text2)?.level, 1)
        // A strong character only inside an isolate: no strong outside, so
        // nil (P3).
        let text3 = "\u{2068}\u{05D0}\u{2069}"
        XCTAssertNil(paragraphLevel(of: text3))
    }

    /// P2 with a never-closed isolate: the isolate skips to the end, so a
    /// strong character after it is still outside.
    func testParagraphLevelNeverClosedIsolate() {
        // FSI opened, never closed; the Latin after it is inside the isolate,
        // so no strong outside -> nil.
        let text = "\u{2068}abc"
        XCTAssertNil(paragraphLevel(of: text))
        // RLI opened, never closed, then a Hebrew char: inside the isolate,
        // so nil.
        let text2 = "\u{2067}\u{05D0}"
        XCTAssertNil(paragraphLevel(of: text2))
        // A strong character BEFORE the never-closed isolate sets the level.
        let text3 = "abc\u{2068}\u{05D0}"
        XCTAssertEqual(paragraphLevel(of: text3)?.level, 0)
    }

    /// Nested isolates.
    func testParagraphLevelNestedIsolates() {
        // FSI [ FSI [ Hebrew ] PDI ] PDI, then Latin: LTR.
        let text = "\u{2068}\u{2068}\u{05D0}\u{2069}\u{2069}abc"
        XCTAssertEqual(paragraphLevel(of: text)?.level, 0)
    }
}