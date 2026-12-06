#!/usr/bin/env python3
"""Probe 1: mk_fence.py with only the four in-range checks kept.

The pinned fence/fgap/fmark programs ask for AVL=8 under e32,m1 on VLEN=128,
so vl clamps to 4 and the store covers 0x2000..0x200f.  Checks 5-8 read
0x2010..0x201f, which no instruction ever writes: they fail by construction.
This probe keeps every other byte of mk_fence.py (8 source words, AVL=8,
vle/vadd/vse, fence) and checks only offsets 0..12, which the vl=4 store
does cover.  If this prints 5a5a, the pinned program's store+fence+read-back
path is proven good and its 0bad is purely the out-of-range checks.
Measured: 5a5a + RVV_R2b_PASS on both dbe0a1e5 (P0-2) and 53fbc033 (P0-3).
Documented in r2b_beat_delivery.md, section 2dl.

usage: fence4chk.py <out.pat>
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
def vle32(vd, rs1):
    return (1 << 25) | (rs1 << 15) | (6 << 12) | (vd << 7) | 0x07
def vse32(vs3, rs1):
    return (1 << 25) | (rs1 << 15) | (6 << 12) | (vs3 << 7) | 0x27
def vadd_vi(vd, vs2, imm):
    return (1 << 25) | (vs2 << 20) | ((imm & 0x1f) << 15) | (3 << 12) | (vd << 7) | 0x57

FENCE_IORW = 0x0ff0000f          # fence iorw, iorw
VSETVLI_E32_M1 = 0x0d02f057      # vsetvli zero,t0,e32,m1,ta,ma
x0, t0, t3, t4 = 0, 5, 28, 29
a0, a1, a2 = 10, 11, 12


def program():
    p = []
    emit = p.append
    emit(addi(t0, x0, 0x200))      # VS Initial
    emit(csrrs(x0, 0x300, t0))     # csrs mstatus, t0
    emit(lui(a0, 1))               # 0x1000 source
    emit(lui(a1, 2))               # 0x2000 destination
    emit(lui(a2, 3))               # 0x3000 signature
    for i, v in enumerate([0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88]):
        emit(addi(t0, x0, v))
        emit(sw(t0, a0, 4 * i))
    emit(addi(t0, x0, 8))          # AVL=8, clamps to vl=4 under e32,m1
    emit(VSETVLI_E32_M1)
    emit(vle32(8, a0))
    emit(vadd_vi(8, 8, 1))
    emit(vse32(8, a1))
    emit(FENCE_IORW)               # <- the instruction under test
    checks = [(0, 0x12), (4, 0x23), (8, 0x34), (12, 0x45)]
    fixups = []
    for off, val in checks:
        emit(lw(t3, a1, off))
        emit(addi(t4, x0, val))
        fixups.append(len(p))
        emit(0)                    # bne t3, t4, fail
    emit(lui(t4, 0x6))             # 0x5a5a = (0x6 << 12) - 0x5a6
    emit(addi(t4, t4, -0x5a6))
    emit(sw(t4, a2, 0))
    pass_at = len(p)
    emit(jal(x0, 0))               # pass: j .
    fail_at = len(p)
    emit(lui(t4, 0x1))             # 0x0bad = (0x1 << 12) - 0x453
    emit(addi(t4, t4, -0x453))
    emit(sw(t4, a2, 0))
    emit(jal(x0, 0))               # fail: j .
    for i in fixups:
        p[i] = bne(t3, t4, (fail_at - i) * 4)
    return p, pass_at, fail_at


words, pass_at, fail_at = program()
out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n")
print("wrote %s: %d words (pass at word %d = pc 0x%02x, fail at word %d = pc 0x%02x)"
      % (out, len(words), pass_at, pass_at * 4, fail_at, fail_at * 4))
