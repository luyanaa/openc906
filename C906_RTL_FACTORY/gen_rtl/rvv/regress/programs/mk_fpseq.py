#!/usr/bin/env python3
"""Scalar FP sequences from the FP regression list (Step 2df).

Each program sets its own operands with integer stores, runs one sequence, and
reads the result back through the system memory into the two words the harness
prints (0x3000, 0x3004) plus a 0x5a5a marker in 0x3004.

  flwfsw    flw of 3.5f then fsd -- checks the 32-bit move and NaN-boxing:
            0x3000/0x3004 = the double the boxed value stores
  fmvdx     fmv.d.x (GPR -> FPR) then fsd: the bit pattern must survive
  fadd      fld, fadd.d, fsd: 1.0 + 1.0 -> 0x4000000000000000
  f0case    fld f0 then fsd f0: f0 is not a zero register
  twowrites fld f0 twice from different addresses then fsd f0: the later
            producer must win
  fstap     FS=Off (VS stays Initial so the vset still retires): the first FP
            instruction must raise an illegal-instruction trap.  A handler
            records mcause in 0x3000 and mepc in 0x3004 and nothing may reach
            0x2410.  Expected: 0x3000 = 2, 0x3004 = the fld's own address.

  usage: mk_fpseq.py <out.pat> <mode>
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
def vt(sew_l2, lmul=0, ta=1, ma=1): return (ma << 7) | (ta << 6) | ((sew_l2 & 3) << 3) | (lmul & 7)
def flw(rd, rs1, imm):            return enc_i(0x07, rd, 2, rs1, imm)
def fld(rd, rs1, imm):            return enc_i(0x07, rd, 3, rs1, imm)
def fsw(rs2, rs1, imm):           return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x27
def fsd(rs2, rs1, imm):           return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (3 << 12) | ((imm & 0x1f) << 7) | 0x27
def fadd_d(rd, rs1, rs2):         return (1 << 25) | (rs2 << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x53
def fmv_d_x(rd, rs1):             return (0x79 << 25) | (0 << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x53

FENCE_IORW = 0x0ff0000f
x0, t0, t1, t3 = 0, 5, 6, 28
a0, a2 = 10, 12


def li(p, rd, val):
    hi = ((val + 0x800) >> 12) & 0xfffff
    lo = val - (hi << 12)
    p.append(lui(rd, hi))
    p.append(addi(rd, rd, lo))


def skeleton(kind):
    """mtvec/handler plumbing with a body chosen by `kind`.

    0x3000/0x3004 get mcause/mepc from the handler, or 0xbad0 and the high
    word of 0x2410 when nothing traps, so the two outcomes stay distinct.
    """
    p = []
    emit = p.append
    if kind in ("trapok", "fsonly", "rmbad", "zerobad"):
        li(p, t0, 0x6200)            # FS=3, VS=Initial: FP is usable
    else:
        li(p, t0, 0x200)             # VS=Initial, FS=Off
    emit(0x3002a073)                 # csrw mstatus, t0
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))
    li(p, a0, 0x2400)
    li(p, a2, 0x3000)
    li(p, t1, 0x3ff00000)            # 1.0 at 0x2400
    emit(sw(t1, a0, 4))
    li(p, t1, 0)
    emit(sw(t1, a0, 0))
    emit(FENCE_IORW)
    mtvec_slot = len(p)
    p.extend([0, 0, 0])              # lui/addi/csrw mtvec, patched below
    body = len(p)
    if kind == "fstap":
        emit(fld(0, a0, 0))          # must trap: FS == 0
        emit(fadd_d(2, 0, 0))
        emit(fsd(2, a0, 0x10))
    elif kind == "fsonly":
        emit(fld(0, a0, 0))          # legal: FS == 3
        emit(fadd_d(2, 0, 0))
        emit(fsd(2, a0, 0x10))
    elif kind == "trapok":
        emit(0xfff022f3)             # csrr t0, 0xfff: an illegal CSR
    elif kind == "rmbad":
        emit((1 << 25) | (0 << 15) | (5 << 12) | (2 << 7) | 0x53)  # rm=101
    elif kind == "zerobad":
        emit(0x00000000)             # an all-zero instruction: certainly illegal
    elif kind == "fsoffint":
        emit(addi(t3, x0, 0x123))    # integer work only, FS stays Off
        emit(sw(t3, a2, 4))
    skip_slot = len(p)
    emit(0)                          # jal x0 -> past the handler
    handler_idx = len(p)
    emit(0x342022f3)                 # csrr t0, mcause
    emit(sw(t0, a2, 0))
    emit(0x341022f3)                 # csrr t0, mepc
    emit(sw(t0, a2, 4))
    emit(jal(x0, 0))
    notrap_idx = len(p)
    li(p, t3, 0xbad0)
    emit(sw(t3, a2, 0))
    emit(lw(t3, a0, 0x14))           # the high word at 0x2410
    emit(sw(t3, a2, 4))
    emit(jal(x0, 0))
    p[mtvec_slot] = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler_idx * 4)
    p[mtvec_slot + 2] = 0x30529073   # csrw mtvec, t3
    p[skip_slot] = jal(x0, (notrap_idx - skip_slot) * 4)
    return p, handler_idx * 4, body * 4


def program(mode):
    p = []
    emit = p.append
    if mode != "fstap":
        li(p, t0, 0x6200)            # FS=3, VS=Initial
        emit(0x3002a073)
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # the harness asserts a vset retired
    li(p, a0, 0x2400)
    emit(lui(a2, 3))
    li(p, t1, 0x3ff00000)            # 1.0 at 0x2400
    emit(sw(t1, a0, 4))
    li(p, t1, 0)
    emit(sw(t1, a0, 0))
    li(p, t1, 0x40000000)            # 2.0 at 0x2408
    emit(sw(t1, a0, 0xc))
    emit(sw(t1, a0, 8))
    li(p, t1, 0x40600000)            # 3.5f at 0x2430, low half zero
    emit(sw(t1, a0, 0x30))
    li(p, t1, 0)
    emit(sw(t1, a0, 0x34))
    emit(FENCE_IORW)
    if mode == "flwfsw":
        emit(flw(3, a0, 0x30))       # f3 = 3.5f, upper bits must be all ones
        emit(fsd(3, a0, 0x10))       # 0x2410 = ffff_ffff_4060_0000
    elif mode == "fmvdx":
        li(p, t1, 0x12345678)
        emit(fmv_d_x(4, t1))         # f4 = 0x0000000012345678
        emit(fsd(4, a0, 0x10))
    elif mode == "fadd":
        emit(fld(0, a0, 0))
        emit(fadd_d(2, 0, 0))        # f2 = 2.0
        emit(fsd(2, a0, 0x10))
    elif mode == "f0case":
        emit(fld(0, a0, 0))          # f0 = 1.0, not zero
        emit(fsd(0, a0, 0x10))
    elif mode == "twowrites":
        emit(fld(0, a0, 0))          # f0 = 1.0
        emit(fld(0, a0, 8))          # f0 = 2.0, the later producer
        emit(fsd(0, a0, 0x10))
    else:
        raise SystemExit("mode?")
    emit(lw(t3, a0, 0x14))           # high word of the result
    emit(sw(t3, a2, 0))
    emit(lw(t3, a0, 0x10))           # low word
    emit(sw(t3, a2, 4))
    emit(jal(x0, 0))
    return p


if sys.argv[2] in ("fstap", "fsonly", "trapok", "rmbad", "fsoffint", "zerobad"):
    words, mtvec, body_ea = skeleton(sys.argv[2])
    print("mtvec=0x%x body_ea=0x%x" % (mtvec, body_ea))
else:
    words = program(sys.argv[2])
out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n")
print("wrote %s: %d words mode=%s" % (out, len(words), sys.argv[2]))
