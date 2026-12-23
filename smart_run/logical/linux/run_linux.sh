#!/usr/bin/env bash
# Run L0/L1 on the compiled tb_linux model in WORK (contains linux_boot.hex).
set -euo pipefail
WORK=${WORK:-"$(cd "$(dirname "$0")" && pwd)/work"}
SIM=${SIM:-"$(cd "$(dirname "$0")/../../.." && pwd)/smart_run/vwork/obj_linux/Vsim_linux"}
MAX_CYCLES=${MAX_CYCLES:-40000000}
WORDS=$(wc -l < "$WORK/linux_boot.hex")
cd "$WORK"
exec "$SIM" +BOOT_WORDS="$WORDS" +MAX_CYCLES="$MAX_CYCLES" \
  +PROGRESS="${PROGRESS:-500000}" +BOOT_DBG +DBG_STEP="${DBG_STEP:-100000}"
