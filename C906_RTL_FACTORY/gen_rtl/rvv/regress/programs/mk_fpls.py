#!/usr/bin/env python3
"""Scalar floating-point load/store regression (Step 2cu).

The shared-LSU ownership gate in `aq_lsu_ag.v` is `FVLS | FFLS` (func[11] |
func[10]), and the scalar FP loads/stores carry the same bit 10 as the vector
ones (`FUNC_FLD` / `FUNC_FSD` in `aq_idu_cfig.h`).  So a plain `fld`/`fsd` can be
mistaken for a vector beat.  This program exercises the four scalar FP memory
forms and prints what memory got, so the gate can be judged with the switch off
and on instead of by reading the OR.

    0x3000/0x3004  low/high word of the double read back after fld+fadd.d+fsd
                   (1.0 + 2.0 -> 0x4008000000000000)
    0x3008         word read back after flw+fsw (0x40600000 = 3.5f)
    0x300c         0x5a5a if the program ran to the end

`mode` picks what the read-back loads read: `fwd` (default) reads the words the FP
stores wrote, so a load has to be forwarded out of an FP store's buffer entry;
`sep` reads words the integer stores wrote, so the same FP traffic runs but no
load depends on an FP store.

  usage: mk_fpls.py <out.pat> [fwd|sep]
"""
import io
import sys

def enc_i(op, rd, f3, rs1, imm):  return ((imm & 0xfff) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op
def addi(rd, rs1, imm):           return enc_i(0x13, rd, 0, rs1, imm)
def lw(rd, rs1, imm):             return enc_i(0x03, rd, 2, rs1, imm)
def lui(rd, imm20):               return ((imm20 & 0xfffff) << 12) | (rd << 7) | 0x37
def sw(rs2, rs1, imm):            return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x23
def srli(rd, rs1, sh):            return ((sh & 0x3f) << 20) | (rs1 << 15) | (5 << 12) | (rd << 7) | 0x13
def jal(rd, off=0):
    o = off & 0x1fffff
    return (((o >> 20) & 1) << 31) | (((o >> 1) & 0x3ff) << 21) | (((o >> 11) & 1) << 20) | (((o >> 12) & 0xff) << 12) | (rd << 7) | 0x6f
def flw(rd, rs1, imm):            return enc_i(0x07, rd, 2, rs1, imm)
def fsw(rs2, rs1, imm):           return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x23
def fld(rd, rs1, imm):            return enc_i(0x07, rd, 3, rs1, imm)
def fsd(rs2, rs1, imm):           return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (3 << 12) | ((imm & 0x1f) << 7) | 0x23
def vsetvli(rd, rs1, vtype):      return ((vtype & 0x7ff) << 20) | (rs1 << 15) | (7 << 12) | (rd << 7) | 0x57
def vt(sew_l2, lmul=0, ta=1, ma=1):
    return (ma << 7) | (ta << 6) | ((sew_l2 & 3) << 3) | (lmul & 7)
def fadd_d(rd, rs1, rs2):         return (1 << 25) | (rs2 << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x53

FENCE_IORW = 0x0ff0000f
x0, t0, t1, t2, t3 = 0, 5, 6, 7, 28
a0, a1, a2 = 10, 11, 12


def li(p, rd, val):
    hi = ((val + 0x800) >> 12) & 0xfffff
    lo = val - (hi << 12)
    p.append(lui(rd, hi))
    p.append(addi(rd, rd, lo))


def program(mode):
    p = []
    emit = p.append
    # FS=3 (bits 14:13) and VS=Initial (bit 9): FP has to be switched on before
    # the first fld, or every FP access traps instead of loading.
    li(p, t0, 0x6200)
    emit(0x3002a073)                 # csrs mstatus, t0
    # The harness's smoke block asserts that a vset retired (vset_dirty_seen) and
    # only prints the signature words underneath that check, so this program has
    # to carry one too -- harmless, it is the same e8/m1 the other tests use.
    emit(addi(t0, x0, 16))           # AVL = VLMAX for e8/m1
    emit(vsetvli(x0, t0, vt(0, 0)))
    li(p, a0, 0x2400)                # operand memory, clear of the R2b dst block
    emit(lui(a2, 3))                 # 0x3000 signature
    li(p, t1, 0x3ff00000)            # 1.0 double, high word
    emit(sw(t1, a0, 4))
    li(p, t1, 0)
    emit(sw(t1, a0, 0))              # low word
    li(p, t1, 0x40000000)            # 2.0 double, high word
    emit(sw(t1, a0, 12))
    li(p, t1, 0)
    emit(sw(t1, a0, 8))
    li(p, t1, 0x40600000)            # 3.5f
    emit(sw(t1, a0, 0x30))
    emit(FENCE_IORW)
    emit(fld(0, a0, 0))              # f0 = 1.0
    emit(fld(1, a0, 8))              # f1 = 2.0
    emit(fadd_d(2, 0, 1))            # f2 = 3.0
    emit(fsd(2, a0, 0x10))           # double store, separate from the float slot
    emit(flw(3, a0, 0x30))
    emit(fsw(3, a0, 0x34))
    # No trailing fence: measured separately, a FENCE behind stores does not
    # retire (the open ordering item), and it would hide the FP question behind
    # it.  The loads below rest on store-to-load forwarding, which the integer
    # drift cases already exercise.
    if mode == "fwd":
        # Read back through the FP stores: the load has to be satisfied by the
        # STB entry the FP store created.
        emit(lw(t0, a0, 0x10))       # low word of the 3.0 double
        emit(sw(t0, a2, 0))
        emit(lw(t0, a0, 0x14))       # high word
        emit(sw(t0, a2, 4))
        emit(lw(t3, a0, 0x34))       # what flw/fsw left there
        emit(sw(t3, a2, 8))
    elif mode == "sep1":
        # Same FP traffic, one read-back load: tells "the FP access" apart from
        # "how many memory ops follow it" (the four-form program stops retiring
        # right after the fsw, and each form alone completes).
        emit(lw(t0, a0, 0x0))
        emit(sw(t0, a2, 0))
    else:
        # Read back words the integer stores wrote, so nothing has to come out of
        # an FP store's place in the store buffer.  Same FP traffic, no forwarding
        # across it: separates "the FP access itself" from "a later load behind it".
        emit(lw(t0, a0, 0x0))
        emit(sw(t0, a2, 0))
        emit(lw(t0, a0, 0x4))
        emit(sw(t0, a2, 4))
        emit(lw(t3, a0, 0x30))
        emit(sw(t3, a2, 8))
    li(p, t1, 0x00005a5a)
    emit(sw(t1, a2, 0xc))
    emit(jal(x0, 0))
    return p


words = program(sys.argv[2] if len(sys.argv) > 2 else "fwd")
out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n")
print("wrote %s: %d words" % (out, len(words)))
