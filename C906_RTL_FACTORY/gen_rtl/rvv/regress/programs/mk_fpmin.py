#!/usr/bin/env python3
"""One scalar FP memory form per program, to find which one does not complete.

`mk_fpls.py` (Step 2cu) puts all four forms in one program and stops retiring
right after the `fsw`.  This isolates them: the same prologue, one FP access,
then the marker store, so the marker alone says whether the program got past the
access.

    0x3000  low word read back from the FP slot
    0x3004  0x5a5a if the program reached the end

  usage: mk_fpmin.py <out.pat> [fld|fsd|flw|fsw]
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
def fadd_d(rd, rs1, rs2):         return (1 << 25) | (rs2 << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x53
def fsd(rs2, rs1, imm):           return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (3 << 12) | ((imm & 0x1f) << 7) | 0x23

FENCE_IORW = 0x0ff0000f
x0, t0, t1, t3 = 0, 5, 6, 28
a0, a2 = 10, 12


def li(p, rd, val):
    hi = ((val + 0x800) >> 12) & 0xfffff
    lo = val - (hi << 12)
    p.append(lui(rd, hi))
    p.append(addi(rd, rd, lo))


def program(which, rboff):
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # the harness asserts a vset retired
    li(p, a0, 0x2400)
    emit(lui(a2, 3))
    li(p, t1, 0x40600000)            # 3.5f, and 0x3ff00000 as a double above it
    emit(sw(t1, a0, 0x30))
    li(p, t1, 0x3ff00000)
    emit(sw(t1, a0, 4))
    li(p, t1, 0)
    emit(sw(t1, a0, 0))
    emit(FENCE_IORW)
    if which == "fld":
        emit(fld(0, a0, 0))
    elif which == "fsd":
        emit(fld(0, a0, 0))
        emit(fsd(0, a0, 0x10))
    elif which == "flw":
        emit(flw(3, a0, 0x30))
    elif which == "fadd":
        emit(fld(0, a0, 0))
        emit(fld(1, a0, 8))
        emit(fadd_d(2, 0, 1))
    elif which == "faddsd":
        emit(fld(0, a0, 0))
        emit(fld(1, a0, 8))
        emit(fadd_d(2, 0, 1))
        emit(fsd(2, a0, 0x10))
    elif which == "faddsw":
        emit(fld(0, a0, 0))
        emit(fld(1, a0, 8))
        emit(fadd_d(2, 0, 1))
        emit(fsd(2, a0, 0x10))
        emit(flw(3, a0, 0x30))
        emit(fsw(3, a0, 0x34))
    elif which == "st5":
        # faddsw plus the second double's two operand stores: five integer stores
        # before the fence instead of three.  This is the only difference left
        # between the four-form program (which stops retiring after its fsw) and
        # the one that completes.
        li(p, t1, 0x40000000)
        emit(sw(t1, a0, 0xc))
        li(p, t1, 0)
        emit(sw(t1, a0, 0x8))
        emit(fld(0, a0, 0))
        emit(fld(1, a0, 8))
        emit(fadd_d(2, 0, 1))
        emit(fsd(2, a0, 0x10))
        emit(flw(3, a0, 0x30))
        emit(fsw(3, a0, 0x34))
    elif which in ("ordA", "ordB"):
        # The same five integer stores in the two orders that separate the
        # four-form program (hangs) from its reduction (completes), with no FP
        # access at all: is the order enough on its own?
        if which == "ordA":          # the four-form program's order
            li(p, t1, 0x40000000)
            emit(sw(t1, a0, 0xc))
            li(p, t1, 0)
            emit(sw(t1, a0, 0x8))
        else:                        # the reduction's order
            li(p, t1, 0)
            emit(sw(t1, a0, 0x8))
            li(p, t1, 0x40000000)
            emit(sw(t1, a0, 0xc))
        emit(FENCE_IORW)
    elif which == "rbx":
        # faddsw, which completes, with only the read-back address moved: says
        # whether the stall is about forwarding from the FP store (0x10), about
        # the line (0x20/0x00), or about something else entirely.
        emit(fld(0, a0, 0))
        emit(fld(1, a0, 8))
        emit(fadd_d(2, 0, 1))
        emit(fsd(2, a0, 0x10))
        emit(flw(3, a0, 0x30))
        emit(fsw(3, a0, 0x34))
    elif which == "last30":
        # st5's instruction set with the 3.5f operand store moved to just before
        # the fence, which is the one ordering difference left between the
        # four-form program (hangs) and its reduction (completes).  If this hangs,
        # the FP load is waiting on a store it must forward from.
        li(p, t1, 0x40000000)
        emit(sw(t1, a0, 0xc))
        li(p, t1, 0)
        emit(sw(t1, a0, 0x8))
        li(p, t1, 0x40600000)
        emit(sw(t1, a0, 0x30))
        emit(FENCE_IORW)
        emit(flw(3, a0, 0x30))
        emit(fsw(3, a0, 0x34))
    elif which in ("fpord0", "fpord1", "fpord2", "fpord3"):
        # Five operand stores in the four-form program's order (04,00,0c,08,30),
        # then the FP traffic, varied one thing at a time.  fpord0 is the positive
        # control: it is st5 with the stores reordered, and it should hang.
        li(p, t1, 0x40000000)
        emit(sw(t1, a0, 0xc))
        li(p, t1, 0)
        emit(sw(t1, a0, 0x8))
        li(p, t1, 0x40600000)
        emit(sw(t1, a0, 0x30))
        emit(FENCE_IORW)
        if which == "fpord2":
            emit(fld(0, a0, 0x20))   # a double no store touches
            emit(fld(1, a0, 0x28))
        else:
            emit(fld(0, a0, 0))      # forwards from the pending store at 0x00
            emit(fld(1, a0, 8))
        emit(fadd_d(2, 0, 1))
        emit(fsd(2, a0, 0x10))
        if which != "fpord1":
            if which == "fpord3":
                emit(flw(3, a0, 0x38))   # same line, nothing pending there
            else:
                emit(flw(3, a0, 0x30))   # forwards from the *oldest* pending store
            emit(fsw(3, a0, 0x34))
    elif which in ("nst", "nst0"):
        # The canonical operand-store list truncated to n entries, then the whole
        # FP set.  fpls (5 stores) stalls and fpord0 (6, one of them repeated)
        # completes, so sweep the count instead of guessing which field matters.
        ops = [(0x3ff00000, 0x4), (0x00000000, 0x0), (0x40000000, 0xc),
               (0x00000000, 0x8), (0x40600000, 0x30), (0x00000000, 0x20)]
        for val, off in ops[:nst]:
            li(p, t1, val)
            emit(sw(t1, a0, off))
        emit(FENCE_IORW)
        emit(fld(0, a0, 0))
        emit(fld(1, a0, 8))
        emit(fadd_d(2, 0, 1))
        emit(fsd(2, a0, 0x10))
        emit(flw(3, a0, 0x30))
        emit(fsw(3, a0, 0x34))
    elif which == "fsw":
        emit(flw(3, a0, 0x30))
        emit(fsw(3, a0, 0x34))
    else:
        raise SystemExit("which?")
    emit(lw(t3, a0, 0x0 if which == "nst0" else (0x10 if which == "nst" else rboff)))  # the read-back
    emit(sw(t3, a2, 0))
    if which in ("ordA", "ordB"):
        pass
    li(p, t1, 0x00005a5a)
    emit(sw(t1, a2, 4))
    emit(jal(x0, 0))
    return p


nst = int(sys.argv[3]) if len(sys.argv) > 3 else 5
words = program(sys.argv[2], int(sys.argv[3], 0) if len(sys.argv) > 3 else 0x10)
out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n")
print("wrote %s: %d words" % (out, len(words)))
