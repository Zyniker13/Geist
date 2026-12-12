# Status

- **Current milestone:** M3 (Weak types) — the full level pipeline (X, W1-W7, N1/N2, I1/I2) is in; the gate is at 360931 of 490846 BidiTest.txt lines.
- **Last done:** M3 steps 1-3 pushed (isolating run sequences X10/BD13, W1-W7, X-stage alignment), CI green. Then the full resolution pipeline landed in `ResolvedLevels.swift`: weak rules per sequence, neutral runs (N1/N2), implicit levels (I1/I2), X9 removals at -1. The conformance gate now runs every line (no skips): 360931 pass, 129915 fail. The failures are the line rules (L1: separators and trailing whitespace take the paragraph level) and the bracket pairs (N0), which is M4/M5 work.
- **Blocked on:** nothing.
- **Next step:** M4 — the bracket pairs (N0 with BD14-BD16), which unblocks the bracket cases; then the line rules (L1) for the separator cases. M5 (visual order) follows.

## The remaining 129915 failures decompose into

- **Line rule L1** (M5, but the oracle's blocks include separators/WS after
  embeddings): `LRE S; 3` expects S at the paragraph level (0), the pipeline
  gives the embedding level (2). The file's header says L1/L2 are assumed
  single-line; the oracle still tests them, so they land with M5's line rules.
- **Bracket pairs N0** (M4): the ON cases between brackets need the pair
  identification (BD14-BD16) before N1/N2 can resolve them.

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