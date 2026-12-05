#!/usr/bin/env python3
"""Scalar FP and scalar/vector memory sequences (Steps 2df, 2dg, 2dh).

Two families live here.

The FP family (Step 2df) sets its own operands with integer stores, runs one
sequence, copies the words at 0x2410 into the signature (0x3000 = the word at
0x2414, 0x3004 = the word at 0x2410), and parks in `jal x0, 0`:

  flwfsw     flw of 3.5f then fsd          -> ffffffff / 40600000 (NaN-boxing)
  fmvdx      fmv.d.x then fsd              -> 00000000 / 12345678
  fadd       fld, fadd.d, fsd              -> 40000000 / 00000000
  f0case     fld f0 then fsd f0            -> 3ff00000 / 00000000
  twowrites  fld f0 twice, then fsd f0     -> 40000000 / 40000000
  fmadd      fld, fld, fmadd.d, fsd        -> 40080000 / 00000000  (3.0)
  fmadd2     the same with deadbeef/cafebabe seeded at 0x2410 first
  fsw32      flw then fsw                  -> 00000000 / 40600000

The trap skeleton (Step 2dg) points mtvec at a handler that records mcause in
0x3000 and mepc in 0x3004, and a fall-through path that leaves 0xbad0 behind, so
"trapped" and "did not trap" stay distinct.  Kinds: fstap, fsonly, trapok,
rmbad, fsoffint, zerobad.

The mix family (Step 2dh) puts a scalar FP access between vector accesses:

  mixv       vle8 -> vse8, then an integer load of the store's target
  mixl       vle8 -> vadd.vi -> vse8, then the integer load
  mixf       fld -> fsd in this exact program shape
  mixn       the same shape with no vector instruction at all
  mixbase    the bring-up case's exact vle8/vse8 at 0x1000 -> 0x2000
  mixbasealu the same with vadd.vi between them
  mix        vse8 -> fld -> fsd -> vle8 -> vse8, the whole chain
  mixfinal   the same chain, verbosely

usage: mk_fpseq.py <out.pat> <mode>
"""
import io
import sys

