#!/usr/bin/env python3
"""Does a plain `fence` reach the cp0 fence FSM at all?  A scalar-only control.

The vector fence program passed, but the cp0 fence FSM (state 1 = FNC_FENC, the
state that waits for lsu_cp0_fence_ack) never changed state during it.  Either a
plain `fence` is not decoded as a cp0 sync at all, or the one that follows a
vector store is dropped like the scalar load in Step 2bw was.  This program has
no vector instructions: one store, a fence, a load that must see the store, and
the pass signature.

usage: mk_fence3.py <out.pat>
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

FENCE_IORW = 0x0ff0000f
x0, t0, t3, t4 = 0, 5, 28, 29
a0, a1, a2 = 10, 11, 12

p = []
emit = p.append
emit(addi(t0, x0, 0x200))
emit(csrrs(x0, 0x300, t0))        # VS Initial, so the tb's VS check is satisfied
emit(lui(a0, 1))                  # 0x1000 source
emit(lui(a1, 2))                  # 0x2000 destination (also the R2B check's dst)
emit(lui(a2, 3))                  # 0x3000 signature
emit(addi(t0, x0, 0x77))
emit(sw(t0, a0, 0))               # 0x1000 = 0x77
emit(sw(t0, a1, 0))               # also 0x2000, so the tb's R2B dst check does NOT match:
                                  # run this one WITHOUT +RVV_R2B_SMOKE
emit(FENCE_IORW)                  # <- the instruction under test
emit(lw(t3, a0, 0))
emit(addi(t4, x0, 0x77))
fix = len(p); emit(0)             # bne t3, t4, fail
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
p[fix] = bne(t3, t4, (fail_at - fix) * 4)

out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in p) + "\n")
print("wrote %s: %d words (pass pc 0x%02x, fail pc 0x%02x)" % (out, len(p), pass_at * 4, fail_at * 4))
