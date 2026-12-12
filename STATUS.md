# Status

- **Current milestone:** M0 (Skeleton, data, and CI) — package, generator, harness, and CI landed
- **Last done:** Package `UnicodeBidi`, `scripts/check.sh` (build + test + table regen with `git diff --exit-code`), `.github/workflows/ci.yml` (ubuntu + macos, `contents: read`, checkout pinned to a SHA), the vendored Unicode 18.0.0 files with `SOURCE.md`, the table generator (`scripts/generate-tables.py`), and the conformance harness that loads both files and prints the pass count per file. check.sh green locally.
- **Blocked on:** nothing.
- **Next step:** M1 (Properties and paragraphs): Bidi_Class / bracket / mirroring lookups, paragraph splitting (P1), and the paragraph level from the first strong character (P2/P3).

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
