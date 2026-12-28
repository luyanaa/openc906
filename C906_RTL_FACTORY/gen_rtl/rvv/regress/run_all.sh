#!/usr/bin/env bash
#------------------------------------------------------------------------------
# Entry point of the RVV regression.
#
#   ./run_all.sh                 unit-level tests only (always available)
#   WITH_VECTORS=1 ./run_all.sh  also generate the riscv-vector-tests suite
#   RVV_BIN=<ON binary> ./run_all.sh         add full-core A3/A4/A5 checks
#   RVV_CAP_BIN=<OFF binary> ./run_all.sh    add misa.V=0 capability gate check
#------------------------------------------------------------------------------
set -uo pipefail

DIR=$(cd "$(dirname "$0")" && pwd)

"$DIR/run_unit.sh" "$@"
rc=$?

# Second, independent implementation of the architecture.  Self-skips with exit
# 0 when no riscv64 clang / ld.lld / qemu-system-riscv64 is available.
"$DIR/qemu/run_qemu_sem.sh" || rc=$?
"$DIR/qemu/run_spike_sem.sh" || rc=$?
if [ -n "${RVV_BIN:-}" ]; then
  "$DIR/qemu/run_a3_qemu.py" --bin "$RVV_BIN" || rc=$?
  "$DIR/qemu/run_a4_qemu.py" --bin "$RVV_BIN" || rc=$?
  "$DIR/qemu/run_a5_qemu.py" --bin "$RVV_BIN" || rc=$?
else
  "$DIR/qemu/run_a3_qemu.py" || rc=$?
fi
if [ -n "${RVV_CAP_BIN:-}" ]; then
  "$DIR/qemu/run_cap_gate.py" --bin "$RVV_CAP_BIN" || rc=$?
fi

if [ "${WITH_VECTORS:-0}" = "1" ]; then
  echo
  "$DIR/gen_vectors.sh"
fi

exit $rc
