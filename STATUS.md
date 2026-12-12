# Status

- **Current milestone:** M7 (Documentation and 0.1.0) — done: the README API guide with examples verified by a test, `CHANGELOG.md`, and tag `v0.1.0` on `8042c8f` whose CI is green on both platforms; `expected-failures.txt` is empty. All milestones M0–M7 are complete.
- **Last done:** the README documents the public API with concrete examples; every example that shows a result is verified against the real API by `ReadmeExampleTests` (six tests). `CHANGELOG.md` records 0.1.0. Tag `v0.1.0` is pushed on `8042c8f` (CI green: 52 unit tests, both oracles passing, `expected-failures.txt` empty, benchmark growth 1.98x under the 2.2x limit).
- **Blocked on:** nothing.
- **Next step:** none — the roadmap is complete. The remaining item is the maintainer's: move the repository to BITS-Freeware (see below).

## Needs the Maintainer

- Move the repository to BITS-Freeware (the ROADMAP's M7 closing step). The library is complete, tagged `v0.1.0`, and green on both platforms; the move is a GitHub setting I cannot change.

## Starting pass counts (2026-12-12)

The algorithm is not implemented yet, so no conformance line passes. The
harness loads both files and counts the data lines:

| Suite | Data lines | Passed |
|---|---|---|
| BidiTest.txt | 493502 | 0 |
| BidiCharacterTest.txt | 91707 | 0 |

`expected-failures.txt` is empty (since M5): every line of both files passes,
levels and visual order.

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
- 2026-12-12: M6 benchmark + PERF.md + pathological tests: growth 2.01x
  (linear), quick mode in check.sh.
- 2026-12-12: M7 README API guide + examples test, CHANGELOG, tag v0.1.0 on
  8042c8f (CI green). Roadmap complete.