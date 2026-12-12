# Status

- **Current milestone:** M2 (Explicit levels and directions) — X1-X10 landed; the BidiTest conformance gate remains
- **Last done:** resolveLevels resolves the embedding level from the explicit controls (LRE/RLE/LRO/RLO/PDF/LRI/RLI/FSI/PDI), the directional status stack with its depth limit of 125 and overflow counters, removed characters (X9), and isolating run sequences. ExplicitLevelTests covers embedding/override, depth limit, removed characters, isolates, never-closed isolate, nested isolates, RTL base. Pushed 8480416, CI green.
- **Blocked on:** nothing.
- **Next step:** M2 — wire the BidiTest.txt lines that need no weak/neutral resolution into the conformance harness and get them passing; then M3 (weak types W1-W7).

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
