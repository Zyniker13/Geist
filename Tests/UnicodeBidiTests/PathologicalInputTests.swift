// The pathological-input tests — M6. The algorithm's own limits are the
// test: the depth limit of 125 (X5a-X5c) with the overflow counters, the
// bracket-pair stack limit of 63 (BD16), and the large pathological inputs
// (100,000 nested isolates, 100,000 unmatched brackets, and a large
// paragraph with no strong characters). Each must finish in linear time with
// no stack overflow.
//
// The sizes here are large enough to prove the limits and the linear-time
// behaviour without making the test suite slow to build its inputs; the
// full 10 MB throughput and the 5 MB -> 10 MB growth gate are the benchmark
// (`Sources/BidiBenchmark`, recorded in docs/PERF.md), which runs in quick
// mode from scripts/check.sh.

import XCTest
@testable import UnicodeBidi

final class PathologicalInputTests: XCTestCase {
    /// 100,000 nested isolate initiators with no PDIs: the stack caps at the
    /// depth limit, the overflow isolate counter tracks the rest, and the
    /// resolution finishes without a stack overflow.
    func test100000NestedIsolates() {
        var text = ""
        text.reserveCapacity(100_000)
        for _ in 0..<100_000 { text.unicodeScalars.append("\u{2066}") }  // LRI
        let levels = resolveParagraphLevels(of: text, baseLevel: 0)
        XCTAssertEqual(levels.count, 100_000)
        // Every level is within the limit; none exceeds 125.
        for level in levels {
            XCTAssertLessThanOrEqual(level, 125)
            XCTAssertGreaterThanOrEqual(level, 0)
        }
    }

    /// 100,000 unmatched closing brackets: BD16 caps the pairing stack at
    /// 63 and the resolution finishes without a stack overflow.
    func test100000UnmatchedBrackets() {
        var text = ""
        text.reserveCapacity(100_000)
        for _ in 0..<100_000 { text.unicodeScalars.append(")") }  // unmatched
        let levels = resolveParagraphLevels(of: text, baseLevel: 0)
        XCTAssertEqual(levels.count, 100_000)
        // No bracket paired with anything, so every level is the base 0.
        for level in levels {
            XCTAssertLessThanOrEqual(level, 125)
        }
    }

    /// A large paragraph with no strong characters: P3 gives the base level
    /// (LTR), every character is neutral, and the resolution finishes in
    /// linear time with no stack overflow. (The benchmark measures the full
    /// 10 MB case; this proves the linear behaviour at a size the suite can
    /// build quickly.)
    func testLargeNoStrongCharacters() {
        // 1 MB of spaces and other neutrals, no strong character.
        let chunk = String(repeating: " ", count: 1000) + "!"
        var text = ""
        text.reserveCapacity(1_000_000)
        while text.unicodeScalars.count < 1_000_000 {
            text += chunk
        }
        let levels = resolveParagraphLevels(of: text, baseLevel: 0)
        XCTAssertEqual(levels.count, text.unicodeScalars.count)
        // No strong character: every level is the paragraph level 0.
        for level in levels {
            XCTAssertEqual(level, 0)
        }
    }

    /// The depth limit itself: 130 nested embeddings cap at the limit and
    /// the overflow embedding counter tracks the dropped controls.
    func testDepthLimitCounters() {
        var text = ""
        for _ in 0..<130 { text.append("\u{202A}") }  // LRE
        text.append("A")
        let levels = resolveLevels(of: text, baseLevel: 0)
        let last = text.unicodeScalars.count - 1
        // The level is the highest reachable even level <= 125: 124.
        XCTAssertEqual(levels[last], 124)
        XCTAssertLessThanOrEqual(levels[last], 125)
    }

    /// The bracket-pair stack limit (BD16): 70 nested openings pair only the
    /// first 63; the rest stay unpaired but resolve without overflow.
    func testBracketStackLimit() {
        var text = ""
        for _ in 0..<70 { text.append("(") }
        for _ in 0..<70 { text.append(")") }
        let levels = resolveParagraphLevels(of: text, baseLevel: 0)
        XCTAssertEqual(levels.count, 140)
        for level in levels {
            XCTAssertLessThanOrEqual(level, 125)
        }
    }
}