# Status

- **Current milestone:** M1 (Properties and paragraphs) — property lookups landed; paragraph splitting and level remain
- **Last done:** Bidi_Class/bracket/mirroring lookups over the generated tables with the @missing defaults folded in; the decoder strips the multi-line literal's chunk markers; tests check every range against the vendored files. Pushed 464a264, CI green.
- **Blocked on:** nothing.
- **Next step:** M1 — paragraph splitting (P1), the paragraph level from the first strong character skipping isolates (P2/P3), and an explicit LTR/RTL override; unit tests for P2/P3 with isolates including a never-closed isolate.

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
