# Status

- **Current milestone:** M5 (Lines and reordering) — done: every line of both files passes including the visual order, `expected-failures.txt` is empty, and the unit tests cover a paragraph split into several lines. check.sh green on `457a1d9`.
- **Last done:** L2's visual order (`visualOrder`) is checked against both oracles' order fields (BidiTest.txt `@Reorder`, BidiCharacterTest.txt field 4): 490846/490846 and 91707/91707. The public API landed: `resolveText` returns the levels, the visual runs (scalar range, level, direction), the visual order, and the index maps in both Unicode scalars and UTF-16 offsets; `resolveParagraphLevels` takes caller-given line ranges so L1 applies per line; the L3 option joins combining marks and the L4 option applies the mirroring glyphs. Seven unit tests cover a single line, an RTL reversal, a multi-line paragraph, the UTF-16 maps, and both options. `expected-failures.txt` is empty.
- **Blocked on:** nothing.
- **Next step:** M6 (Performance and limits): the 10 MB benchmark and `docs/PERF.md` in release mode, the ≤ 2.2× growth from 5 MB to 10 MB, and the pathological inputs (100,000 nested isolates, 100,000 unmatched brackets, a 10 MB paragraph with no strong characters) staying linear with no stack overflow. Then M7 (README API guide, CHANGELOG, tag v0.1.0).

## Starting pass counts (2026-12-12)

The algorithm is not implemented yet, so no conformance line passes. The
harness loads both files and counts the data lines:

| Suite | Data lines | Passed |
|---|---|---|
| BidiTest.txt | 493502 | 0 |
| BidiCharacterTest.txt | 91707 | 0 |

`expected-failures.txt` is now empty (M5): every line of both files passes,
levels and visual order.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-12: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-12: M2 explicit-level conformance gate: resolver control-level fix
  and LRE/LRO code-point swap fix; 13255 explicit cases pass.
- 2026-12-12: harness rewritten to the oracle's true per-bitset semantics
  (verified against the ImageScript reference); 9672 pass under the strict
  X-only M2 gate; the rest need W (M3) or I1/I2 (M4).
- 2026-12-12: M3 steps 1-3 (isolating run sequences, W1-W7, X-stage
  alignment) and the full pipeline (N1/N2, I1/I2): 360931 of 490846 pass.
- 2026-12-12: FSI strong-less fix, L1 line rule, reference-accurate X1-X8
  restructure, PDI guards: BidiTest.txt fully passes (490846/490846).
- 2026-12-12: M4 N0/BD14-BD16 and class-BN X9 removal: BidiCharacterTest.txt
  fully passes (91707/91707); both oracles green.
- 2026-12-12: M5 L2 visual order on both oracles, the public API (visual
  runs, index maps, line ranges, L3/L4 options): expected-failures empty.