#!/usr/bin/env python3
"""Scalar floating-point load/store regression (Step 2cu).

The shared-LSU ownership gate in `aq_lsu_ag.v` is `FVLS | FFLS` (func[11] |
func[10]), and the scalar FP loads/stores carry the same bit 10 as the vector
ones (`FUNC_FLD` / `FUNC_FSD` in `aq_idu_cfig.h`).  So a plain `fld`/`fsd` can be
mistaken for a vector beat.  This program exercises the four scalar FP memory
forms and reads the results back through the system memory.

The harness prints only words 0x3000 and 0x3004 (`ram0..ram7.mem[0x300]`), so
everything this program wants to observe has to land in those eight bytes --
an earlier cut put the end marker at 0x300c and looked like a hang when it was
simply never printed.  Two modes therefore, instead of one signature:

  val   0x3000 = low word of the double read back after fld+fadd.d+fsd
        0x3004 = high word, 0x40080000 for 1.0 + 2.0 = 3.0
        (0x00000000 / 0x40080000 also proves the program reached the end)
  mark  0x3000 = word read back after flw+fsw of 3.5f, 0x40600000
        0x3004 = 0x5a5a, stored last, so the marker alone says the end was reached

  usage: mk_fpls.py <out.pat> [val|mark] [fence]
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
x0, t0, t1, t2, t3 = 0, 5, 6, 7, 28
a0, a2 = 10, 12


def li(p, rd, val):
    hi = ((val + 0x800) >> 12) & 0xfffff
    lo = val - (hi << 12)
    p.append(lui(rd, hi))
    p.append(addi(rd, rd, lo))


def program(mode, fence2):
    p = []
    emit = p.append
    # FS=3 (bits 14:13) and VS=Initial (bit 9): FP has to be switched on before
    # the first fld, or every FP access traps instead of loading.
    li(p, t0, 0x6200)
    emit(0x3002a073)                 # csrs mstatus, t0
    # The harness asserts that a vset retired before it prints anything.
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
    emit(fsd(2, a0, 0x10))           # double store
    emit(flw(3, a0, 0x30))           # 3.5f
    emit(fsw(3, a0, 0x34))
    if fence2:
        emit(FENCE_IORW)             # the trailing fence, to see whether it retires
    if mode == "val":
        emit(lw(t0, a0, 0x10))       # low word of the 3.0 double
        emit(sw(t0, a2, 0))
        emit(lw(t0, a0, 0x14))       # high word
        emit(sw(t0, a2, 4))
    else:
        emit(lw(t3, a0, 0x34))       # what flw/fsw left in memory
        emit(sw(t3, a2, 0))
        li(p, t1, 0x00005a5a)
        emit(sw(t1, a2, 4))          # 0x3004: reached the end
    emit(jal(x0, 0))
    return p


mode = sys.argv[2] if len(sys.argv) > 2 else "val"
fence2 = len(sys.argv) > 3 and sys.argv[3] == "fence"
words = program(mode, fence2)
out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n")
print("wrote %s: %d words mode=%s fence2=%s" % (out, len(words), mode, fence2))
