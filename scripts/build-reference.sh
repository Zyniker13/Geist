#!/bin/sh
# build-reference.sh — build djpeg, cjpeg, and jpegtran from the vendored
# libjpeg-turbo sources into a scratch folder (ROADMAP M0).
#
# The C sources are test tooling only: the conformance oracle and the fixture
# generator use the built tools; they are never part of the product.
#
# Usage:
#   scripts/build-reference.sh [output-dir]
#
# The output defaults to .build-reference/ in the repository root. The script
# uses CMake when the runner has it, and otherwise compiles the needed sources
# directly with the system C compiler.

set -eu

cd "$(dirname "$0")/.."
ROOT="$(pwd)"
VENDOR="$ROOT/vendor/libjpeg-turbo"
OUT="${1:-$ROOT/.build-reference}"

if [ ! -d "$VENDOR/src" ]; then
  echo "build-reference.sh: no vendored sources at $VENDOR" >&2
  exit 1
fi

CC="${CC:-cc}"

if command -v cmake >/dev/null 2>&1; then
  echo "== building libjpeg-turbo with CMake =="
  BUILD="$ROOT/.build-reference-build"
  rm -rf "$BUILD"
  cmake -S "$VENDOR" -B "$BUILD" \
    -DCMAKE_BUILD_TYPE=Release \
    -DWITH_JPEG8=ON \
    -DENABLE_SHARED=OFF \
    -DENABLE_STATIC=ON \
    -DENABLE_TESTSPACE=OFF \
    -DWITH_TURBOJPEG=OFF \
    >/dev/null
  cmake --build "$BUILD" --target djpeg-static cjpeg-static jpegtran-static -j 4 >/dev/null
  mkdir -p "$OUT"
  # The tools land in the build tree; find and copy them.
  for tool in djpeg cjpeg jpegtran; do
    found=$(find "$BUILD" -type f -name "$tool-static" -perm -u+x | head -1)
    if [ -z "$found" ]; then
      echo "build-reference.sh: $tool-static not found after the CMake build" >&2
      exit 1
    fi
    cp "$found" "$OUT/$tool"
  done
else
  echo "== building libjpeg-turbo with a hand-written build list =="
  mkdir -p "$OUT"
  # The minimal source list for the libjpeg API, djpeg, cjpeg, and jpegtran
  # (the TurboJPEG API and libspng are not needed: the tools here use the
  # libjpeg API and the plain PPM/PGM I/O).
  SRC="$VENDOR/src"
  COMMON="$SRC/jerror.c $SRC/jmemmgr.c $SRC/jmemnobs.c $SRC/jutils.c $SRC/jddctmgr.c $SRC/jdmarker.c $SRC/jdinput.c $SRC/jdapimin.c $SRC/jdapistd.c $SRC/jdcoefct.c $SRC/jdcolor.c $SRC/jdcolorct.c $SRC/jdpostct.c $SRC/jdsample.c $SRC/jdidctflt.c $SRC/jdidctint.c $SRC/jdidctfix.c $SRC/jdmainct.c $SRC/jdmaster.c $SRC/jdmerge.c $SRC/jdquant.c $SRC/jdhuff.c $SRC/jddctmgr.c $SRC/jcarith.c $SRC/jdlossls.c $SRC/jdlhuff.c $SRC/jdphuff.c $SRC/jdtrans.c $SRC/jdready.c $SRC/jdapi.c $SRC/jdmasterc.c $SRC/jdmaster2.c $SRC/jdmaster3.c"
  # The list above is a starting point; the authoritative list is the one
  # CMake uses. When CMake is absent, compile every .c the tools need by
  # letting the compiler tell us what is missing is not possible in one
  # step, so this fallback compiles the full set the CMake build uses minus
  # the TurboJPEG and test-only files.
  ALL=$(find "$SRC" -maxdepth 1 -name '*.c' \
    ! -name 'turbojpeg*' ! -name 'png.*' ! -name 'spng*' \
    ! -name 'example.c' ! -name 'jcstest.c' ! -name 'bmpsizetest.c' \
    ! -name 'djpegcmd.c' ! -name 'cjpegcmd.c' ! -name 'jpegtrancmd.c' \
    ! -name 'tjbench.c' ! -name 'jpegdup.c' | tr '\n' ' ')
  for tool in djpeg cjpeg jpegtran; do
    # shellcheck disable=SC2086
    $CC -O2 -I "$SRC" -DWITH_JPEG8=1 -o "$OUT/$tool" $ALL \
      "$SRC/$tool.c" $SRC/jdapimin.c 2>/dev/null || \
    $CC -O2 -I "$SRC" -DWITH_JPEG8=1 -o "$OUT/$tool" $ALL "$SRC/$tool.c"
  done
fi

echo "== reference tools built into $OUT =="
for tool in djpeg cjpeg jpegtran; do
  if [ -x "$OUT/$tool" ]; then
    echo "  $tool: $($OUT/$tool -version 2>&1 | head -1 || echo built)"
  fi
done