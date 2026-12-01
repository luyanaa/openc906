#!/usr/bin/env bash
#------------------------------------------------------------------------------
# Strict lint gate for the whole core.
#
# run_core_smoke.sh has to pass -Wno-fatal so that Verilator turns the legacy
# tree's warnings into notices.  That makes the smoke a good "does it still
# run" gate and a bad "did we add a new structural problem" gate.  This script
# is the second gate: it elaborates the same file set with --lint-only, fails
# on any %Error, and compares the per-code warning histogram against
# lint_baseline.txt so that a new MULTIDRIVEN, WIDTHTRUNC, IMPLICIT, ... shows
# up as a failure instead of scrolling past.
#
# Usage:
#   ./run_core_lint.sh            # check against lint_baseline.txt
#   ./run_core_lint.sh --update   # rewrite lint_baseline.txt (review the diff!)
#------------------------------------------------------------------------------
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../../../.." && pwd)
OUT=${OUT:-"$HERE/out/core_lint"}
BASE="$HERE/lint_baseline.txt"
mkdir -p "$OUT"

export CODE_BASE_PATH="$ROOT/C906_RTL_FACTORY"
cd "$ROOT/smart_run/vwork" || exit 1

verilator --lint-only --timing \
    -Wno-fatal -Wno-BLKANDNBLK -Wno-UNOPTFLAT \
    -DNO_INACTIVITY -DNO_DUMP -Diverilog=1 -DIVERILOG_SIM -DRVV_R2_SMOKE \
    --top-module tb \
    -f "$CODE_BASE_PATH/gen_rtl/filelists/C906_asic_rtl.fl" \
    -f "$CODE_BASE_PATH/gen_rtl/filelists/tdt_dmi_top_rtl.fl" \
    -f ../logical/filelists/smart.fl -f ../logical/filelists/tb.fl \
    >"$OUT/lint.log" 2>&1

# Real errors even with -Wno-fatal.  Verilator prints them as "%Error-<CODE>:"
# when the failure has a warning code and as a bare "%Error:" when it does not
# (a duplicate declaration, for instance), so both forms have to be caught; the
# closing "Exiting due to N error(s)" line is the summary, not a fifth error.
grep -E '^%Error' "$OUT/lint.log" | grep -v '^%Error: Exiting due to' >"$OUT/errors.txt"
if [ -s "$OUT/errors.txt" ]; then
    echo "FAIL core lint: $(wc -l < "$OUT/errors.txt") error(s)"
    sed -n "1,40p" "$OUT/errors.txt"
    exit 1
fi

# Warning histogram, one "CODE COUNT" pair per line.
#
# TIMESCALEMOD is excluded on purpose.  It does not describe a module's design,
# it counts how many modules in the tree lack a `timescale while the testbench
# has one, so adding a file moves it by one for a reason nobody has to review
# and a real regression would hide in that drift.  The count is still printed.
grep -oE '%Warning-[A-Z0-9]+' "$OUT/lint.log" \
    | sed 's/%Warning-//' | sort | uniq -c \
    | awk '{print $2" "$1}' | sort \
    | awk '$1 != "TIMESCALEMOD"' >"$OUT/hist.txt"

tsc=$(grep -c '%Warning-TIMESCALEMOD' "$OUT/lint.log" || true)
echo "note: TIMESCALEMOD $tsc (not gated, see comment)"

if [ "${1:-}" = "--update" ]; then
    cp "$OUT/hist.txt" "$BASE"
    echo "baseline updated: $BASE ($(awk '{s+=$2} END{print s+0}' "$BASE") warnings)"
    exit 0
fi

if [ ! -f "$BASE" ]; then
    echo "FAIL core lint: $BASE missing (run with --update once and review it)"
    exit 1
fi

regress=0
while read -r code count; do
    [ -n "$code" ] || continue
    old=$(awk -v c="$code" '$1==c{print $2}' "$BASE")
    old=${old:-0}
    if [ "$count" -gt "$old" ]; then
        echo "FAIL core lint: $code $old -> $count"
        regress=1
    fi
done <"$OUT/hist.txt"

while read -r code old; do
    [ -n "$code" ] || continue
    new=$(awk -v c="$code" '$1==c{print $2}' "$OUT/hist.txt")
    if [ -z "$new" ]; then
        echo "note: $code $old -> 0 (improvement)"
    fi
done <"$BASE"

if [ "$regress" -ne 0 ]; then
    exit 1
fi

echo "PASS core lint (0 errors, $(awk '{s+=$2} END{print s+0}' "$OUT/hist.txt") warnings, none above baseline)"
