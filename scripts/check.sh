#!/bin/sh
# check.sh — runs exactly what CI runs: build and test.
#
# Usage:
#   scripts/check.sh          full check (build + test)
#   scripts/check.sh --quick  quick mode (build + test, no benchmark)
#
# M6 adds a benchmark to the full check; --quick skips it.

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
swift test

if [ "$QUICK" -eq 0 ]; then
  # M6: benchmark runs here in full mode.
  :
fi

echo "== check.sh: OK =="
