# Status

- **Current milestone:** M1 (Properties and paragraphs) — done; Done-when met
- **Last done:** P1 paragraph splitting and the P2/P3 paragraph level (first strong character, skipping isolates, never-closed isolate skips to the end). Pushed 5fee377, CI green. M1's Done-when: every Bidi_Class matches DerivedBidiClass.txt, every bracket/mirroring entry matches its file, P2/P3 covered with isolates including a never-closed one.
- **Blocked on:** nothing.
- **Next step:** M2 (Explicit levels and directions): rules X1 to X10 — embeddings, overrides, isolates, the directional status stack with its depth limit and overflow counters, removed characters (X9), isolating run sequences (X10, BD13).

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
