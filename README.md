# swift-unicode-bidi

The Unicode Bidirectional Algorithm for Swift, the same on every platform: paragraph direction, embedding levels, bracket pairs, line reordering, and mirroring, exactly as Unicode Standard Annex #9 defines them for one pinned Unicode version, and held to Unicode's own conformance files. No dependencies. Works on macOS, iOS, and Linux.

Status: 0.1.0. See `ROADMAP.md` and `STATUS.md`. License: MIT. Conformance data: Unicode 18.0.0 (see `Tests/Conformance/SOURCE.md`).

## Usage

### Resolve the levels of a paragraph

`resolveParagraphLevels` returns one embedding level per Unicode scalar; `-1` marks the characters rule X9 removes (the five explicit directional formats and the boundary neutrals). The base level comes from the first strong character (P2/P3) when you do not give one.

```swift
import UnicodeBidi

let text = "abc\u{05D0}def"          // Latin, Hebrew alef, Latin
let base = paragraphLevel(of: text)?.level ?? 0   // 0: the first strong is L
let levels = resolveParagraphLevels(of: text, baseLevel: base)
// levels: [0, 0, 0, 1, 0, 0, 0]
// The Latin characters sit at the paragraph level (0); the Hebrew alef is
// bumped to the next odd level (1) by the implicit rules (I1, I2).
```

### Resolve a whole paragraph: runs, order, and index maps

`resolveText` resolves the text and returns the visual runs, the display order, and the index maps in both Unicode scalars and UTF-16 offsets. The library does not break lines: give the line ranges yourself (`lines`), and rule L1 applies to each range.

```swift
let text = "ab\u{05D0}cd"
let resolved = resolveText(text, baseLevel: 1)

resolved.levels        // [2, 2, 1, 2, 2]
resolved.visualOrder   // [3, 4, 2, 0, 1]: the level-1 Hebrew moves ahead of
                       // the level-2 Latin runs around it
resolved.runs          // one VisualRun per level stretch, each with a
                       // scalar range, a level, and a direction
resolved.scalarToVisual // scalar index -> display position (-1 when removed)
resolved.visualToUTF16  // display position -> UTF-16 offset
```

### Visual order of resolved levels

`visualOrder` applies rule L2 to a level array: it reverses the runs at each level from the highest down to the lowest odd level and returns the display order of the characters that are not removed.

```swift
let order = visualOrder(levels: [0, 0, 1, 0, 0])
// [0, 1, 2, 3, 4]: the lowest odd level is 1, and the run at level 1 is a
// single character, so reversing it leaves the order unchanged.
```

### Split paragraphs and find the paragraph direction

```swift
splitParagraphs("a\u{000A}b\u{000D}\u{000A}c")   // ["a", "b", "c"]
paragraphLevel(of: "\u{0628}c")                   // level 1 (Arabic letter)
paragraphLevel(of: "abc")                          // level 0 (Latin)
```

### Properties of a code point

```swift
bidiClass(of: Unicode.Scalar(0x05D0)!)   // .rightToLeft
pairedBracketType(of: Unicode.Scalar(0x0028)!)   // "o" (opening)
pairedBracket(of: Unicode.Scalar(0x0028)!)        // U+0029
mirroringGlyph(of: Unicode.Scalar(0x0028)!)      // U+0029
```

### Mirroring (rule L4)

`mirroredText` applies the mirroring glyphs to the characters of the odd-level (right-to-left) runs.

```swift
let resolved = resolveText("(", baseLevel: 1)
mirroredText(of: "(", resolved: resolved)   // ")"
```

## Conformance

The library is held to Unicode's own conformance files (`Tests/Conformance/wpt/BidiTest.txt` and `BidiCharacterTest.txt`, Unicode 18.0.0): every line passes, levels and visual order, with `Tests/Conformance/expected-failures.txt` empty. `scripts/check.sh` runs the tests, regenerates the tables, and runs the release-mode benchmark's growth gate. Performance numbers are in `docs/PERF.md`.

## License

MIT. The vendored Unicode data and conformance files are under the Unicode License v3 (see `Tests/Conformance/SOURCE.md`).