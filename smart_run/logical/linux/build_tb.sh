#!/usr/bin/env bash
# Build the cycle-driven tb_linux Verilator model (no --timing; C++ harness).
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
VWORK="$ROOT/smart_run/vwork"
export CODE_BASE_PATH="$ROOT/C906_RTL_FACTORY"
mkdir -p "$VWORK"
cd "$VWORK"
verilator --cc --exe --build -j "${JOBS:-$(nproc)}" --no-timing \
  -Wno-fatal -Wno-BLKANDNBLK -Wno-UNOPTFLAT \
  -DNO_INACTIVITY -DNO_DUMP -Diverilog=1 -DIVERILOG_SIM \
  --top-module tb_linux --Mdir obj_linux -o Vsim_linux \
  -CFLAGS "-O3 -march=native" \
  -f "$CODE_BASE_PATH/gen_rtl/filelists/C906_asic_rtl.fl" \
  -f "$CODE_BASE_PATH/gen_rtl/filelists/tdt_dmi_top_rtl.fl" \
  -f ../logical/filelists/smart.fl \
  ../logical/tb/tb_linux.v ../logical/tb/sim_linux.cpp
