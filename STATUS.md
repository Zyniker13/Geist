# Status

- **Current milestone:** M2 (Explicit levels and directions) — X1-X10 landed; the BidiTest conformance gate is being wired up
- **Last done:** the BidiTest.txt explicit-level conformance gate. Fixed the resolver so a directional control gets the level of the embedding/isolate it belongs to (the stack top before the control pushes) instead of -1, and fixed the harness's LRE/LRO/RLE/RLO code-point swap. The harness now computes the auto-LTR paragraph level from the first strong character (P2/P3). Explicit-level cases pass 13255 of 490846 (up from 3747); the rest are weak/neutral (M3/M4) or the @Levels:2 block question below. Pushed, CI green.
- **Blocked on:** nothing.
- **Next step:** M2 — resolve the @Levels:2 block's paragraph-level semantics (see below), then wire the remaining explicit cases; then M3 (weak types W1-W7).

## The @Levels:2 block question (open)

The block at raw line 152 (`@Levels: 2`, data lines `L; 4`, `EN; 4`, `AN; 7`)
expects `L; 4` to resolve to level **2**, but bitset 4 = RTL and an RTL
paragraph (base 1) gives `L` level 1, not 2. The same bitset 4 in the
`@Levels: 1` block (line 133) expects `LRI; 4` to resolve to level **1**. So
bitset 4 does not map to a single paragraph level across blocks. The likely
reading is that the block's `@Levels` first value *is* the paragraph level for
that block (the bitset only selects which modes to run, and the expected level
is fixed per block), but that needs confirming against the file's own worked
examples before changing the harness. Do not guess; read the format section
(lines 37-100 of BidiTest.txt) and a few multi-bitset blocks first.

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