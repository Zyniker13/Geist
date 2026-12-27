# Status

- **Current milestone:** M1 (Markers and entropy decoding) — done: the marker parser, the frame/table parsers, the Huffman decoder, the bit reader, the MCU-interleaved scan decoder with per-component DC prediction, ZRL/EOB, and restart intervals produce quantized coefficient blocks; 14 of 16 fixtures decode to their frame's exact block count; section-named unit tests cover each rule; the bad-files cases give their errors; check.sh green.
- **Last done:** M1 — the marker parser (T.81 Annex B) with the SOI check, segment lengths, fill bytes, and standalone markers; the frame header, DQT, and DHT parsers; the Huffman decoder with the canonical code construction and the standard's EXTEND rule; the bit reader; the zigzag order; the MCU-interleaved scan decoder with per-component DC prediction, ZRL, EOB, and restart-marker handling (DRI parsed, markers skipped, predictors reset); 15 section-named unit tests; bad-files.json with its generator and harness test. 14/16 fixtures decode (the two progressive ones are M3).
- **Blocked on:** nothing.
- **Next step:** M2 — dequantization, the slow integer IDCT, upsampling, and color conversion for every sequential image, 8-bit and 12-bit; every sequential reference image and fixture matches `djpeg -dct int` byte for byte.

## Starting pass counts (2026-12-27)

The library does not decode pixels at M1 (the entropy decoder stops at the
quantized coefficients); the pixel-match gate is M2.

| Suite | Cases | Entropy decode | Expected failures |
|---|---|---|---|
| Reference test images | 4 | pending M2 | 4 |
| Fixtures | 16 | 14 (2 progressive are M3) | 16 |

`expected-failures.txt` lists all cases until the pixel gate (M2) lands. The
fixtures were generated with libjpeg-turbo 3.2.2's `cjpeg` and `jpegtran` from
two committed source pictures; `scripts/make-fixtures.sh` regenerates them and
`scripts/check.sh` verifies the committed set is in sync.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-27: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-27: M0 — package, scripts, CI, vendored libjpeg-turbo 3.2.2, the
  fixture generator and its committed output, and the conformance harness.
- 2026-12-27: M1 — markers, tables, Huffman decoding, MCU-interleaved scan
  decoding with per-component DC prediction, restart intervals; 14/16 fixtures
  decode to their block count.