#!/usr/bin/env python3
"""Does a scalar FP load see memory, and does a scalar FP store reach it?

`mk_fpls.py` completes but reads back zeros where 3.0's high word and the 3.5f
float should be, so either the FP store data never reaches memory, or a later
load does not forward from it, or the FP load itself read stale memory.  These
programs separate those three:

  ldfwd   3.5f in memory, then `flw` it and `fsw` the value to 0x3000.
          0x3000 = 0x40600000 means the FP load got the right data.
  ldslow  same with a delay between the operand store and the `flw`, so the
          operand store has certainly drained: separates "no forwarding into an
          FP load" from "FP load is broken".
  stslow  `fsd` of 3.0, then a delay, then an integer load of 0x2414.
          0x3004 = 0x40080000 means the FP store reached memory.

  usage: mk_fpd.py <out.pat> [ldfwd|ldslow|stslow] [delay]
"""
import io
import sys

def enc_i(op, rd, f3, rs1, imm):  return ((imm & 0xfff) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op
def addi(rd, rs1, imm):           return enc_i(0x13, rd, 0, rs1, imm)
def lw(rd, rs1, imm):             return enc_i(0x03, rd, 2, rs1, imm)
def lui(rd, imm20):               return ((imm20 & 0xfffff) << 12) | (rd << 7) | 0x37
def sw(rs2, rs1, imm):            return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x23
def jal(rd, off=0):
    o = off & 0x1fffff
    return (((o >> 20) & 1) << 31) | (((o >> 1) & 0x3ff) << 21) | (((o >> 11) & 1) << 20) | (((o >> 12) & 0xff) << 12) | (rd << 7) | 0x6f
def vsetvli(rd, rs1, vtype):      return ((vtype & 0x7ff) << 20) | (rs1 << 15) | (7 << 12) | (rd << 7) | 0x57
def vt(sew_l2, lmul=0, ta=1, ma=1):
    return (ma << 7) | (ta << 6) | ((sew_l2 & 3) << 3) | (lmul & 7)
def flw(rd, rs1, imm):            return enc_i(0x07, rd, 2, rs1, imm)
def fsw(rs2, rs1, imm):           return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x23
def fld(rd, rs1, imm):            return enc_i(0x07, rd, 3, rs1, imm)
def fsd(rs2, rs1, imm):           return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (3 << 12) | ((imm & 0x1f) << 7) | 0x23
def fadd_d(rd, rs1, rs2):         return (1 << 25) | (rs2 << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x53

FENCE_IORW = 0x0ff0000f
x0, t0, t1, t3, t5 = 0, 5, 6, 28, 30
a0, a2 = 10, 12


def li(p, rd, val):
    hi = ((val + 0x800) >> 12) & 0xfffff
    lo = val - (hi << 12)
    p.append(lui(rd, hi))
    p.append(addi(rd, rd, lo))


def program(mode, delay):
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))
    li(p, a0, 0x2400)
    emit(lui(a2, 3))
    li(p, t1, 0x40600000)            # 3.5f at 0x2430
    emit(sw(t1, a0, 0x30))
    li(p, t1, 0x3ff00000)            # 1.0 at 0x2400
    emit(sw(t1, a0, 4))
    li(p, t1, 0)
    emit(sw(t1, a0, 0))
    emit(FENCE_IORW)
    if mode in ("ldfwd", "ldslow"):
        if mode == "ldslow":
            for _ in range(delay):
                emit(addi(t5, t5, 1))
        emit(flw(3, a0, 0x30))
        emit(fsw(3, a2, 0))          # 0x3000 = 3.5f if the load was right
    else:
        emit(fld(0, a0, 0))          # f0 = 1.0
        emit(fadd_d(2, 0, 0))        # f2 = 2.0 (doubles the value, no operand needed)
        emit(fsd(2, a0, 0x10))       # 0x2410 = 2.0
        for _ in range(delay):
            emit(addi(t5, t5, 1))
        emit(lw(t3, a0, 0x14))       # high word: 0x40000000 for 2.0
        emit(sw(t3, a2, 4))
    li(p, t1, 0x00005a5a)
    emit(sw(t1, a2, 4 if mode in ("ldfwd", "ldslow") else 0))
    emit(jal(x0, 0))
    return p


mode = sys.argv[2] if len(sys.argv) > 2 else "ldfwd"
delay = int(sys.argv[3]) if len(sys.argv) > 3 else 20
words = program(mode, delay)
out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n")
print("wrote %s: %d words mode=%s delay=%d" % (out, len(words), mode, delay))
