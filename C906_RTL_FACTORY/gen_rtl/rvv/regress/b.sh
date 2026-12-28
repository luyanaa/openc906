#!/usr/bin/env bash
# Rebuild Vtb from the current tree into smart_run/vwork (bit-deterministic),
# then save it as smart_run/vwork/rvv/bin/vtb_<sw>_<md5>.  Prints BUILD_OK <sw> <md5>.
# Tracked twin of the git-ignored staging copy at smart_run/vwork/rvv/bin/b.sh;
# the case set's manifest is r2b_caseset.md, next to this script.
# Build-time switches are parameterised through hardware defines so an
# experiment build never edits RTL source.  Defaults come from aq_core.v;
# override per invocation with RVV_MEM_VIA_LSU/RVV_MISA_VECTOR/
# RVV_SCALAR_FP_UFMA/RVV_VECTOR_FP_UFMA=0|1.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../../../.." && pwd)
export CODE_BASE_PATH=$ROOT/C906_RTL_FACTORY
VWORK=$ROOT/smart_run/vwork
STAGE=$ROOT/smart_run/vwork/rvv
CORE="$CODE_BASE_PATH/gen_rtl/cpu/rtl/aq_core.v"
mkdir -p "$STAGE/bin"
sw_def() {
    awk -v k="$1" '$1=="`define" && $2==k { print $3; exit }' "$CORE"
}
mem=${RVV_MEM_VIA_LSU:-$(sw_def RVV_MEM_VIA_LSU)}
uf=${RVV_SCALAR_FP_UFMA:-$(sw_def RVV_SCALAR_FP_UFMA)}
vf=${RVV_VECTOR_FP_UFMA:-$(sw_def RVV_VECTOR_FP_UFMA)}
mv=${RVV_MISA_VECTOR:-$(sw_def RVV_MISA_VECTOR)}
for x in "$mem" "$uf" "$vf" "$mv"; do
    case "$x" in 0|1) ;; *) echo "ERROR: switch value must be 0 or 1 (got '$x')" >&2; exit 2;; esac
done
cd "$VWORK"
verilator --binary --timing -j "${JOBS:-8}" \
    -Wno-fatal -Wno-BLKANDNBLK -Wno-UNOPTFLAT \
    -DNO_INACTIVITY -DNO_DUMP -Diverilog=1 -DIVERILOG_SIM -DRVV_R2_SMOKE \
    -DRVV_MEM_VIA_LSU="$mem" -DRVV_MISA_VECTOR="$mv" \
    -DRVV_SCALAR_FP_UFMA="$uf" -DRVV_VECTOR_FP_UFMA="$vf" \
    --top-module tb \
    -f "$CODE_BASE_PATH/gen_rtl/filelists/C906_asic_rtl.fl" \
    -f "$CODE_BASE_PATH/gen_rtl/filelists/tdt_dmi_top_rtl.fl" \
    -f ../logical/filelists/smart.fl -f ../logical/filelists/tb.fl \
    > "$STAGE/build.log" 2>&1 || { tail -40 "$STAGE/build.log"; exit 1; }
md5=$(md5sum "$VWORK/obj_dir/Vtb" | cut -c1-8)
# Label every build switch combination so two binaries with the same source
# can never be confused in a transcript.
st="sw${mem}m${mv}u${uf}v${vf}"
cp "$VWORK/obj_dir/Vtb" "$STAGE/bin/vtb_${st}_${md5}"
echo "BUILD_OK $st $md5"
