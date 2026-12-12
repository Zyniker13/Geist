# Changelog

swift-unicode-bidi follows [Semantic Versioning](https://semver.org/).

## 0.1.0 — 2026-12-12

The first release: the Unicode Bidirectional Algorithm (UAX #9) for Unicode
18.0.0, dependency-free, identical on macOS, iOS, and Linux, and held to
Unicode's own conformance files.

### Added

- `UnicodeBidi` library: paragraph splitting (P1), the paragraph direction
  (P2/P3), the explicit-level and direction rules (X1–X10) with the depth
  limit of 125 and the overflow counters, the isolating run sequences
  (BD13), the weak-type rules (W1–W7), the bracket pairs (N0, BD14–BD16),
  the neutral rules (N1/N2), the implicit levels (I1/I2), the line rules
  (L1–L4), and the visual order (L2).
- Public API: `resolveParagraphLevels`, `resolveText` (levels, visual runs,
  display order, and index maps in both Unicode scalars and UTF-16 offsets),
  `visualOrder`, `splitParagraphs`, `paragraphLevel`, `bidiClass`,
  `pairedBracketType`, `pairedBracket`, `mirroringGlyph`, and
  `mirroredText`.
- Conformance: every line of Unicode's `BidiTest.txt` and
  `BidiCharacterTest.txt` (18.0.0) passes, levels and visual order;
  `expected-failures.txt` is empty.
- Performance: a release-mode benchmark (`bidi-benchmark`) that resolves and
  reorders 10 MB of mixed content and gates the 5 MB → 10 MB growth at 2.2×;
  numbers in `docs/PERF.md`. Pathological-input tests cover 100,000 nested
  isolates, 100,000 unmatched brackets, the depth limit, and the bracket
  stack limit.
- Tables generated from the vendored Unicode 18.0.0 property files
  (`DerivedBidiClass.txt`, `BidiBrackets.txt`, `BidiMirroring.txt`) as string
  literals decoded at first use, so the compiler never sees a large typed
  array or dictionary literal.

### Notes

- The library does not break lines: the caller gives the line ranges, and
  rule L1 applies to each range.
- The algorithm is pinned to Unicode 18.0.0; see
  `Tests/Conformance/SOURCE.md` for the data and license.