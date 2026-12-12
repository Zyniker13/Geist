# Status

- **Current milestone:** M6 (Performance and limits) — done: the benchmark, `docs/PERF.md`, and the pathological-input tests are in; check.sh green on `cc6ad55` (46 unit tests, both oracles, `expected-failures.txt` empty, quick benchmark growth 2.11x under the 2.2x limit).
- **Last done:** the `bidi-benchmark` executable resolves and reorders 10 MB of mixed Latin, Hebrew, Arabic, digits, and brackets (with embeddings and isolates) in release mode and checks the 5 MB -> 10 MB growth stays under 2.2x, exiting non-zero when it does; `scripts/check.sh` runs it in quick mode. `docs/PERF.md` records the release-mode numbers: ~2.6 MB/s on mixed content, growth 2.01x (linear). The pathological-input tests cover 100,000 nested isolates, 100,000 unmatched brackets (BD16's stack of 63), a large no-strong paragraph (P3), the depth limit of 125, and the bracket stack limit — all linear with no stack overflow. The 10 MB no-strong case moved to the benchmark so the suite builds its inputs quickly (the pathological tests went from 141 s to 10.6 s).
- **Blocked on:** nothing.
- **Next step:** M7 (Documentation and 0.1.0): the README API guide with examples verified against the real API by a test, `CHANGELOG.md`, and tag `v0.1.0` on a commit whose CI is green on both platforms, with `expected-failures.txt` still empty. Then list "Move to BITS-Freeware" under Needs the Maintainer.

## Starting pass counts (2026-12-12)

The algorithm is not implemented yet, so no conformance line passes. The
harness loads both files and counts the data lines:

| Suite | Data lines | Passed |
|---|---|---|
| BidiTest.txt | 493502 | 0 |
| BidiCharacterTest.txt | 91707 | 0 |

`expected-failures.txt` is empty (since M5): every line of both files passes,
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
- 2026-12-12: M6 benchmark + PERF.md + pathological tests: growth 2.01x
  (linear), quick mode in check.sh.