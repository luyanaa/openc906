#!/usr/bin/env python3
"""Read out exactly how many instructions a taken branch skips (Step 2cm).

`mk_brskip.py` shows the loss only as "the store at 0x084 did not run"; its signature
word cannot say how far the stream was displaced.  This generator replaces the target
block with an accumulator, so one signature word encodes how many of the block's head
instructions executed:

    FAIL+0x00  addi t2,t2,1
    FAIL+0x04  addi t2,t2,2
    FAIL+0x08  addi t2,t2,4
    FAIL+0x0c  addi t2,t2,8
    FAIL+0x10  sw   t2,4(a2)      -> 0x3004 = the bitmask (15 when nothing is skipped)
    FAIL+0x14  li   t1,0x5a5a ; sw t1,0(a2)   -> 0x3000 = 0x5a5a if the block ran
    FAIL+0x20  jal  x0,0

`t2` is zeroed in the prologue, so 0x3004 = 15 - (bits of the skipped head instructions).
Reading 0x3000 = 0x5a5a proves the block was entered at all.

The prologue is `mk_brskip.py`'s shape -- vector traffic, then a load of the vector
destination, then the dependent branch -- with `gap` instructions between the load and
the branch (`mk_brskip.py` has two, the `li`).

  usage: mk_brdly.py <out.pat> [gap] [vec]
"""
import io
import sys

def enc_i(op, rd, f3, rs1, imm):  return ((imm & 0xfff) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op
def addi(rd, rs1, imm):           return enc_i(0x13, rd, 0, rs1, imm)
def lw(rd, rs1, imm):             return enc_i(0x03, rd, 2, rs1, imm)
def lui(rd, imm20):               return ((imm20 & 0xfffff) << 12) | (rd << 7) | 0x37
def sw(rs2, rs1, imm):            return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x23
def bne(rs1, rs2, off):
    o = off & 0x1fff
    return (((o >> 12) & 1) << 31) | (((o >> 5) & 0x3f) << 25) | (rs2 << 20) | (rs1 << 15) | (1 << 12) | (((o >> 1) & 0xf) << 8) | (((o >> 11) & 1) << 7) | 0x63
def jal(rd, off=0):
    o = off & 0x1fffff
    return (((o >> 20) & 1) << 31) | (((o >> 1) & 0x3ff) << 21) | (((o >> 11) & 1) << 20) | (((o >> 12) & 0xff) << 12) | (rd << 7) | 0x6f
def vle8(vd, rs1):                return (1 << 25) | (rs1 << 15) | (0 << 12) | (vd << 7) | 0x07
def vse8(vs3, rs1):               return (1 << 25) | (rs1 << 15) | (0 << 12) | (vs3 << 7) | 0x27
def vadd_vi(vd, vs2, imm):        return (1 << 25) | (vs2 << 20) | ((imm & 0x1f) << 15) | (3 << 12) | (vd << 7) | 0x57
def vsetvli(rd, rs1, vtype):      return ((vtype & 0x7ff) << 20) | (rs1 << 15) | (7 << 12) | (rd << 7) | 0x57
def vt(sew_l2, lmul=0, ta=1, ma=1):
    return (ma << 7) | (ta << 6) | ((sew_l2 & 3) << 3) | (lmul & 7)

FENCE_IORW = 0x0ff0000f
x0, t0, t1, t2, t3, t4, t5 = 0, 5, 6, 7, 28, 29, 30
a0, a1, a2 = 10, 11, 12


def li(p, rd, val):
    hi = ((val + 0x800) >> 12) & 0xfffff
    lo = val - (hi << 12)
    p.append(lui(rd, hi))
    p.append(addi(rd, rd, lo))


def program(gap, vec, twice):
    p = []
    emit = p.append
    emit(addi(t0, x0, 0x200))       # VS Initial
    emit(0x3002a073)                # csrs mstatus, t0
    emit(lui(a0, 1))                # 0x1000 vector source
    emit(lui(a1, 2))                # 0x2000 vector destination
    emit(lui(a2, 3))                # 0x3000 signature
    emit(addi(t0, x0, 16))          # AVL = VLMAX for e8/m1
    emit(vsetvli(x0, t0, vt(0, 0))) # e8, m1, ta, ma
    li(p, t1, 0x03020100)
    emit(sw(t1, a0, 0))
    if vec:
        emit(vsetvli(x0, t0, vt(0, 0)))
        emit(vle8(8, a0))
        emit(vadd_vi(8, 8, 1))
        emit(vse8(8, a1))
        emit(FENCE_IORW)
    emit(addi(t2, x0, 0))           # accumulator
    if twice:
        emit(addi(t0, x0, 2))       # two passes through the block
    li(p, t4, 0x00000dead)          # never equal, so the branch is always taken

    emit(lw(t3, a1 if vec else a0, 0))   # vector destination, or the plain source
    for _ in range(gap):
        emit(addi(t5, t5, 1))
    f1 = len(p)
    emit(0)                         # bne t3,t4 -> FAIL
    li(p, t1, 0x0000bad0)           # not-taken path marker
    emit(sw(t1, a2, 4))
    emit(jal(x0, 0))

    fail = len(p)
    emit(addi(t2, t2, 1))
    emit(addi(t2, t2, 2))
    emit(addi(t2, t2, 4))
    emit(addi(t2, t2, 8))
    emit(sw(t2, a2, 4))             # 0x3004 = bitmask of head instructions that ran
    li(p, t1, 0x00005a5a)
    emit(sw(t1, a2, 0))             # 0x3000 = 0x5a5a if the block was entered
    f3 = None
    if twice:
        emit(addi(t0, t0, -1))      # 2 -> 1 -> 0
        f3 = len(p)
        emit(0)                     # bne t0, x0 -> FAIL: taken on the first pass only
    emit(jal(x0, 0))

    p[f1] = bne(t3, t4, (fail - f1) * 4)
    if twice and f3 is not None:
        p[f3] = bne(t0, x0, (fail - f3) * 4)
    return p, fail


def arg(i, dflt):
    return int(sys.argv[i]) if len(sys.argv) > i else dflt


words, fail = program(arg(2, 2), arg(3, 1), arg(4, 0))
out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n")
print("wrote %s: %d words, FAIL=0x%03x gap=%d vec=%d twice=%d"
      % (out, len(words), fail * 4, arg(2, 2), arg(3, 1), arg(4, 0)))
