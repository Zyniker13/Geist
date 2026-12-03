# Status

- **Current milestone:** M2 (Parser and serializer)
- **Last done:** M1 — percent-encoding, IPv4/IPv6 parsing and serialization,
  opaque hosts, forbidden code points.
- **Next step:** M2, the basic URL parser state machine and serializer.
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
- 2026-12-03: M1 done — IPv4 parser (dotted/hex/octal, <4-part padding) and
  serializer, IPv6 parser (compression, embedded IPv4, validation errors) and
  serializer (shortest form), forbidden host/domain code points, opaque hosts.
  26 IPv4/IPv6 + 7 host unit tests, all green; percent-encoding.json 7/7.
