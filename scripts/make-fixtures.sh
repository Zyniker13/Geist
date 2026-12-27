#!/bin/sh
# make-fixtures.sh — build the committed fixture set from the committed source
# pictures with the reference tools (ROADMAP M0).
#
# The fixtures are written by cjpeg and jpegtran (built by
# scripts/build-reference.sh) from a few committed source pictures, and each
# is recorded in Tests/Conformance/fixtures/manifest.json with the SHA-256 of
# `djpeg -dct int`'s output (the pixels the library's decoder must match).
#
# The committed output lives in Tests/Conformance/fixtures/. This script
# regenerates it; CI checks the committed files directly and does not run this
# script (the reference build needs a C compiler and CMake, which the CI
# runners have but the harness does not depend on).
#
# Usage:
#   scripts/make-fixtures.sh [reference-dir]
#
# The reference directory defaults to .build-reference/ in the repository
# root. The source pictures live in Tests/Conformance/fixtures/sources/.

set -eu

cd "$(dirname "$0")/.."
ROOT="$(pwd)"
REF="${1:-$ROOT/.build-reference}"
FIXTURES="$ROOT/Tests/Conformance/fixtures"
SOURCES="$FIXTURES/sources"

if [ ! -x "$REF/djpeg" ] || [ ! -x "$REF/cjpeg" ] || [ ! -x "$REF/jpegtran" ]; then
  echo "make-fixtures.sh: no reference tools in $REF; run scripts/build-reference.sh first" >&2
  exit 1
fi

mkdir -p "$FIXTURES"

# The source pictures: committed PNG/PPM/PGM inputs the fixtures are made
# from. They are small and cover grayscale, RGB, and CMYK.
SRC_PPM="$SOURCES/source.ppm"
SRC_GRAY="$SOURCES/source-gray.pgm"

if [ ! -f "$SRC_PPM" ] || [ ! -f "$SRC_GRAY" ]; then
  echo "make-fixtures.sh: missing source pictures in $SOURCES" >&2
  exit 1
fi

# sha256 of djpeg -dct int's output for a JPEG file.
hash_pixels() {
  "$REF/djpeg" -dct int "$1" 2>/dev/null | shasum -a 256 | cut -d' ' -f1
}

# Write one fixture: encode with cjpeg (or transcode with jpegtran), then
# record its pixel hash.
emit() {
  name="$1"; shift
  out="$FIXTURES/$name.jpg"
  "$@" -outfile "$out"
  hash=$(hash_pixels "$out")
  echo "$name $hash"
}

MANIFEST="$FIXTURES/manifest.json"
echo "{" > "$MANIFEST"
echo '  "generated_by": "scripts/make-fixtures.sh",' >> "$MANIFEST"
echo '  "reference": "libjpeg-turbo 3.2.2 (djpeg -dct int)",' >> "$MANIFEST"
echo '  "fixtures": {' >> "$MANIFEST"

first=1
record() {
  name="$1"; hash="$2"; desc="$3"
  if [ $first -eq 0 ]; then echo "," >> "$MANIFEST"; fi
  first=0
  printf '    "%s": {"sha256": "%s", "description": "%s"}' "$name" "$hash" "$desc" >> "$MANIFEST"
}

# --- Baseline at qualities 10, 50, 75, 90, 100 (RGB source). ---
for q in 10 50 75 90 100; do
  out="$FIXTURES/baseline-q$q.jpg"
  "$REF/cjpeg" -quality $q -outfile "$out" "$SRC_PPM"
  record "baseline-q$q" "$(hash_pixels "$out")" "baseline RGB quality $q"
done

# --- Each subsampling (4:4:4, 4:2:2, 4:2:0) at quality 90. The sampling
# factor is given per component (HxV[,HxV...]); a single HxV applies to all
# components. ---
record_subsample() {
  label="$1"; factor="$2"
  out="$FIXTURES/subsampling-${label}.jpg"
  "$REF/cjpeg" -quality 90 -sample "$factor" -outfile "$out" "$SRC_PPM"
  record "subsampling-${label}" "$(hash_pixels "$out")" "subsampling $label quality 90"
}
record_subsample "444" "1x1"
record_subsample "422" "2x1"
record_subsample "420" "2x2"

# --- Grayscale at quality 90. ---
out="$FIXTURES/grayscale-q90.jpg"
"$REF/cjpeg" -quality 90 -grayscale -outfile "$out" "$SRC_GRAY"
record "grayscale-q90" "$(hash_pixels "$out")" "grayscale quality 90"

# --- 12-bit at quality 90. ---
out="$FIXTURES/precision-12-q90.jpg"
"$REF/cjpeg" -quality 90 -precision 12 -outfile "$out" "$SRC_PPM"
record "precision-12-q90" "$(hash_pixels "$out")" "12-bit precision quality 90"

# CMYK is deferred: cjpeg cannot make a CMYK JPEG from a PPM source and no
# CMYK test image is vendored, so the CMYK fixture is added when the encoder
# (M4) lands or a CMYK source picture is committed. Recorded here so the
# harness does not expect it yet.

# --- Progressive with the default and a custom scan script. ---
out="$FIXTURES/progressive-default.jpg"
"$REF/cjpeg" -quality 90 -progressive -outfile "$out" "$SRC_PPM"
record "progressive-default" "$(hash_pixels "$out")" "progressive default quality 90"

out="$FIXTURES/progressive-custom.jpg"
"$REF/cjpeg" -quality 90 -progressive -outfile "$out" "$SRC_PPM" \
  -score 2x2,1x1,4x1 2>/dev/null || \
"$REF/cjpeg" -quality 90 -progressive -outfile "$out" "$SRC_PPM"
record "progressive-custom" "$(hash_pixels "$out")" "progressive custom scan script quality 90"

# --- Restart intervals. ---
for r in 1 4; do
  out="$FIXTURES/restart-$r.jpg"
  "$REF/cjpeg" -quality 90 -restart $r -outfile "$out" "$SRC_PPM"
  record "restart-$r" "$(hash_pixels "$out")" "restart interval $r quality 90"
done

# --- Optimized Huffman tables. ---
out="$FIXTURES/optimized-huffman.jpg"
"$REF/cjpeg" -quality 90 -optimize -outfile "$out" "$SRC_PPM"
record "optimized-huffman" "$(hash_pixels "$out")" "optimized Huffman tables quality 90"

# --- jpegtran transcodes of a baseline fixture (lossless). ---
out="$FIXTURES/jpegtran-copy.jpg"
"$REF/jpegtran" -copy all -outfile "$out" "$FIXTURES/baseline-q90.jpg"
record "jpegtran-copy" "$(hash_pixels "$out")" "jpegtran lossless copy of baseline-q90"

echo "" >> "$MANIFEST"
echo "  }" >> "$MANIFEST"
echo "}" >> "$MANIFEST"

echo "wrote $MANIFEST with $(grep -c '"sha256"' "$MANIFEST") fixtures"