#!/bin/sh
# check.sh — runs exactly what CI runs: build, test, and regenerate tables.
#
# Usage:
#   scripts/check.sh          full check (build + test + regenerate tables)
#   scripts/check.sh --quick  quick mode (build + test, skip table regen)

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
  echo "== regenerate tables =="
  python3 scripts/generate-tables.py
  git diff --exit-code -- Sources/UnicodeBidi/Generated/ || {
    echo "Tables are out of date. Run scripts/generate-tables.py and commit."
    exit 1
  }
fi

echo "== benchmark (quick) =="
# The M6 gate: the 5 MB -> 10 MB growth must stay under 2.2x. Release mode
# only; the benchmark exits non-zero when the growth exceeds the limit.
swift build -c release
.build/release/bidi-benchmark --quick

echo "== check.sh: OK =="