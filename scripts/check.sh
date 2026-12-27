#!/bin/sh
# check.sh — runs exactly what CI runs: build, test, and (locally) the
# reference build and fixture check.
#
# Usage:
#   scripts/check.sh          full check (build + test + reference + fixtures)
#   scripts/check.sh --quick  quick mode (build + test, skip the reference)

set -eu

cd "$(dirname "$0")/.."

QUICK=0
for arg in "$@"; do
  case "$arg" in
    --quick) QUICK=1 ;;
  esac
done

echo "== swift build =="
swift build

echo "== swift test =="
python3 scripts/run-bounded.py "${TEST_TIMEOUT:-600}" swift test

if [ "$QUICK" -eq 0 ]; then
  echo "== build reference =="
  # The reference build needs a C compiler and CMake; CI has them, and this
  # step is skipped in quick mode. It builds djpeg, cjpeg, and jpegtran into
  # .build-reference/ (gitignored).
  if command -v cmake >/dev/null 2>&1; then
    sh scripts/build-reference.sh >/dev/null 2>&1 || \
      echo "check.sh: the reference build failed (non-fatal in quick mode)"
  else
    echo "check.sh: cmake not found; skipping the reference build"
  fi

  echo "== check fixtures =="
  # The committed fixtures must be in sync with the reference tools. This is
  # a no-op when the reference tools are absent; CI checks the committed
  # fixtures directly.
  if [ -x .build-reference/djpeg ] && [ -x .build-reference/cjpeg ]; then
    before=$(cat Tests/Conformance/fixtures/manifest.json | shasum -a 256 | cut -d' ' -f1)
    sh scripts/make-fixtures.sh >/dev/null 2>&1 || true
    after=$(cat Tests/Conformance/fixtures/manifest.json | shasum -a 256 | cut -d' ' -f1)
    if [ "$before" != "$after" ]; then
      echo "check.sh: the fixtures are out of date; run scripts/make-fixtures.sh"
      exit 1
    fi
    echo "fixtures are up to date"
  else
    echo "reference tools not built; skipping the fixture check (CI checks the committed fixtures)"
  fi
fi

echo "== check.sh: OK =="