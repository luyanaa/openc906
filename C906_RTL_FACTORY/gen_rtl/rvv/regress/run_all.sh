#!/usr/bin/env bash
#------------------------------------------------------------------------------
# Entry point of the RVV regression.
#
#   ./run_all.sh                 unit-level tests only (always available)
#   WITH_VECTORS=1 ./run_all.sh  also generate the riscv-vector-tests suite
#------------------------------------------------------------------------------
set -uo pipefail

DIR=$(cd "$(dirname "$0")" && pwd)

"$DIR/run_unit.sh" "$@"
rc=$?

# Second, independent implementation of the architecture.  Self-skips with exit
# 0 when no riscv64 clang / ld.lld / qemu-system-riscv64 is available.
"$DIR/qemu/run_qemu_sem.sh" || rc=$?
"$DIR/qemu/run_spike_sem.sh" || rc=$?
"$DIR/qemu/run_a3_qemu.py" || rc=$?

if [ "${WITH_VECTORS:-0}" = "1" ]; then
  echo
  "$DIR/gen_vectors.sh"
fi

exit $rc
