#!/usr/bin/env bash
# Rebuild Vtb from the current tree into smart_run/vwork (bit-deterministic),
# then save it as smart_run/vwork/rvv/bin/vtb_<sw>_<md5>.  Prints BUILD_OK <sw> <md5>.
# Tracked twin of the git-ignored staging copy at smart_run/vwork/rvv/bin/b.sh;
# the case set's manifest is r2b_caseset.md, next to this script.
# The switch is flipped separately: programs/sw.py on|off
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../../../.." && pwd)
export CODE_BASE_PATH=$ROOT/C906_RTL_FACTORY
VWORK=$ROOT/smart_run/vwork
STAGE=$ROOT/smart_run/vwork/rvv
mkdir -p "$STAGE/bin"
cd "$VWORK"
verilator --binary --timing -j "${JOBS:-8}" \
    -Wno-fatal -Wno-BLKANDNBLK -Wno-UNOPTFLAT \
    -DNO_INACTIVITY -DNO_DUMP -Diverilog=1 -DIVERILOG_SIM -DRVV_R2_SMOKE \
    --top-module tb \
    -f "$CODE_BASE_PATH/gen_rtl/filelists/C906_asic_rtl.fl" \
    -f "$CODE_BASE_PATH/gen_rtl/filelists/tdt_dmi_top_rtl.fl" \
    -f ../logical/filelists/smart.fl -f ../logical/filelists/tb.fl \
    > "$STAGE/build.log" 2>&1 || { tail -40 "$STAGE/build.log"; exit 1; }
md5=$(md5sum "$VWORK/obj_dir/Vtb" | cut -c1-8)
# Line-scoped greps: a whole-file "LOCAL EXPERIMENT" grep also matched the
# stray marker at aq_core.v:976 and mislabeled switch-off builds as sw1.
# Label every local switch so two binaries with the same sw bit but different
# A4/A5/capability state can never be confused in a transcript.
CORE="$CODE_BASE_PATH/gen_rtl/cpu/rtl/aq_core.v"
if grep -q "assign rvv_mem_via_lsu = 1'b1;" "$CORE"; then sw=sw1; else sw=sw0; fi
if grep -q "assign rvv_misa_vector = 1'b1;" "$CORE"; then mv=m1; else mv=m0; fi
if grep -q "assign rvv_scalar_fp_ufma = 1'b1;" "$CORE"; then uf=u1; else uf=u0; fi
if grep -q "assign rvv_vector_fp_ufma = 1'b1;" "$CORE"; then vf=v1; else vf=v0; fi
st="${sw}${mv}${uf}${vf}"
cp "$VWORK/obj_dir/Vtb" "$STAGE/bin/vtb_${st}_${md5}"
echo "BUILD_OK $st $md5"
