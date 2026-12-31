#!/usr/bin/env bash
# Real IFU/IDU/CP0/RTU R2 and mixed scalar/vector R3 core programs.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../../../.." && pwd)
OUT=${OUT:-"$ROOT/C906_RTL_FACTORY/gen_rtl/rvv/regress/out/core"}
VWORK="$ROOT/smart_run/vwork"
mkdir -p "$OUT" "$VWORK"
export TMPDIR=${TMPDIR:-"$OUT/tmp"}
mkdir -p "$TMPDIR"
export CODE_BASE_PATH="$ROOT/C906_RTL_FACTORY"
WORK=$(mktemp -d "$TMPDIR/rvv-core.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
CASES="$ROOT/smart_run/tests/cases/ISA/ISA_VECTOR"
cp "$CASES/RVV_R2/data.pat" "$WORK/"

cd "$VWORK"
# The R2/R3 programs are RVV programs, so this build needs the vector unit.
# The source default of RVV_MISA_VECTOR is 0 (the released configuration,
# see aq_core.v) and must stay 0, so the smoke build turns the vector unit
# on explicitly here instead of relying on a source default.  Override with
# RVV_DEFS=... to build a different configuration.
RVV_DEFS=${RVV_DEFS:-"-DRVV_MISA_VECTOR=1"}
if ! verilator --binary --timing -j "${JOBS:-8}" \
    -Wno-fatal -Wno-BLKANDNBLK -Wno-UNOPTFLAT \
    -DNO_INACTIVITY -DNO_DUMP -Diverilog=1 -DIVERILOG_SIM -DRVV_R2_SMOKE \
    $RVV_DEFS \
    --top-module tb \
    -f "$CODE_BASE_PATH/gen_rtl/filelists/C906_asic_rtl.fl" \
    -f "$CODE_BASE_PATH/gen_rtl/filelists/tdt_dmi_top_rtl.fl" \
    -f ../logical/filelists/smart.fl -f ../logical/filelists/tb.fl \
    >"$OUT/build.log" 2>&1; then
    tail -40 "$OUT/build.log"
    exit 1
fi
cd "$WORK"
# RVV_CASES lets one case be run alone while a case is being brought up;
# the default is the whole gate.
for case_name in ${RVV_CASES:-RVV_R2 RVV_R3}; do
    cp "$CASES/$case_name/inst.pat" "$WORK/inst.pat"
    args=()
    case "$case_name" in
        RVV_R3)  args=(+RVV_R3_SMOKE)  ;;
        RVV_R2b) args=(+RVV_R2B_SMOKE) ;;
    esac
    log="$OUT/$case_name.log"
    if ! timeout 30 "$VWORK/obj_dir/Vtb" "${args[@]}" >"$log" 2>&1; then
        tail -40 "$log"
        exit 1
    fi
    cat "$log"
    grep -q "^${case_name}_PASS$" "$log"
done