def enc_i(op, rd, f3, rs1, imm):  return ((imm & 0xfff) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op
def addi(rd, rs1, imm):           return enc_i(0x13, rd, 0, rs1, imm)
def lb(rd, rs1, imm):             return enc_i(0x03, rd, 0, rs1, imm)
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
def fsd(rs2, rs1, imm):           return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (3 << 12) | ((imm & 0x1f) << 7) | 0x27
def fadd_d(rd, rs1, rs2):         return (1 << 25) | (rs2 << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x53
def fsw(rs2, rs1, imm):           return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x27
def fmadd_d(rd, rs1, rs2, rs3):    return (rs3 << 27) | (1 << 25) | (rs2 << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x43
def fmv_d_x(rd, rs1):             return (0x79 << 25) | (0 << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x53

# vector: the encodings the bring-up cases (mk_brskip, mk_brent) already use
def vle8(vd, rs1):                return (1 << 25) | (rs1 << 15) | (0 << 12) | (vd << 7) | 0x07
def vse8(vs3, rs1):               return (1 << 25) | (rs1 << 15) | (0 << 12) | (vs3 << 7) | 0x27
def vadd_vi(vd, vs2, imm):        return (1 << 25) | (vs2 << 20) | ((imm & 0x1f) << 15) | (3 << 12) | (vd << 7) | 0x57

FENCE_IORW = 0x0ff0000f
x0, t0, t1, t3 = 0, 5, 6, 28
a0, a1, a2 = 10, 11, 12
a3, a4, a5 = 13, 14, 15


def li(p, rd, val):
    hi = ((val + 0x800) >> 12) & 0xfffff
    lo = val - (hi << 12)
    p.append(lui(rd, hi))
    p.append(addi(rd, rd, lo))


def fp_program(mode):
    """The Step 2df sequences."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))
    li(p, a0, 0x2400)
    li(p, a2, 0x3000)
    li(p, t1, 0x3ff00000)            # 1.0 at 0x2400
    emit(sw(t1, a0, 4))
    li(p, t1, 0)
    emit(sw(t1, a0, 0))
    li(p, t1, 0x40000000)            # 2.0 at 0x2408
    emit(sw(t1, a0, 0xc))
    li(p, t1, 0)                     # and the low half has to be cleared
    emit(sw(t1, a0, 8))
    li(p, t1, 0x40600000)            # 3.5f at 0x2430
    emit(sw(t1, a0, 0x30))
    li(p, t1, 0)
    emit(sw(t1, a0, 0x34))
    emit(FENCE_IORW)
    if mode == "flwfsw":
        emit(flw(3, a0, 0x30))
        emit(fsd(3, a0, 0x10))
    elif mode == "fmvdx":
        li(p, t1, 0x12345678)
        emit(fmv_d_x(4, t1))
        emit(fsd(4, a0, 0x10))
    elif mode == "fadd":
        emit(fld(0, a0, 0))
        emit(fadd_d(2, 0, 0))
        emit(fsd(2, a0, 0x10))
    elif mode == "f0case":
        emit(fld(0, a0, 0))
        emit(fsd(0, a0, 0x10))
    elif mode == "fmadd":
        emit(fld(0, a0, 0))          # 1.0
        emit(fld(1, a0, 8))          # 2.0
        emit(fmadd_d(2, 0, 1, 0))    # 1.0 * 2.0 + 1.0 = 3.0
        emit(fsd(2, a0, 0x10))
    elif mode == "fmadd2":
        li(p, t1, 0xdeadbeef)        # make the target words distinguishable
        emit(sw(t1, a0, 0x10))
        li(p, t1, 0xcafebabe)
        emit(sw(t1, a0, 0x14))
        emit(FENCE_IORW)
        emit(fld(0, a0, 0))
        emit(fld(1, a0, 8))
        emit(fmadd_d(2, 0, 1, 0))
        emit(fsd(2, a0, 0x10))
    elif mode == "fsw32":
        emit(flw(3, a0, 0x30))       # 3.5f
        emit(fsw(3, a0, 0x10))       # a 32-bit store, nothing above it
    elif mode == "twowrites":
        emit(fld(0, a0, 0))
        emit(fld(0, a0, 8))
        emit(fsd(0, a0, 0x10))
    else:
        raise SystemExit("unknown FP mode %s" % mode)
    emit(lw(t3, a0, 0x14))
    emit(sw(t3, a2, 0))
    emit(lw(t3, a0, 0x10))
    emit(sw(t3, a2, 4))
    emit(jal(x0, 0))
    return p


def skeleton(kind):
    """Step 2dg: can an exception be observed at all?"""
    p = []
    emit = p.append
    if kind in ("trapok", "fsonly", "rmbad", "zerobad"):
        li(p, t0, 0x6200)            # FS=3
    else:
        li(p, t0, 0x200)             # VS=Initial, FS=Off
    emit(0x3002a073)
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))
    li(p, a0, 0x2400)
    li(p, a2, 0x3000)
    li(p, t1, 0x3ff00000)
    emit(sw(t1, a0, 4))
    li(p, t1, 0)
    emit(sw(t1, a0, 0))
    emit(FENCE_IORW)
    mtvec_slot = len(p)
    p.extend([0, 0, 0])              # lui / addi / csrw mtvec, patched below
    if kind == "fstap":
        emit(fld(0, a0, 0))          # must trap: FS == 0
        emit(fadd_d(2, 0, 0))
        emit(fsd(2, a0, 0x10))
    elif kind == "fsonly":
        emit(fld(0, a0, 0))          # legal
        emit(fadd_d(2, 0, 0))
        emit(fsd(2, a0, 0x10))
    elif kind == "rmbad":
        emit((1 << 25) | (5 << 12) | (2 << 7) | 0x53)   # fadd.d with rm=101
    elif kind == "trapok":
        emit(0xfff022f3)             # csrr t0, 0xfff: an unimplemented CSR
    elif kind == "zerobad":
        emit(0x00000000)             # certainly illegal
    elif kind == "fsoffint":
        emit(addi(t3, x0, 0x123))    # integer work only, FS stays Off
        emit(sw(t3, a2, 4))
    skip_slot = len(p)
    emit(0)                          # jal x0 -> past the handler
    handler = len(p)
    emit(0x342022f3)                 # csrr t0, mcause
    emit(sw(t0, a2, 0))
    emit(0x341022f3)                 # csrr t0, mepc
    emit(sw(t0, a2, 4))
    emit(jal(x0, 0))
    notrap = len(p)
    li(p, t3, 0xbad0)
    emit(sw(t3, a2, 0))
    emit(lw(t3, a0, 0x14))
    emit(sw(t3, a2, 4))
    emit(jal(x0, 0))
    p[mtvec_slot] = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = 0x30529073   # csrw mtvec, t3
    p[skip_slot] = jal(x0, (notrap - skip_slot) * 4)
    return p


def mixstep(kind):
    """Step 2dh: one vector or float step at a time, 0xbad marker in 0x3000.

    A kind ending in "200" writes only VS=Initial into mstatus and leaves FS
    alone, so the same vector traffic can be compared with and without the
    FS=3 write in front of it.
    """
    p = []
    emit = p.append
    li(p, t0, 0x200 if kind.endswith("200") else 0x6200)
    emit(0x3002a073)
    li(p, a0, 0x2400)
    li(p, a2, 0x3000)
    li(p, t1, 0x15151515)            # 0x2400..0x2407
    emit(sw(t1, a0, 0))
    emit(sw(t1, a0, 4))
    kind = kind.replace("200", "")
    if kind != "mixf":
        emit(addi(t0, x0, 16))
        emit(vsetvli(x0, t0, vt(0, 0)))   # e8, m1
    li(p, a3, 0x2408)
    emit(FENCE_IORW)
    if kind == "mixv":               # the vector store has to reach memory
        emit(vle8(8, a0))
        emit(vse8(8, a3))
        emit(FENCE_IORW)
        emit(lb(t3, a3, 0))
        emit(sw(t3, a2, 4))          # expect 15
    elif kind == "mixl":             # the vector load has to reach the vreg
        emit(vle8(8, a0))
        emit(vadd_vi(8, 8, 1))
        emit(vse8(8, a3))
        emit(FENCE_IORW)
        emit(lb(t3, a3, 0))
        emit(sw(t3, a2, 4))          # expect 16
    elif kind == "mixf":             # the float pair in this program shape
        emit(fld(0, a0, 0))
        emit(fsd(0, a0, 0x10))
        emit(lw(t3, a0, 0x14))
        emit(sw(t3, a2, 4))          # expect 15151515
    li(p, t3, 0xbad)
    emit(sw(t3, a2, 0))
    emit(jal(x0, 0))
    return p


def mixbase(alu=False, hi_src=1, hi_dst=2):
    """The bring-up case's exact shape: vle8 then vse8, at chosen regions."""
    p = []
    emit = p.append
    emit(addi(t0, x0, 0x200))        # VS=Initial
    emit(0x3002a073)
    emit(lui(a0, hi_src))            # 0x1000 source by default
    emit(lui(a1, hi_dst))            # 0x2000 destination by default
    emit(lui(a2, 3))                 # 0x3000 signature
    for i, base in enumerate([0x01, 0x05, 0x09, 0x0d]):
        li(p, t0, base | ((base + 1) << 8) | ((base + 2) << 16) | ((base + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))
    emit(vle8(8, a0))
    if alu:
        emit(vadd_vi(8, 8, 1))
    emit(vse8(8, a1))
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 4))              # the copied word
    li(p, t3, 0xbad)
    emit(sw(t3, a2, 0))
    emit(jal(x0, 0))
    return p


def mix2400():
    """The same vle8/vse8 copy, but inside the 0x2400 region the FP cases use."""
    p = []
    emit = p.append
    emit(addi(t0, x0, 0x200))
    emit(0x3002a073)
    li(p, a0, 0x2400)
    li(p, a1, 0x2408)
    li(p, a2, 0x3000)
    for i, base in enumerate([0x01, 0x05, 0x09, 0x0d]):
        li(p, t0, base | ((base + 1) << 8) | ((base + 2) << 16) | ((base + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))
    emit(vle8(8, a0))
    emit(vse8(8, a1))
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 4))              # expect 0x04030201
    li(p, t3, 0xbad)
    emit(sw(t3, a2, 0))
    emit(jal(x0, 0))
    return p


def mix():
    """vse8 -> fld -> fsd -> vle8 -> vse8 in one program."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    li(p, a0, 0x2400)
    li(p, a2, 0x3000)
    li(p, t1, 0x15151515)
    emit(sw(t1, a0, 0))
    emit(sw(t1, a0, 4))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))
    li(p, a3, 0x2408)                # the vector store's target
    li(p, a4, 0x2418)                # the scalar store's target read back
    li(p, a5, 0x2420)                # where the second vector store lands
    emit(FENCE_IORW)
    emit(vle8(8, a0))
    emit(vse8(8, a3))                # 0x2408 = 15151515_15151515
    emit(FENCE_IORW)
    emit(fld(0, a3, 0))              # the scalar float load reads the vector store
    emit(fsd(0, a4, 0))              # and writes it on as a double
    emit(lw(t3, a4, 4))
    emit(sw(t3, a2, 0))              # 0x3000 = 15151515
    emit(vle8(9, a4))                # the vector load reads the scalar store
    emit(vse8(9, a5))
    emit(FENCE_IORW)
    emit(lw(t3, a5, 0))
    emit(sw(t3, a2, 4))              # 0x3004 = 15151515
    emit(jal(x0, 0))
    return p


FP_MODES = ("flwfsw", "fmvdx", "fadd", "f0case", "twowrites", "fmadd", "fmadd2", "fsw32")
TRAP_MODES = ("fstap", "fsonly", "trapok", "rmbad", "fsoffint", "zerobad")
MIX_MODES = ("mixv", "mixl", "mixf", "mixv200", "mixl200")

mode = sys.argv[2]
if mode in FP_MODES:
    words = fp_program(mode)
elif mode in TRAP_MODES:
    words = skeleton(mode)
elif mode in MIX_MODES:
    words = mixstep(mode)
elif mode in ("mixbase", "mixbasealu"):
    words = mixbase(alu=(mode == "mixbasealu"))
elif mode == "mixbase24":
    words = mixbase(hi_src=2, hi_dst=2)   # both sides at 0x2000
elif mode == "mix2400":
    words = mix2400()
elif mode == "mix":
    words = mix()
else:
    raise SystemExit("unknown mode %s" % mode)
out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n")
print("wrote %s: %d words mode=%s" % (out, len(words), mode))
