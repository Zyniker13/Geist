# Status

- **Current milestone:** M3 (Weak types) — W1-W7 implemented over isolating run sequences; wiring them into the resolver.
- **Last done:** M3 step 1 (isolating run sequences, X10/BD13) and step 2 (W1-W7 with eight unit tests) pushed, CI green. The resolver was then aligned with the reference architecture: X9 removes only the five explicit formats and BN (the isolate controls stay and chain sequences), FSI takes its first-strong direction (or the paragraph's), PDI carries the enclosing level, and PDF respects the overflow counters.
- **Blocked on:** nothing.
- **Next step:** finish wiring the weak rules into `resolveLevels` over the sequences (the M3 gate), then M4 (neutrals N0/N1/N2 with the bracket pairs, and I1/I2).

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