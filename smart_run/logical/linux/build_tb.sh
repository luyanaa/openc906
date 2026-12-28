#!/usr/bin/env bash
# Build the cycle-driven tb_linux Verilator model (no --timing; C++ harness).
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
VWORK="$ROOT/smart_run/vwork"
export CODE_BASE_PATH="$ROOT/C906_RTL_FACTORY"
CORE="$CODE_BASE_PATH/gen_rtl/cpu/rtl/aq_core.v"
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
mkdir -p "$VWORK"
cd "$VWORK"
verilator --cc --exe --build -j "${JOBS:-$(nproc)}" --no-timing \
  -Wno-fatal -Wno-BLKANDNBLK -Wno-UNOPTFLAT \
  -DNO_INACTIVITY -DNO_DUMP -Diverilog=1 -DIVERILOG_SIM \
  -DRVV_MEM_VIA_LSU="$mem" -DRVV_MISA_VECTOR="$mv" \
  -DRVV_SCALAR_FP_UFMA="$uf" -DRVV_VECTOR_FP_UFMA="$vf" \
  --top-module tb_linux --Mdir obj_linux -o Vsim_linux \
  -CFLAGS "-O3 -march=native" \
  -f "$CODE_BASE_PATH/gen_rtl/filelists/C906_asic_rtl.fl" \
  -f "$CODE_BASE_PATH/gen_rtl/filelists/tdt_dmi_top_rtl.fl" \
  -f ../logical/filelists/smart.fl \
  ../logical/tb/tb_linux.v ../logical/tb/sim_linux.cpp
