# Roadmap

Goal: `swift-jpeg` 0.1.0 is a dependency-free Swift library (5.10+, macOS 13+, iOS 16+, and Linux) that decodes and encodes JPEG images as ITU-T Recommendation T.81 (ISO/IEC 10918-1) defines them, in the JFIF and EXIF containers, with pixels that match the reference decoder exactly and identical results on every platform.

Fixed choices:
- Swift Package Manager only, with one library product, `JPEG`, and an MIT license.
- No dependencies outside the Swift standard library and Foundation: no ImageIO, CoreGraphics, UIKit, AppKit, or libjpeg in the product.
- The specifications are ITU-T T.81 (09/92), JFIF 1.02 (ITU-T T.871), and the parts of EXIF 2.32 needed for orientation. Name them in `docs/SPEC.md`, cite sections and annexes by number, and write the rules in your own words.
- Decoding covers baseline and extended sequential DCT (8-bit and 12-bit), progressive DCT (spectral selection and successive approximation), Huffman coding, restart intervals, every chroma subsampling the standard allows (including 4:4:0 and odd factors), grayscale, YCbCr, CMYK and YCCK (with the Adobe marker's transform flag), and corrupt-but-recoverable data the way the reference does it (a missing EOI, a bad restart marker). Arithmetic coding and lossless and hierarchical modes give a clear "unsupported" error naming the feature.
- Exact pixels: the decoder uses the reference's "slow integer" IDCT and its fancy (triangle-filter) upsampling and YCbCr-to-RGB conversion, so its output matches `djpeg -dct int` byte for byte. Describe each in your own words in `docs/SPEC.md`; a decision may add the fast IDCT later as an option.
- The reference implementation, libjpeg-turbo (IJG license and modified BSD), at its latest stable release when M0 starts, vendored under `vendor/libjpeg-turbo/` with `SOURCE.md` naming the release, the commit, and the licenses. Its C sources are test tooling only: `scripts/build-reference.sh` builds `djpeg`, `cjpeg`, and `jpegtran` with the runner's C compiler and CMake if the runner has it (no setup action; else a small hand-written build list) into a scratch folder. They are never part of a product.
- The encoder writes baseline and progressive JFIF at a quality from 1 to 100 with the standard's example tables scaled the way the reference scales them, 4:4:4, 4:2:2, and 4:2:0, optional optimized Huffman tables, restart intervals, and EXIF orientation passed through.
- The library decodes to and encodes from plain pixel buffers it defines, and returns the image's metadata (density, orientation, ICC profile chunks joined, comments) without applying any of it.
- `scripts/check.sh` runs exactly what CI runs (`ubuntu-latest` and `macos-latest`, free on public repositories). It runs `swift test` through `scripts/run-bounded.py`.
- Safe by default: a malformed file is an error with the byte offset and the rule it breaks, never a crash or a hang, and limits on width, height, total pixels, scans in a progressive file, and marker size, each with a test.

Oracles:
- **The reference test images.** The vendored `testimages/` of libjpeg-turbo: each decodes to the pixels `djpeg -dct int` gives (RGB or grayscale PPM/PGM, and CMYK where it applies), byte for byte.
- **Fixtures made by the reference tool.** `scripts/make-fixtures.sh` uses the built `cjpeg` and `jpegtran` to write a committed set of images from a few committed source pictures: baseline at qualities 10, 50, 75, 90, and 100; each subsampling; grayscale; 12-bit; progressive with the default and a custom scan script; restart intervals; optimized Huffman tables; CMYK; and EXIF orientations 1 to 8. It records each with the SHA-256 of `djpeg -dct int`'s output in `manifest.json`. The decoder must match every one.
- **Cross-checks of the encoder.** Every image the encoder makes in the tests is decoded by `djpeg` from `check.sh`, which must accept it and give the same pixels as the library's own decoder; and at each quality the encoder's file is no more than 5% larger than `cjpeg`'s for the same input and settings, with PSNR against the source within 0.2 dB of `cjpeg`'s.
- **The specification.** Each part is a test with its section or annex in the name: every marker and its length checks, Huffman table building and decoding, DC prediction and its reset at restarts, the zigzag order, dequantization, each progressive scan kind and the rules on which scans may follow which, and the JFIF and EXIF fields read.
- **Malformed files.** A hand-written list in `Tests/Fixtures/bad-files.json`, each built by a committed script with its exact error or its recovered output: a missing SOI, a marker length past the end, a Huffman table with too many codes, a code that isn't in the table, a quantization table that's missing, a scan that names a missing component, a progressive scan out of order, a sampling factor of zero or above four, a size of zero, truncation inside a scan, and a missing EOI.
- **Fuzzing.** 100,000 mutated files (seeded) never crash or hang; record the run in `docs/FUZZ.md`.

Cases expected to fail for now are listed in `Tests/Conformance/expected-failures.txt`, one file and reason per line, and are never skipped silently. The harness fails on any failing case the list doesn't name, and on any listed case that passes, so the list only ever shrinks.

## M0: Skeleton, data, and CI
Package `JPEG`, `scripts/check.sh` (with `scripts/run-bounded.py`), `scripts/build-reference.sh`, `.github/workflows/ci.yml` (actions pinned to SHAs, `contents: read`), the vendored reference sources and test images with `SOURCE.md`, `scripts/make-fixtures.sh` and its committed output, and a harness that prints the pass count. Every case fails at first, so list them all.
Done when: `scripts/check.sh` passes locally and on CI, and `STATUS.md` records the starting pass counts.

## M1: Markers and entropy decoding
The marker parser, every table, Huffman decoding, DC prediction, and restart intervals, producing quantized coefficients.
Done when: section-named unit tests cover each rule, every reference image's and fixture's entropy-coded data decodes to exactly the number of blocks its frame and scans call for, ending at the next marker with no data left over, and every entry in `bad-files.json` that fails before the IDCT gives its error.

## M2: Baseline and extended decoding
Dequantization, the slow integer IDCT, upsampling, and color conversion for every sequential image, 8-bit and 12-bit.
Done when: every sequential reference image and fixture matches `djpeg -dct int` byte for byte.

## M3: Progressive decoding and recovery
Done when: every progressive image matches byte for byte, every recoverable corruption in `bad-files.json` gives the reference's output, every other entry gives its error, and `expected-failures.txt` is empty.

## M4: Encoder
Done when: the encoder cross-checks in the Oracles section hold at every quality, subsampling, and mode, and EXIF orientation and ICC profiles survive a round trip.

## M5: Limits, fuzzing, and performance
Done when: the fuzz run is recorded with zero crashes and hangs, each limit has a test, `docs/PERF.md` records release-mode numbers against the built `djpeg` on the same machine, decoding runs at no less than a quarter of its speed, and decode time grows no more than 2.2 times when the pixel count doubles.

## M6: Documentation and 0.1.0
README API guide (decoding, encoding, metadata, limits, and errors) with every example run by a test, and `CHANGELOG.md`.
Done when: the tag is pushed on a commit whose CI is green on both platforms, and `expected-failures.txt` is still empty. Then list "Move to BITS-Freeware" under Needs the Maintainer.
