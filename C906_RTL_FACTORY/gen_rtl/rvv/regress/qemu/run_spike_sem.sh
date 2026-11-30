#!/usr/bin/env bash
#------------------------------------------------------------------------------
# run_spike_sem.sh -- check the vector memory operand model against spike.
#
# qemu and spike are two independent implementations of the same architecture,
# so running the memory-operand sweep on both is what turns "our decoder agrees
# with our model" into "three implementations agree".  spike is the reference
# implementation (riscv-isa-sim) and it is the one that made the indexed
# overlap rule measurable: loaded with qemu's verdicts as the expected vector,
# spike reproduces all 11,264 indexed loads of the sweep exactly, so the two
# references can be read as one witness with 52,624 verdicts.
#
# spike has no UART, so the guest finds no console to print to.  Instead the
# sweep program embeds the expected verdict vector and exits through HTIF
# `tohost` with the number of mismatches (capped at 253), and -- because that
# only says "how many" -- a subset run per (SEW, LMUL) says where.
#
# Needs clang with a riscv64 target, ld.lld, and spike, on PATH or at the usual
# locations.  Skips with exit 0 when they are absent.
#
# Usage:  ./run_spike_sem.sh
# Exit:   0 agreement, 1 otherwise.
#------------------------------------------------------------------------------
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${OUT:-"$HERE/out"}
mkdir -p "$OUT"

find_tool() {
  local t=$1
  if command -v "$t" >/dev/null 2>&1; then command -v "$t"; return; fi
  local c
  for c in /usr/lib/llvm*/bin/"$t" /opt/homebrew/opt/llvm/bin/"$t" \
           /opt/homebrew/bin/"$t" /opt/homebrew/Cellar/riscv-isa-sim/*/bin/"$t" \
           /usr/local/bin/"$t" /usr/bin/"$t"; do
    [ -x "$c" ] && { echo "$c"; return; }
  done
}
# /usr/bin/clang on a Mac is Apple clang, which has no riscv64 target, so pick
# the first clang that reports one instead of the first on PATH.
find_clang() {
  local c
  for c in "$(command -v clang 2>/dev/null)" /opt/homebrew/opt/llvm/bin/clang \
           /usr/lib/llvm*/bin/clang /usr/local/opt/llvm/bin/clang /usr/bin/clang; do
    [ -n "$c" ] && [ -x "$c" ] || continue
    if "$c" --print-targets 2>/dev/null | grep -qi riscv; then echo "$c"; return; fi
  done
}
CLANG=$(find_clang)
LLD=$(find_tool ld.lld)
SPIKE=$(find_tool spike)

for v in CLANG LLD SPIKE; do
  if [ -z "${!v}" ]; then
    echo "SKIP run_spike_sem ($v not found: this check needs a riscv64 clang,"
    echo "                   ld.lld and spike)"
    exit 0
  fi
done
echo "clang: $CLANG"
echo "spike: $SPIKE"

# Build and run one sweep; print the mismatch count between the model's
# expected verdicts and spike's, or "err".
sweep() {
  local tag=$1; shift
  if ! python3 "$HERE/gen_rvv_mem_spike.py" sweep "$OUT/$tag.S" "$@" \
        >"$OUT/$tag.gen.log" 2>&1; then
    echo err; return
  fi
  "$CLANG" -target riscv64 -march=rv64gcv -mabi=lp64d -nostdlib \
      -c "$OUT/$tag.S" -o "$OUT/$tag.o" >"$OUT/$tag.build.log" 2>&1 || { echo err; return; }
  "$LLD" -T "$HERE/link.ld" -o "$OUT/$tag.elf" "$OUT/$tag.o" >>"$OUT/$tag.build.log" 2>&1 \
      || { echo err; return; }
  "$SPIKE" --isa=rv64gcv -m256 "$OUT/$tag.elf" >"$OUT/$tag.log" 2>&1
  echo $?
}

total=$(sweep all)
if [ "$total" = "err" ]; then echo "FAIL run_spike_sem (build)"; exit 1; fi
cases=$(sed -n 's/^spike sweep: \([0-9]*\) cases$/\1/p' "$OUT/all.gen.log")
echo "run_spike_sem: $cases cases, $total mismatches against the model"
if [ "$total" = "0" ]; then echo "PASS run_spike_sem"; exit 0; fi

# Something disagrees: say where, per (SEW, LMUL), so the next step is a
# directed case rather than a search.
for sew in 0 1 2 3; do
  for lm in 0 1 2 3 5 6 7; do
    n=$(sweep "s${sew}_${lm}" --vtype "$sew,$lm")
    [ "$n" = "0" ] && continue
    echo "  MISMATCH: SEW=e$((8 << sew)) LMUL=$lm, $n cases"
  done
done
echo "FAIL run_spike_sem: $total mismatches against spike"
exit 1
