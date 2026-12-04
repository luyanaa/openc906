#!/usr/bin/env python3
"""Step 2cb: how far does a taken branch overshoot, and does it scale with beats?

`iu_ifu_tar_pc` carried 0x84 for a branch whose target is 0x7c -- target + 8 -- after a
two-beat vector store, and the IU's PC counter (`bju_pcgen_pc`) advances by one
instruction on every `rtu_iu_ex1_cmplt`.  If the new path completes a vector access
once per beat instead of once, the PC drifts by four bytes per extra completion: a
two-beat store drifts 8, a four-beat store 16, an eight-beat store 32.

This program measures the drift instead of assuming it: an unconditional branch jumps
over a landing pad of sixteen `addi t4,t4,1`, so the value left at 0x3004 is
`16 - skipped`.  The store in front of the branch moves `avl` bytes = `avl/8` beats.

  usage: mk_drift.py <out.pat> <lmul_log> <avl>
"""
import io
import sys

def enc_i(op, rd, f3, rs1, imm):  return ((imm & 0xfff) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op
def addi(rd, rs1, imm):           return enc_i(0x13, rd, 0, rs1, imm)
def lui(rd, imm20):               return ((imm20 & 0xfffff) << 12) | (rd << 7) | 0x37
def sw(rs2, rs1, imm):            return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x23
def beq(rs1, rs2, off):
    o = off & 0x1fff
    return (((o >> 12) & 1) << 31) | (((o >> 5) & 0x3f) << 25) | (rs2 << 20) | (rs1 << 15) | (0 << 12) | (((o >> 1) & 0xf) << 8) | (((o >> 11) & 1) << 7) | 0x63
def jal(rd, off=0):
    o = off & 0x1fffff
    return (((o >> 20) & 1) << 31) | (((o >> 1) & 0x3ff) << 21) | (((o >> 11) & 1) << 20) | (((o >> 12) & 0xff) << 12) | (rd << 7) | 0x6f
def vle8(vd, rs1):                return (1 << 25) | (rs1 << 15) | (0 << 12) | (vd << 7) | 0x07
def vse8(vs3, rs1):               return (1 << 25) | (rs1 << 15) | (0 << 12) | (vs3 << 7) | 0x27
def vsetvli(rd, rs1, vtype):      return ((vtype & 0x7ff) << 20) | (rs1 << 15) | (7 << 12) | (rd << 7) | 0x57

x0, t0, t3, t4, t5 = 0, 5, 28, 29, 30
a0, a1, a2 = 10, 11, 12
PAD = 16


def li(p, rd, val):
    hi = ((val + 0x800) >> 12) & 0xfffff
    lo = val - (hi << 12)
    p.append(lui(rd, hi))
    p.append(addi(rd, rd, lo))
    return lo if False else None


def program(lmul_log, avl):
    p = []
    emit = p.append
    vtype = (1 << 7) | (1 << 6) | ((lmul_log & 7) << 3) | 0   # ma, ta, e8, lmul
    emit(addi(t0, x0, 0x200))      # VS Initial
    emit(0x3002a073)               # csrs mstatus, t0
    emit(lui(a0, 1))               # 0x1000 source
    emit(lui(a1, 2))               # 0x2000 destination
    emit(lui(a2, 3))               # 0x3000 signature
    for i in range(16):            # 64 known bytes, four per store
        li(p, t0, i * 4 + 1)
        emit(sw(t0, a0, 4 * i))
    emit(addi(t0, x0, avl))
    emit(vsetvli(x0, t0, vtype))
    emit(vle8(8, a0))
    emit(vse8(8, a1))
    emit(addi(t4, x0, 0))          # the landing-pad counter
    branch_at = len(p)
    emit(0)                        # beq x0,x0, pad
    emit(jal(x0, 0))               # skipped path
    pad_at = len(p)
    for _ in range(PAD):
        emit(addi(t4, t4, 1))
    emit(sw(t4, a2, 4))            # PAD - skipped
    li(p, t5, 0x0bad)
    emit(sw(t5, a2, 0))            # 0x3000 = 0bad, so the dump always shows both
    emit(jal(x0, 0))
    p[branch_at] = beq(x0, x0, (pad_at - branch_at) * 4)
    return p


lmul_log = int(sys.argv[2])
avl = int(sys.argv[3])
words = program(lmul_log, avl)
out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n")
print("wrote %s: %d words, e8/m%d, avl=%d (%d beats)" % (out, len(words), 1 << lmul_log, avl, avl // 8))
