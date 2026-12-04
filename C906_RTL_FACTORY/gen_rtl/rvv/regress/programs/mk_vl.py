#!/usr/bin/env python3
"""Step 2ca: what does `vl` actually become, and how much does a vector store move?

The vl=8 program's signature failure has been read for two steps as "two of four
store beats are lost".  It is only that if `vl` really became 8: VLEN is 128, so
with e32/m1 VLMAX is 4 and an AVL of 8 clamps to 4 -- and then the four zero bytes
at 0x2010 are the architecture, not a defect.

This program settles it from the inside: `vsetvli rd, t0, ...` writes the new `vl`
into an integer register, and the program stores it at 0x3004, which the
testbench's existing signature dump already prints as the second 32-bit group.

  usage: mk_vl.py <out.pat> <vtype_hex>
         vtype 0x0c2 = e32/m1, 0x0d0 = e8/m4 (the constant the earlier programs
         used, whose comment calls it e32/m1)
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
def vle32(vd, rs1):               return (1 << 25) | (rs1 << 15) | (6 << 12) | (vd << 7) | 0x07
def vse32(vs3, rs1):              return (1 << 25) | (rs1 << 15) | (6 << 12) | (vs3 << 7) | 0x27
def vadd_vi(vd, vs2, imm):        return (1 << 25) | (vs2 << 20) | ((imm & 0x1f) << 15) | (3 << 12) | (vd << 7) | 0x57
def vsetvli(rd, rs1, vtype):      return ((vtype & 0x7ff) << 20) | (rs1 << 15) | (7 << 12) | (rd << 7) | 0x57

FENCE_IORW = 0x0ff0000f
x0, t0, t3, t4 = 0, 5, 28, 29
a0, a1, a2 = 10, 11, 12


def program(vtype):
    p = []
    emit = p.append
    emit(addi(t0, x0, 0x200))      # VS Initial
    emit(0x3002a073)               # csrs mstatus, t0  (csrrs x0,0x300,t0)
    emit(lui(a0, 1))               # 0x1000 source
    emit(lui(a1, 2))               # 0x2000 destination
    emit(lui(a2, 3))               # 0x3000 signature
    for i, v in enumerate([0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88]):
        emit(addi(t0, x0, v))
        emit(sw(t0, a0, 4 * i))
    emit(addi(t0, x0, 8))          # AVL = 8, so a clamping vsetvli shows it
    emit(vsetvli(t3, t0, vtype))   # t3 = the new vl
    emit(sw(t3, a2, 4))            # ... into the signature's second word
    emit(vle32(8, a0))
    emit(vadd_vi(8, 8, 1))
    emit(vse32(8, a1))
    emit(FENCE_IORW)
    # Eight checks, so the program itself says how many elements the store moved:
    # if vl clamped to 4, element 4..7 stay zero and this reports the mismatch.
    checks = [(0, 0x12), (4, 0x23), (8, 0x34), (12, 0x45),
              (16, 0x56), (20, 0x67), (24, 0x78), (28, 0x89)]
    fixups = []
    for off, val in checks:
        emit(lw(t3, a1, off))
        emit(addi(t4, x0, val))
        fixups.append(len(p))
        emit(0)
    emit(lui(t4, 0x6))
    emit(addi(t4, t4, -0x5a6))     # 0x5a5a
    emit(sw(t4, a2, 0))
    pass_at = len(p)
    emit(jal(x0, 0))
    fail_at = len(p)
    emit(lui(t4, 0x1))
    emit(addi(t4, t4, -0x453))     # 0x0bad
    emit(sw(t4, a2, 0))
    emit(jal(x0, 0))
    for i in fixups:
        p[i] = bne(t3, t4, (fail_at - i) * 4)
    return p


vtype = int(sys.argv[2], 16)
words = program(vtype)
out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n")
print("wrote %s: %d words, vtype=0x%03x (vsew=%d vlmul=%d vta=%d vma=%d)"
      % (out, len(words), vtype, vtype & 7, (vtype >> 3) & 7, (vtype >> 6) & 1, (vtype >> 7) & 1))
