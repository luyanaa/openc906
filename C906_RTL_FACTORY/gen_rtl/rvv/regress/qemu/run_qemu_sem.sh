#!/usr/bin/env bash
#------------------------------------------------------------------------------
# run_qemu_sem.sh -- check the vector memory operand model against a second,
# independent implementation of the architecture: qemu-system-riscv64.
#
# The unit testbenches compare aq_rvv_decd against a reference model written in
# this tree.  A shared misunderstanding is invisible to that.  qemu is not this
# tree, and it reports a rejected operand set as an illegal-instruction trap, so
# "which register groups may this encoding touch" becomes measurable from
# outside.
#
# Needs, on PATH or under /usr/lib/llvm*/bin:
#     clang (riscv64 target), ld.lld, llvm-objcopy, qemu-system-riscv64
# Spike works the same way but is not installed anywhere here; qemu is.
#
# Usage:  ./run_qemu_sem.sh [-v]
# Exit:   0 agreement or toolchain absent, 1 on any disagreement.
#------------------------------------------------------------------------------
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${OUT:-"$HERE/out"}
mkdir -p "$OUT"

find_tool() {
  local t=$1
  if command -v "$t" >/dev/null 2>&1; then command -v "$t"; return; fi
  local c
  for c in /usr/lib/llvm*/bin/"$t" /opt/homebrew/opt/llvm/bin/"$t" /opt/homebrew/bin/"$t"; do
    [ -x "$c" ] && { echo "$c"; return; }
  done
}
CLANG=$(find_tool clang)
LLD=$(find_tool ld.lld)
OBJCOPY=$(find_tool llvm-objcopy)
QEMU=$(find_tool qemu-system-riscv64)

for v in CLANG LLD OBJCOPY QEMU; do
  if [ -z "${!v}" ]; then
    echo "SKIP run_qemu_sem ($v not found: this check needs a riscv64 clang,"
    echo "                    ld.lld, llvm-objcopy and qemu-system-riscv64)"
    exit 0
  fi
done

echo "clang:  $CLANG"
echo "ld.lld: $LLD"
echo "qemu:   $QEMU"

python3 "$HERE/gen_rvv_mem_qemu.py" --out "$OUT" || exit 1

if ! "$CLANG" -target riscv64 -march=rv64gcv -mabi=lp64d -nostdlib \
      -c "$OUT/sem.S" -o "$OUT/sem.o" >"$OUT/build.log" 2>&1; then
  echo "FAIL run_qemu_sem (assemble)"; tail -5 "$OUT/build.log"; exit 1
fi
if ! "$LLD" -T "$HERE/link.ld" -o "$OUT/sem.elf" "$OUT/sem.o" >>"$OUT/build.log" 2>&1; then
  echo "FAIL run_qemu_sem (link)"; tail -5 "$OUT/build.log"; exit 1
fi
"$OBJCOPY" -O binary "$OUT/sem.elf" "$OUT/sem.bin"

"$QEMU" -M virt -cpu rv64,v=true,vlen=128,elen=64,vext_spec=v1.0 \
        -m 256M -bios none -kernel "$OUT/sem.bin" \
        -nographic -monitor none >"$OUT/actual.txt" 2>&1
tr -d '\n' <"$OUT/actual.txt" >"$OUT/actual.flat"

python3 - "$OUT" <<'PY'
import sys
out = sys.argv[1]
act = open(out + "/actual.flat").read().strip()
exp = open(out + "/expected.txt").read().strip()
cases = [l.split() for l in open(out + "/cases.txt") if l.strip()]
names = {0: "UNIT", 1: "FF", 2: "STRIDED", 3: "INDEXED", 4: "WHOLE", 5: "MASKMEM"}
if len(act) != len(exp):
    print("FAIL run_qemu_sem: %d verdicts for %d cases (guest did not finish)" %
          (len(act), len(exp)))
    sys.exit(1)
over = [(i, cases[i]) for i in range(len(act)) if exp[i] == "1" and act[i] == "0"]
under = [(i, cases[i]) for i in range(len(act)) if exp[i] == "0" and act[i] == "1"]
other = [(i, cases[i]) for i in range(len(act)) if act[i] == "?"]
print("run_qemu_sem: %d cases, %d rejections expected" %
      (len(cases), sum(1 for c in exp if c == "1")))
print("  model rejects, qemu runs   : %d" % len(over))
print("  model runs, qemu rejects   : %d" % len(under))
print("  qemu fault other than illegal: %d" % len(other))
for tag, lst in (("OVER ", over), ("UNDER", under)):
    for (i, c) in lst[:10]:
        print("  %s %s i=%d st=%s mop=%s w=%s nf=%s vm=%s sew=%s lmul=%s vd=%s vs2=%s" %
              (tag, names[int(c[6])], i, c[0], c[1], c[3], c[4], c[5], c[7], c[8], c[9], c[10]))
by = {}
for (i, c) in over + under:
    by[names[int(c[6])]] = by.get(names[int(c[6])], 0) + 1
if by:
    print("  by family: " + ", ".join("%s %d" % kv for kv in sorted(by.items())))

# One discrepancy class is expected, and it is qemu that is the outlier there.
#
# The indexed data/index overlap rule was measured against both emulators, one
# variable at a time (see README).  Stores are the disagreement: both operands
# of an indexed store are read, so there is no hazard and spike accepts any
# overlap; qemu rejects them anyway.  The model follows spike.  The class is
# named and counted here, and any other disagreement still fails the run.
W = {0: 0, 5: 1, 6: 2, 7: 3}


def regs(l):
    return (1 << l) if l > 0 else 1


def group_overlap(c):
    """Does the index group touch the data group?  Indexed data is SEW wide."""
    _st, _mop, _lum, w, nf, _vm, _fam, sew, lm, rv, ri, _e = c
    lmul_l2 = (int(lm) - 8) if int(lm) >= 4 else int(lm)
    i_log = lmul_l2 + W[int(w)] - int(sew)
    d_end = int(rv) + regs(lmul_l2) * (int(nf) + 1) - 1
    i_end = int(ri) + regs(i_log) - 1
    return int(rv) <= i_end and int(ri) <= d_end


known = [(i, c) for (i, c) in under
         if names[int(c[6])] == "INDEXED" and c[0] == "1" and group_overlap(c)]
unknown = [(i, c) for (i, c) in list(over) + list(under) if (i, c) not in known]
if known:
    print("  known: qemu rejects indexed *store* overlaps, spike and we accept: %d" % len(known))
if unknown or other:
    print("  UNEXPLAINED: %d" % (len(unknown) + len(other)))
    for (i, c) in unknown[:10]:
        print("   i=%d %s st=%s mop=%s w=%s nf=%s vm=%s sew=%s lmul=%s vd=%s vs2=%s" %
              (i, names[int(c[6])], c[0], c[1], c[3], c[4], c[5], c[7], c[8], c[9], c[10]))
    sys.exit(1)
sys.exit(0)
PY
rc=$?
[ "$rc" -eq 0 ] && echo "PASS run_qemu_sem" || echo "FAIL run_qemu_sem"
exit "$rc"
