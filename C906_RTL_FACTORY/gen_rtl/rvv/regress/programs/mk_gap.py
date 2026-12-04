#!/usr/bin/env python3
"""Same as mk_branch.py, but with a long gap between the branch and its target.

The vl=8 fence program takes its `fail` branch and then, at PC 0xdc/0xe0 where it
has `lui t4,0x1` and `addi t4,t4,-0x453`, the data cache is asked for a *store at
0x3000 with data 0x56* -- the value t4 held before the branch -- and t4 never gets
its new value: the signature reads 0x0056 instead of 0x0bad.  That is the same
shape as "the LSU ran the instruction after the branch as a memory access".

This program reproduces the shape with no vector instruction at all:

    four scalar stores  -> 0x2000 = 12 00 23 34 45   (satisfies the tb's dest check)
    li t3,0 / li t4,1 / bne t3,t4 -> taken to `lag:` (the branch no scalar can avoid)
    (not reached) li t4,0xdead / sw t4,0(a2) / j .
  lag:
    lui t4,0x6 / addi t4,t4,-0x5a6 / sw t4,0(a2)     -> signature 0x5a5a expected
    j .

The vsetvli is there only because the testbench waits for VS to go Dirty before it
dumps memory; nothing here executes a vector memory instruction.

usage: mk_branch.py <out.pat>
"""
import io
import sys

def enc_i(op, rd, f3, rs1, imm):  return ((imm & 0xfff) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op
def addi(rd, rs1, imm):           return enc_i(0x13, rd, 0, rs1, imm)
def lw(rd, rs1, imm):             return enc_i(0x03, rd, 2, rs1, imm)
def lui(rd, imm20):               return ((imm20 & 0xfffff) << 12) | (rd << 7) | 0x37
def csrrs(rd, csr, rs1):          return (csr << 20) | (rs1 << 15) | (2 << 12) | (rd << 7) | 0x73
def sw(rs2, rs1, imm):            return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x23
def bne(rs1, rs2, off):
    o = off & 0x1fff
    return (((o >> 12) & 1) << 31) | (((o >> 5) & 0x3f) << 25) | (rs2 << 20) | (rs1 << 15) | (1 << 12) | (((o >> 1) & 0xf) << 8) | (((o >> 11) & 1) << 7) | 0x63
def jal(rd, off=0):
    o = off & 0x1fffff
    return (((o >> 20) & 1) << 31) | (((o >> 1) & 0x3ff) << 21) | (((o >> 11) & 1) << 20) | (((o >> 12) & 0xff) << 12) | (rd << 7) | 0x6f

x0, t0, t3, t4, t5 = 0, 5, 28, 29, 30
a0, a1, a2 = 10, 11, 12

p = []
emit = p.append
emit(addi(t0, x0, 0x200))
emit(csrrs(x0, 0x300, t0))         # VS Initial
emit(lui(a0, 1))
emit(lui(a1, 2))                   # 0x2000 destination for the tb's dest check
emit(lui(a2, 3))                   # 0x3000 signature
for off, val in [(0, 0x12), (4, 0x23), (8, 0x34), (12, 0x45)]:
    emit(addi(t0, x0, val))
    emit(sw(t0, a1, off))
emit(addi(t0, x0, 4))              # vl = 4
emit(0x0d02f057)                   # vsetvli zero,t0,e32,m1,ta,ma -- only to make VS Dirty,
                                   # which is what the testbench waits for before it dumps
emit(addi(t3, x0, 0))              # t3 = 0
emit(addi(t4, x0, 1))              # t4 = 1
fix = len(p)
emit(0)                            # bne t3, t4, lag   (always taken)
for k in range(12):                # not reached: a long gap, like the pass block
    emit(addi(t5, x0, k))
emit(lui(t4, 0xf))
emit(sw(t4, a2, 0))
emit(jal(x0, 0))
lag = len(p)
emit(lui(t4, 0x6))
emit(addi(t4, t4, -0x5a6))         # t4 = 0x5a5a
emit(sw(t4, a2, 0))
emit(jal(x0, 0))
p[fix] = bne(t3, t4, (lag - fix) * 4)

out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in p) + "\n")
print("wrote %s: %d words (lag at word %d = pc 0x%02x)" % (out, len(p), lag, lag * 4))
