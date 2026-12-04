#!/usr/bin/env python3
"""A vector-store / fence / scalar-read-back program, same memory map as RVV_R2b.

    src 0x1000..0x101f   8 x sw 0x11..0x88
    dst 0x2000..0x201f   8 x e32 stored by vse32.v (4 beats)
    sig 0x3000           0x5a5a when every scalar read-back matched

The only difference from RVV_R2b is the `fence` between the vector store and the
first scalar load, and vl = 8 instead of 4 so the store has four beats to still be
in flight when the fence is looked at.  The testbench's RVV_R2B_SMOKE check reads
the same addresses, so the existing pass criterion applies unchanged.

usage: mk_fence.py <out.pat>
"""
import io
import sys

# ---- encoders (same as mk_r2b.py, whose selftest pinned them) ------------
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
    emit(addi(t0, x0, 8))          # vl = 8 -> four 8-byte beats out of the AG
    emit(VSETVLI_E32_M1)
    emit(vle32(8, a0))
    emit(vadd_vi(8, 8, 1))
    emit(vse32(8, a1))
    emit(FENCE_IORW)               # <- the instruction under test
    checks = [(0, 0x12), (4, 0x23), (8, 0x34), (12, 0x45),
              (16, 0x56), (20, 0x67), (24, 0x78), (28, 0x89)]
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
    # A marker first, so a run that reaches the label at all but loses the next
    # instructions is distinguishable from one that never gets here.
    emit(addi(t4, x0, -0x56))      # 0x00aa in the low half
    emit(sw(t4, a2, 4))            # marker at 0x3004
    emit(lui(t4, 0x1))             # 0x0bad = (0x1 << 12) - 0x453
    emit(addi(t4, t4, -0x453))
    emit(sw(t4, a2, 0))
    emit(jal(x0, 0))               # fail: j .
    for i in fixups:
        p[i] = bne(t3, t4, (fail_at - i) * 4)
    return p, pass_at, fail_at


def pat(words):
    return "\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n"


words, pass_at, fail_at = program()
out = sys.argv[1]
io.open(out, "w").write(pat(words))
print("wrote %s: %d words (pass at word %d = pc 0x%02x, fail at word %d = pc 0x%02x)"
      % (out, len(words), pass_at, pass_at * 4, fail_at, fail_at * 4))
for i, w in enumerate(words):
    if w == FENCE_IORW:
        print("fence at word %d = pc 0x%02x" % (i, i * 4))
