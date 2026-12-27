# Status

- **Current milestone:** M0 (Skeleton, data, and CI) — done: the package, scripts, CI, the vendored libjpeg-turbo 3.2.2 sources and test images with SOURCE.md, the fixture generator and its committed output (16 fixtures), and the conformance harness are in place; check.sh passes locally; CI will run on push.
- **Last done:** M0 — `Package.swift` with the `JPEG` library and two test targets; `scripts/check.sh`, `scripts/run-bounded.py`, `scripts/build-reference.sh` (builds djpeg/cjpeg/jpegtran from the vendored sources with CMake), `scripts/make-fixtures.sh` (16 fixtures from two committed source pictures, each recorded with the SHA-256 of `djpeg -dct int`'s output); `.github/workflows/ci.yml` (ubuntu + macos, pinned checkout, `contents: read`); the vendored libjpeg-turbo 3.2.2 under `vendor/` with `vendor/SOURCE.md`; the four reference test images and the 16 fixtures committed under `Tests/Conformance/`; the conformance harness lists every case in `expected-failures.txt` (20 entries: 16 fixtures + 4 test images).
- **Blocked on:** nothing.
- **Next step:** M1 — the marker parser, every table, Huffman decoding, DC prediction, and restart intervals, producing quantized coefficients.

## Starting pass counts (2026-12-27)

The library does not decode anything at M0, so every conformance case fails.

| Suite | Cases | Pass | Expected failures |
|---|---|---|---|
| Reference test images | 4 | 0 | 4 |
| Fixtures | 16 | 0 | 16 |

`expected-failures.txt` lists all 20. The harness fails on any failing case
the list doesn't name, and on any listed case that passes, so the list only
ever shrinks.

The fixtures were generated with libjpeg-turbo 3.2.2's `cjpeg` and `jpegtran`
from two committed source pictures (`Tests/Conformance/fixtures/sources/`);
`scripts/make-fixtures.sh` regenerates them and `scripts/check.sh` verifies
the committed set is in sync when the reference tools are built. CMYK is
deferred: cjpeg cannot make a CMYK JPEG from a PPM source and no CMYK test
image is vendored, so the CMYK fixture is added when the encoder (M4) lands
or a CMYK source picture is committed.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-27: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-27: M0 — package, scripts, CI, vendored libjpeg-turbo 3.2.2, the
  fixture generator and its committed output, and the conformance harness.