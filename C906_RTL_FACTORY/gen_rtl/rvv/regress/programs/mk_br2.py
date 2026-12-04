#!/usr/bin/env python3
"""Step 2cb: is the "block starts eight bytes late" a vector bug at all?

`mk_brskip.py` shows the branch target block beginning at its third instruction -- but
that program has vector traffic in front of the branch.  This one has none: a scalar
compare that cannot be equal, a taken branch, and a block whose first two
instructions load 0x0056 into the register its marker store uses.

    expected if the block starts where it should:  0x3004 = 0000 0056
    expected if two instructions are skipped:      0x3004 = 0000 0bad  (stale value)

The signature word at 0x3000 is 0x0bad either way, so only 0x3004 carries the answer.
A single `vsetvli` sits at the top purely so the testbench's own `vset_dirty_seen`
latch is satisfied and its memory dump runs.

  usage: mk_br2.py <out.pat>
"""
import io
import sys

def enc_i(op, rd, f3, rs1, imm):  return ((imm & 0xfff) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op
def addi(rd, rs1, imm):           return enc_i(0x13, rd, 0, rs1, imm)
def lui(rd, imm20):               return ((imm20 & 0xfffff) << 12) | (rd << 7) | 0x37
def sw(rs2, rs1, imm):            return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x23
def bne(rs1, rs2, off):
    o = off & 0x1fff
    return (((o >> 12) & 1) << 31) | (((o >> 5) & 0x3f) << 25) | (rs2 << 20) | (rs1 << 15) | (1 << 12) | (((o >> 1) & 0xf) << 8) | (((o >> 11) & 1) << 7) | 0x63
def jal(rd, off=0):
    o = off & 0x1fffff
    return (((o >> 20) & 1) << 31) | (((o >> 1) & 0x3ff) << 21) | (((o >> 11) & 1) << 20) | (((o >> 12) & 0xff) << 12) | (rd << 7) | 0x6f
def vsetvli(rd, rs1, vtype):      return ((vtype & 0x7ff) << 20) | (rs1 << 15) | (7 << 12) | (rd << 7) | 0x57

VT_E8_M1 = 0xc0
x0, t0, t3, t4 = 0, 5, 28, 29
a2 = 12


def li(p, rd, val):
    hi = ((val + 0x800) >> 12) & 0xfffff
    lo = val - (hi << 12)
    p.append(lui(rd, hi))
    p.append(addi(rd, rd, lo))


def program():
    p = []
    emit = p.append
    emit(addi(t0, x0, 0x200))      # VS Initial
    emit(0x3002a073)               # csrs mstatus, t0
    emit(lui(a2, 3))               # 0x3000 signature
    emit(addi(t0, x0, 1))          # AVL = 1: just to arm the RVV state for the tb
    emit(vsetvli(x0, t0, VT_E8_M1))
    emit(addi(t3, x0, 0))          # t3 = 0, so the compare can never be equal
    li(p, t4, 0x0bad)              # the value the block's own code will overwrite
    branch_at = len(p)
    emit(0)                        # bne t3, t4, block
    li(p, t4, 0x5a5a)              # pass (never reached)
    emit(sw(t4, a2, 0))
    emit(jal(x0, 0))
    block_at = len(p)
    li(p, t4, 0x0056)              # first two instructions of the block
    emit(sw(t4, a2, 4))            # marker: 0x0056 if they landed, 0x0bad if skipped
    li(p, t4, 0x0bad)
    emit(sw(t4, a2, 0))            # signature
    emit(jal(x0, 0))
    p[branch_at] = bne(t3, t4, (block_at - branch_at) * 4)
    return p


words = program()
out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n")
print("wrote %s: %d words" % (out, len(words)))
