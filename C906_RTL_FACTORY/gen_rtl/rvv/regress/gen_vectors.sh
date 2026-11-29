#!/usr/bin/env bash
#------------------------------------------------------------------------------
# Generate the architectural RVV 1.0 test suite (chipsalliance/riscv-vector-tests)
# for the openc906 configuration: VLEN=128, XLEN=ELEN=64.
#
# Prerequisites (checked by --check):
#   go >= 1.19
#   riscv64-unknown-elf-gcc with RVV 1.0 support and zvl128b
#   spike (used by the generator to produce the reference results)
#
# Usage:
#   ./gen_vectors.sh --check     report missing prerequisites only
#   ./gen_vectors.sh             generate the whole suite (slow)
#   PATTERN='^vadd\.vv$' ./gen_vectors.sh    generate a single instruction
#------------------------------------------------------------------------------
set -uo pipefail

RVT=$(cd "$(dirname "$0")/../../../../deps/riscv-vector-tests" && pwd)
VLEN=${VLEN:-128}
XLEN=${XLEN:-64}
MODE=${MODE:-machine}
TEST_MODE=${TEST_MODE:-self}
JOBS=${JOBS:-$(nproc)}
PATTERN=${PATTERN:-.*}

check() {
  local missing=0
  for t in go riscv64-unknown-elf-gcc spike; do
    if command -v "$t" >/dev/null 2>&1; then
      echo "ok      $t ($("$t" --version 2>/dev/null | head -1))"
    else
      echo "MISSING $t"
      missing=1
    fi
  done
  return $missing
}

echo "riscv-vector-tests @ $RVT"
echo "config: VLEN=$VLEN XLEN=$XLEN (ELEN follows XLEN) MODE=$MODE TEST_MODE=$TEST_MODE"
if ! check; then
  echo
  echo "Install the missing tools first, then re-run without --check."
  echo "  go            : https://go.dev/dl/"
  echo "  riscv gcc     : https://github.com/riscv-collab/riscv-gnu-toolchain (--enable-gcc-checking, rv64gcv)"
  echo "  spike         : https://github.com/riscv-software-src/riscv-isa-sim"
  exit 1
fi
[ "${1:-}" = "--check" ] && exit 0

make -C "$RVT" all --environment-overrides \
  VLEN="$VLEN" XLEN="$XLEN" MODE="$MODE" TEST_MODE="$TEST_MODE" \
  PATTERN="$PATTERN" -j"$JOBS"

out="$RVT/out/v${VLEN}x${XLEN}${MODE}/bin"
echo "----------------------------------------"
echo "tests generated under $out"
ls "$out" | head -20
