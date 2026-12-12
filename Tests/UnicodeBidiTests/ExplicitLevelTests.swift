// M2 unit tests: the explicit-level rules (X1 to X10) and the isolating run
// sequence, checked against the BidiTest.txt cases that need no weak or
// neutral resolution.

import XCTest
@testable import UnicodeBidi

final class ExplicitLevelTests: XCTestCase {
    /// X2/X3: an embedding raises the level to the next even (LRE) or odd
    /// (RLE) level; X4 the override forces even/odd.
    func testEmbeddingAndOverride() {
        // LRE at base 0 -> level 2 inside, back to 0 after PDF.
        let levels = resolveLevels(of: "\u{202A}A\u{202C}B", baseLevel: 0)
        // A is inside the LRO override (even), B is outside.
        XCTAssertEqual(levels[1] % 2, 0)  // A: even
        XCTAssertEqual(levels[3] % 2, 0)  // B: even (base 0)
        // RLE at base 0 -> level 1 inside.
        let levels2 = resolveLevels(of: "\u{202E}A\u{202C}B", baseLevel: 0)
        XCTAssertEqual(levels2[1], 1)  // A: odd (RLE)
        XCTAssertEqual(levels2[3], 0)  // B: base 0
    }

    /// X5a: the depth limit of 125. Beyond it the level is capped and the
    /// overflow counters track the dropped controls.
    func testDepthLimit() {
        // 130 LREs: the stack caps at 125, the rest overflow.
        var text = ""
        for _ in 0..<130 { text.append("\u{202A}") }  // LRE
        text.append("A")
        let levels = resolveLevels(of: text, baseLevel: 0)
        // The character's level is capped at 125. The last scalar is "A".
        let last = text.unicodeScalars.count - 1
        XCTAssertEqual(levels[last], 125)
    }

    /// X9: the directional controls and isolate formatting characters are
    /// removed from the output. For the level comparison a control carries
    /// the level of the embedding or isolate it belongs to (the stack top
    /// before the control pushes); the reorder check (M5) drops them.
    func testRemovedCharacters() {
        let levels = resolveLevels(of: "\u{202A}A\u{202C}", baseLevel: 0)
        XCTAssertEqual(levels[0], 0)  // LRE carries the base level 0
        XCTAssertEqual(levels[2], 2)  // PDF carries the level inside (2)
        XCTAssertEqual(levels[1] % 2, 0)  // A: even
    }

    /// X6/X7: isolate controls push an isolate entry; PDI pops it.
    func testIsolates() {
        // LRI at base 0 -> level 2 inside, back to 0 after PDI.
        let levels = resolveLevels(of: "\u{2066}A\u{2069}B", baseLevel: 0)
        XCTAssertEqual(levels[1], 2)  // A: inside LRI (even, +2)
        XCTAssertEqual(levels[3], 0)  // B: base 0
        // RLI at base 0 -> level 1 inside.
        let levels2 = resolveLevels(of: "\u{2067}A\u{2069}B", baseLevel: 0)
        XCTAssertEqual(levels2[1], 1)  // A: inside RLI (odd)
        XCTAssertEqual(levels2[3], 0)  // B: base 0
    }

    /// A never-closed isolate: the level stays elevated to the end.
    func testNeverClosedIsolate() {
        let levels = resolveLevels(of: "\u{2066}AB", baseLevel: 0)
        XCTAssertEqual(levels[1], 2)
        XCTAssertEqual(levels[2], 2)
    }

    /// Nested isolates raise the level further.
    func testNestedIsolates() {
        let levels = resolveLevels(of: "\u{2066}\u{2066}A\u{2069}\u{2069}B", baseLevel: 0)
        // The scalars are: LRI LRI A PDI PDI B (6 scalars). A is at index 2.
        XCTAssertEqual(levels[2], 4)  // A: two LRI levels up
        XCTAssertEqual(levels[5], 0)  // B: base 0
    }

    /// An RTL paragraph base: the levels are odd-based.
    func testRTLBase() {
        let levels = resolveLevels(of: "A\u{202D}B\u{202C}C", baseLevel: 1)
        XCTAssertEqual(levels[0], 1)  // A: base 1 (odd)
        XCTAssertEqual(levels[2] % 2, 0)  // B: inside LRE (even)
        XCTAssertEqual(levels[4], 1)  // C: base 1
    }
}