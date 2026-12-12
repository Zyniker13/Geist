# Roadmap

Goal: `swift-unicode-bidi` 0.1.0 is a dependency-free Swift library (5.10+, macOS 13+, iOS 16+, and Linux). It resolves and reorders bidirectional text exactly as Unicode Standard Annex #9 (the Unicode Bidirectional Algorithm, UBA) defines it, for one pinned Unicode version, with identical results on every platform.

Fixed choices:
- Swift Package Manager only, with one library product, `UnicodeBidi`, and an MIT license.
- No dependencies outside the Swift standard library and Foundation. Don't use any platform bidi API (CoreText, `NSParagraphStyle` writing direction, ICU through Foundation): they follow each platform's own Unicode version and aren't on Linux.
- Unicode 18.0.0 (the version BITS-Freeware/swift-unicode-normalization uses). Pin it in one place, and name it in `Tests/Conformance/SOURCE.md`.
- Property data (`Bidi_Class` from `DerivedBidiClass.txt`, `BidiBrackets.txt`, and `BidiMirroring.txt`) is turned into tables by a generator script. The tables are string literals decoded at first use, never large typed array or dictionary literals, so the compiler doesn't run out of memory.
- `scripts/check.sh` runs exactly what CI runs (`ubuntu-latest` and `macos-latest`, free on public repositories). It runs `swift test` through `scripts/run-bounded.py` and regenerates the tables with `git diff --exit-code`.
- The annex's text is under Unicode's Terms of Use, so never copy its wording into this repository. Write the rules in your own words and cite them by rule number (P2, X5a, W4, N0, L2, and so on). Unicode's data and test files are under the Unicode License v3, which allows vendoring them with the license noted.

Oracles:
- `BidiTest.txt` and `BidiCharacterTest.txt` for Unicode 18.0.0 (unicode.org/Public/18.0.0/ucd/), vendored under `Tests/Conformance/` with the property files and a `SOURCE.md` that names the version, the URLs, and the license. Every line of both files must pass: the resolved levels (with `x` for removed characters) and the visual order, for every paragraph direction each line lists.
- The algorithm's own limits as tests: the depth limit of 125 (`max_depth`) with overflow isolate and embedding counters (X5a to X5c, X6a, and X7), the bracket-pair stack limit of 63 (BD16), and pathological inputs (100,000 nested isolates, 100,000 unmatched brackets, and a 10 MB paragraph with no strong characters). Each must finish in linear time with no stack overflow.

## M0: Skeleton, data, and CI
Package `UnicodeBidi`, `scripts/check.sh`, `.github/workflows/ci.yml` (actions pinned to SHAs, `contents: read`), the vendored files with `SOURCE.md`, and the table generator. Add a harness that loads both conformance files and prints the pass count per file. Lines expected to fail for now go in `Tests/Conformance/expected-failures.txt`, one line number and reason per line, never skipped silently. The harness fails if a listed line starts passing, so the list only ever shrinks.
Done when: `scripts/check.sh` passes locally and on CI, and `STATUS.md` records the starting pass counts.

## M1: Properties and paragraphs
Lookups for `Bidi_Class`, `Bidi_Paired_Bracket`, `Bidi_Paired_Bracket_Type`, and `Bidi_Mirroring_Glyph`, including the default classes for unassigned code points in the ranges `DerivedBidiClass.txt` gives. Paragraph splitting (P1), and the paragraph level from the first strong character, skipping isolates (P2 and P3), with an explicit LTR or RTL override.
Done when: every code point's `Bidi_Class` matches `DerivedBidiClass.txt`, every bracket and mirroring entry matches its file, and unit tests cover P2 and P3 with isolates, including an isolate that is never closed.

## M2: Explicit levels and directions
Rules X1 to X10: embeddings, overrides, isolates, the directional status stack with its depth limit and overflow counters, removed characters (X9), and isolating run sequences with their sos and eos (X10, BD13).
Done when: every `BidiTest.txt` line whose classes need no weak or neutral resolution passes, and the depth-limit tests pass.

## M3: Weak types
Rules W1 to W7 over isolating run sequences.
Done when: the `BidiTest.txt` lines that need no bracket pairs pass.

## M4: Neutrals and bracket pairs
Rule N0 with the bracket-pair identification of BD14 to BD16 (canonical equivalents of the angle brackets included), then N1 and N2, and implicit levels I1 and I2.
Done when: every line of `BidiTest.txt` and the resolved levels of every line of `BidiCharacterTest.txt` pass.

## M5: Lines and reordering
Rules L1 to L4, with line ranges the caller gives (this library doesn't break lines): L1's reset of segment separators, paragraph separators, and trailing whitespace and isolate formatting characters; L2's reversal into visual order; L3 as an option for combining marks; and L4 mirroring. Add an API for visual runs (a range, a level, and a direction per run) as well as a visual index map, and give positions in both Unicode scalars and UTF-16 offsets.
Done when: every line of both files passes, including the visual order, `expected-failures.txt` is empty, and unit tests cover a paragraph split into several lines.

## M6: Performance and limits
A benchmark that resolves and reorders 10 MB of mixed Latin, Hebrew, Arabic, digits, and brackets, records the throughput in `docs/PERF.md`, and runs in quick mode in `scripts/check.sh`. Measure in release mode only.
Done when: the pathological-input tests pass, time grows no more than 2.2 times when the input doubles from 5 MB to 10 MB, and `docs/PERF.md` records release-mode numbers.

## M7: Documentation and 0.1.0
README API guide with examples verified against the real API by a test, `CHANGELOG.md`, and tag `v0.1.0`.
Done when: the tag is pushed on a commit whose CI is green on both platforms, and `expected-failures.txt` is still empty. Then list "Move to BITS-Freeware" under Needs the Maintainer.

## M8: Harden the gates, 0.1.1
A review of 0.1.0 found that the oracles pass (CI on the tag printed 490,846 of 490,846 `BidiTest.txt` cases and 91,707 of 91,707 `BidiCharacterTest.txt` lines), but nothing would catch a regression, and the conformance tests don't use the API callers use:
1. Both conformance tests end with `XCTAssertGreaterThan(passed, 0)`, so a change that broke every line but one would still pass CI. Make each test fail on any failing line that `expected-failures.txt` doesn't list, and on any listed line that passes. `testExpectedFailuresListIsValid` only counts entries: check that each entry names a real line in its file.
2. The conformance tests call the internal `resolveParagraphLevels` and `visualOrder(levels:)` through `@testable import`. Run both oracles through the public API (the resolved-text type with its visual runs and index maps, with line ranges covering the whole paragraph) so the shipped entry points are what's proved. Keep the internal checks as unit tests if they help.
3. The roadmap's pathological inputs include a 10 MB paragraph with no strong characters; `testLargeNoStrongCharacters` uses 1 MB, and the benchmark's 10 MB input is mixed. Add the no-strong case to the benchmark (full and quick mode) with the same 2.2x growth check, and record it in `docs/PERF.md`.
Done when: CI is green on both platforms with the stricter tests, a deliberately broken rule (try reversing W4 locally, don't commit it) makes CI fail, `CHANGELOG.md` has a 0.1.1 entry, and tag `v0.1.1` is pushed on a green commit. Then list "Move to BITS-Freeware" under Needs the Maintainer again.
