# Status

- **Current milestone:** M1 (Percent-encoding and hosts without IDNA)
- **Last done:** M0 — skeleton, CI, vendored oracles, conformance harness.
- **Next step:** M1, as `ROADMAP.md` describes it.
- **Blocked on:** nothing.

## M0 starting pass counts (2026-12-03)

Baseline recorded at M0 completion; the harness fails on any
unexpected-pass, so the expected-failure list only ever shrinks.

| Suite | Passed | Total |
|---|---|---|
| percent-encoding.json | 7 | 7 |
| toascii.json | 19 | 87 |
| urltestdata.json | 275 | 915 |

`IdnaTestV2.txt` (Unicode UTS #46 v18.0.0) is vendored but not yet wired
into the harness; it is exercised once M1/M2 implement ToASCII/ToUnicode.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-03: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-12-03: M0 done — `scripts/check.sh`, CI (ubuntu+macos), vendored
  WPT + Unicode IDNA oracles with SOURCE.md, conformance harness loads
  every case and prints per-file pass counts; expected-failures.txt
  (711 lines) gates the stubs. check.sh green locally; starting counts
  recorded above.
- 2026-12-03: fixed red M0 CI (run 47202881509): dropped
  swift-actions/setup-swift@v2 (no Ubuntu 26.04 support; standalone 6.0.3
  toolchain breaks against Xcode 26.6 SDK on macos-latest) in favor of the
  runner's preinstalled Swift (ADR-0001). check.sh green locally.
