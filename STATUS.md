# Status

- **Current milestone:** M3 (Weak types) — done: every BidiTest.txt line passes (490846 of 490846), check.sh green.
- **Last done:** the X stage was restructured to the reference's exact X1-X8 semantics (LRO/RLO push raised levels with an override marker; X8 rewrites types, not levels; PDI takes the type of the entry it pops to; unmatched PDIs do nothing; PDF respects the isolate/embedding overflow counters; FSI with no strong inside behaves like LRI). L1 (the line rule) landed: S/B always take the paragraph level; trailing WS/isolate controls take it when the next non-trailing character is the line end or a separator, with X9-removed characters transparent. The conformance gate runs every BidiTest.txt line: 490846 passed, 0 failed. The depth-limit unit test now asserts the real X5a behavior (levels never exceed 125; even max 124 from base 0, odd max 125 from base 1).
- **Blocked on:** nothing.
- **Next step:** M4's second gate — the resolved levels of every BidiCharacterTest.txt line (91707 lines; the file gives code points, paragraph direction, and per-character levels, with brackets and mirroring in scope via N0/BD14-BD16). Then M5 (L2 visual order, line ranges, visual-run API).

## The BidiCharacterTest.txt gate (next)

The file's format (from its header): five semicolon-separated fields —
code points, paragraph direction (0 LTR, 1 RTL, 2 auto), the resolved
paragraph embedding level, the per-character resolved levels (`x` for the
X9-removed characters), and the visual order (M5). The harness must run
`resolveParagraphLevels` per line at the given direction and compare the
levels; brackets need N0 (BD14-BD16) first, which is the remaining M4 work.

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