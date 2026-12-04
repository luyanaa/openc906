#!/usr/bin/env python3
"""Control for the fence test: vl = 4 and only the four checks that are in range.

With VLEN = 128 and e32, VLMAX is 4, so `vsetvli vl=8` clamps VL to 4 and the
last four checks of the fence program read a destination region that was never
written -- which makes it branch to `fail`.  This control program says whether
the fence itself, or the taken branch out of the checks, is what produced the
anomalies the fence program showed:

    no argument: vl = 4, checks 0..12  -> should reach the pass signature

usage: mk_fence2.py <out.pat>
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

FENCE_IORW = 0x0ff0000f
VSETVLI_E32_M1 = 0x0d02f057
x0, t0, t3, t4 = 0, 5, 28, 29
a0, a1, a2 = 10, 11, 12


def program():
    p = []
    emit = p.append
    emit(addi(t0, x0, 0x200))
    emit(csrrs(x0, 0x300, t0))
    emit(lui(a0, 1))
    emit(lui(a1, 2))
    emit(lui(a2, 3))
    for i, v in enumerate([0x11, 0x22, 0x33, 0x44]):
        emit(addi(t0, x0, v))
        emit(sw(t0, a0, 4 * i))
    emit(addi(t0, x0, 4))          # vl = 4 = VLMAX
    emit(VSETVLI_E32_M1)
    emit(vle32(8, a0))
    emit(vadd_vi(8, 8, 1))
    emit(vse32(8, a1))
    emit(FENCE_IORW)
    fixups = []
    for off, val in [(0, 0x12), (4, 0x23), (8, 0x34), (12, 0x45)]:
        emit(lw(t3, a1, off))
        emit(addi(t4, x0, val))
        fixups.append(len(p))
        emit(0)
    emit(lui(t4, 0x6))
    emit(addi(t4, t4, -0x5a6))
    emit(sw(t4, a2, 0))
    pass_at = len(p)
    emit(jal(x0, 0))
    fail_at = len(p)
    emit(lui(t4, 0x1))
    emit(addi(t4, t4, -0x453))
    emit(sw(t4, a2, 0))
    emit(jal(x0, 0))
    for i in fixups:
        p[i] = bne(t3, t4, (fail_at - i) * 4)
    return p, pass_at, fail_at


words, pass_at, fail_at = program()
out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n")
print("wrote %s: %d words (pass pc 0x%02x, fail pc 0x%02x)" % (out, len(words), pass_at * 4, fail_at * 4))
