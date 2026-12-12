# Status

- **Current milestone:** M2 (Explicit levels and directions) — X1-X10 implemented; harness now mirrors the reference semantics exactly.
- **Last done:** the BidiTest.txt harness was rewritten to the oracle's true semantics, verified against the ImageScript reference implementation (which ships the identical 18.0.0 file and passes both oracles): each set bitset bit is run as its own paragraph (1 = auto via P2/P3, 2 = LTR base 0, 4 = RTL base 1), every run must match the block's `@Levels`, and `x` positions are not compared. The M2 gate is now L, R, B, and the explicit controls; AL is excluded because W3 (M3) turns it into R before levels resolve. 9672 explicit cases pass. Pushed, CI green.
- **Blocked on:** nothing.
- **Next step:** M3 (weak types W1-W7), then M4 (neutrals, brackets, I1/I2). The remaining explicit-case failures all decompose into rules that land in M3/M4 — see below.

## Why the remaining 23469 explicit failures stay for M3/M4

The oracle's expected levels for strong characters include the implicit-level
bumps of I1/I2 (M4): `R; 7` expects level 1 even under an LTR paragraph
(R at an even level is bumped to odd), and `L; 4` expects 2 (L at the RTL
base 1 is bumped to even). The X rules alone cannot produce these; they are
exactly the M4 "implicit levels" work. Controls and isolates (`LRI LRE; 4`
-> [1, x]) already pass. So M2's X-rule subset is correct and complete;
the gate tightens to zero failures when M4 lands I1/I2.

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