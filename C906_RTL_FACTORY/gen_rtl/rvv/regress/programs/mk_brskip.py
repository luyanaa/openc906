#!/usr/bin/env python3
"""Step 2ca control: does a taken branch after vector traffic lose its target's head?

Step 2bz saw a marker store at the top of the fail block never land while the rest
of the block ran.  That evidence came from a program whose fail branch is taken
because `vl` clamped to 4 and the checks past element 4 could never pass, so the
question is now asked cleanly: the same vector traffic, then a compare that is
wrong on purpose, then a taken branch into a block whose first instruction stores a
marker and whose third stores the signature.

  usage: mk_brskip.py <out.pat>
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

# RVV 1.0 vtype immediates: {vma, vta, vsew[1:0], -, vlmul[2:0]} in imm[7:0]
def vt(sew_l2, lmul=0, ta=1, ma=1):
    return (ma << 7) | (ta << 6) | ((sew_l2 & 3) << 3) | (lmul & 7)

FENCE_IORW = 0x0ff0000f
x0, t0, t3, t4 = 0, 5, 28, 29
a0, a1, a2 = 10, 11, 12


def li(p, rd, val):
    """lui + addi, with the usual 0x800 rounding on the low half."""
    hi = ((val + 0x800) >> 12) & 0xfffff
    lo = val - (hi << 12)
    p.append(lui(rd, hi))
    p.append(addi(rd, rd, lo))


def program():
    p = []
    emit = p.append
    emit(addi(t0, x0, 0x200))      # VS Initial
    emit(0x3002a073)               # csrs mstatus, t0
    emit(lui(a0, 1))               # 0x1000 source
    emit(lui(a1, 2))               # 0x2000 destination
    emit(lui(a2, 3))               # 0x3000 signature
    # sixteen known bytes at 0x1000..0x100f, four per store
    for i, base in enumerate([0x01, 0x05, 0x09, 0x0d]):
        li(p, t0, base | ((base + 1) << 8) | ((base + 2) << 16) | ((base + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    emit(addi(t0, x0, 16))         # AVL = 16 = VLMAX for e8/m1, so nothing clamps
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, ta, ma
    emit(vle8(8, a0))
    emit(vadd_vi(8, 8, 1))
    emit(vse8(8, a1))
    emit(FENCE_IORW)
    # one compare, wrong on purpose, so the fail branch is always taken
    emit(lw(t3, a1, 0))            # 0x05040302 after the add
    li(p, t4, 0x0bad)              # ... never equal to that
    fixups = [len(p)]
    emit(0)
    li(p, t4, 0x5a5a)              # pass (never reached)
    emit(sw(t4, a2, 0))
    emit(jal(x0, 0))
    fail_at = len(p)
    li(p, t4, 0x0056)
    emit(sw(t4, a2, 4))            # marker at 0x3004, first instruction of the block
    li(p, t4, 0x0bad)
    emit(sw(t4, a2, 0))            # signature, third instruction
    emit(jal(x0, 0))
    for i in fixups:
        p[i] = bne(t3, t4, (fail_at - i) * 4)
    return p


words = program()
out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n")
print("wrote %s: %d words (vtype 0x%02x = e8/m1)" % (out, len(words), vt(0, 0)))
