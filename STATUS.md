# Status

- **Current milestone:** M4 (Neutrals and bracket pairs) — done: both oracles fully pass (BidiTest.txt 490846/490846, BidiCharacterTest.txt resolved levels 91707/91707), check.sh green, CI green on `0e2d152`.
- **Last done:** N0 with the bracket-pair identification (BD14-BD16): each pair takes the embedding direction unless the inside strong type and the type before the pair agree on the other one; BD14 pairs via a stack, BD15 canonicalises the angle brackets (U+2329/232A pair with U+3008/3009), BD16 caps nesting at 63; non-spacing marks after a changed bracket take its type. X9 now removes every class-BN character, not just U+200B (the oracle has no ZWJ-between-Hebrew exception). The BidiCharacterTest harness runs the resolved levels of every line.
- **Blocked on:** nothing.
- **Next step:** M5 (Lines and reordering): L2's reversal into visual order, L3/L4 (combining marks, mirroring) as options, the caller-given line ranges, the visual-runs API (range, level, direction per run), and the visual index map in both Unicode scalars and UTF-16 offsets. The `@Reorder` fields of both oracles are the gate.

## M5's gate (next)

Both oracle files carry a visual-order field (BidiTest.txt `@Reorder:`,
BidiCharacterTest.txt field 4). M5 adds `visualOrder(levels)` (reverse runs
from the highest level down to the lowest odd one, X9-removed characters
left out), the line-range API, the visual-run API, and the index map; then
`expected-failures.txt` must be empty.

## Starting pass counts (2026-12-12)

The algorithm is not implemented yet, so no conformance line passes. The
harness loads both files and counts the data lines:

| Suite | Data lines | Passed |
|---|---|---|
| BidiTest.txt | 493502 | 0 |
| BidiCharacterTest.txt | 91707 | 0 |

`expected-failures.txt` lists no individual lines yet (M0 only counts); as
milestones land, each expected-to-fail line is listed there with its reason.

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