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

twofsd (Step 2ds) is the family's pressure case: four fmv.d.x make all four
store operands final before the first FSD issues, the four fsd's then leave
dispatch back-to-back, and every stored word is read back and checked; the
signature carries the first store's words in the family positions, the
accumulated mismatch at 0x3008 (0) and the stores checked at 0x300C (4).

ldpress (Step 2du) is the F5 pressure case: two independent fadd.d chains
interleaved with eight independent FLDs (adjacent DC hits), so the FLD
responses and the VPU's registered writebacks land in the same window and
the presenter at aq_fp_ld_wb_arb has to steer around the rbus, not through
it.  Every stored word is verified; the signature carries f8's final (8.0)
in the family positions, the mismatch at 0x3008 (0) and the words checked
at 0x300C (16), and the expectation is mode-independent.

The trap skeleton (Steps 2dg, corrected in 2di) points mtvec at a handler that
records mcause/mepc/mtval in 0x3000/0x3004/0x3008 and returns with mepc+4 and
mret; the preamble leaves 0xbad0 in 0x3000, the mstatus readback in 0x3004 and
the mtvec readback in 0x3008, so "trapped" and "did not trap" stay distinct,
and 0x300C carries a 0x7ac0 end marker that a hung program never writes.  The
ecall kind is the positive control.  Kinds: fstap, fsonly, trapok, rmbad,
fsoffint, zerobad, ecall, and 2dw's segtrap -- an nf=001 unit-stride segment
load, the fork's decoder trap, with its own encoding as mtval.

segwhole (Step 2dw) is segtrap's contrast: the same nf=001 on the
whole-register form (lumop 01000) stays legal, loads two registers from
thirty-two seeded bytes (VLEN=128) and stores both back, so the trap's
f_whole_r exemption shows as executed data, not just decode legality.

The M1 five (Step 2e0, the 2dy six-row acceptance's case rows; row four,
whole at vill, stays with the decd bench):

  wholest8r  vs8r.v at e32: eight registers store 128 B at EEW=8 (row 1)
  wholee64ld vl2re8.v at e64: two registers read 32 B at EEW=8 (row 2)
  wholev0    vl1re8.v at vl=0: 16 B, vtype consulted nowhere (row 3)
  wholevstld vl2re8.v at vstart=16 (csrw 0x008): v9 only, v8 keeps (row 5)
  wholevstst vs2r.v at vstart=32: EVL reached, no memory write (row 6)

The M2 four (Step 2e1, the mixed-EEW unit-stride acceptance; the unit
forms size their memory elements at the instruction's EEW, not vtype's
SEW, and vl/vstart stay cp0's element counts):

  eewld8   vle8.v at e32, vl=4: 4 B packed low, pre-fill beyond kept
  eewst8   vse8.v at e32, vl=4: 4 B written, the seed beyond kept
  eewld64  vle64.v at e8, vl=4: 32 B across v8/v9 (EMUL m8)
  eewvst   vle8.v at e32, vstart=1: elements 1..3 = memory bytes +1..+3

The M3 modes (Step 2e2, the element walk: mask / strided / index; each
non-unit or masked form walks one element per memory access at its own
address, mask bits from v0, stride from x[rs2] or offsets from vs2):

  maskld   vle32.v at e32 vl=4 v0.t: mask 1001, elements 0,3 load, 1,2 keep
  maskst   vse32.v at e32 vl=4 v0.t: mask 0101, elements 0,2 store, 1,3 keep
  maskm    vlm.v/vsm.v move ceil(vl/8)=2 bytes; a masked vle8.v uses bits 0,2,15
  strld    vlse32.v at e32, stride 8, base 0x2404: elements 0,1,2 from words 1,3,5
  strst    vsse32.v at e32, stride 8, base 0x2444: gaps keep aa
  strneg   vlse32.v with stride -8: elements walk words 7,5,3,1
  strvst   vlse32.v at vstart=1: element 0 kept, elements 1..3 from base+8,+16,+24
  strmask  masked vlse32.v: active 0,2 load from stride positions 0 and 16
  str64x   vlse64.v at e32: EMUL m2, the four elements span v8/v9
  idxld8   vluxei8.v at SEW=e32 (index EEW=8): indices [0,8,4,12] gather words 0,2,1,3
  idxld16  vluxei16.v at SEW=e32 (index EEW=16): same gather
  idxldo   vloxei8.v (ordered, mop 11): same gather as idxld8
  idxst8   vsuxei8.v at SEW=e32: permuted target words
  idxmask  masked vluxei8.v: active 0,2 read indices 0,4; masked slots skip vs2
  idxvst   vluxei8.v at vstart=1: prestart element kept, index[1..3] load words 2,1,3
  idxld64  vluxei64.v at SEW=e32: index EMUL m2 spans v10/v11, gathers the same words as idxld8

The M4/P0 family (Step 2e3): eight vector precise-exception/restart rows
(faultldfirst, faultstr, faultstrst, faultmask, faultidx, faultrestart, fofld,
foffirst -- the last four fault-only-first: partial completion reduces vl and
does not trap, a first-element fault traps) and five scalar FP response-safety
rows (fpstfault, fpfsdfull, fpldflush, fpldtrap, fpsquash).  The details and
the trap-handler convention are in the block comment above M4_MODES.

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
def xor_(rd, rs1, rs2):           return (rs2 << 20) | (rs1 << 15) | (4 << 12) | (rd << 7) | 0x33
def or_(rd, rs1, rs2):            return (rs2 << 20) | (rs1 << 15) | (6 << 12) | (rd << 7) | 0x33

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


def twofsd():
    """Step 2ds: four FSDs back-to-back, every stored word checked.

    The four store operands are all final before the first FSD issues
    (fmv.d.x from constants), so the four stores leave dispatch at the
    issue rate -- the pressure case for the LSU store-data path.  Each
    stored word is read back with an integer load, straight through the
    STB, and xored against its expectation; the mismatch bits accumulate
    in a1.  The signature is self-describing: 0x3000/0x3004 carry the
    first store's words in the family positions, 0x3008 the accumulated
    mismatch (0 = every word matched) and 0x300C the number of stores
    checked, so a wrong word, a lost store or a skipped check all show.
    """
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # the family's VS-dirtying vsetvli
    li(p, a0, 0x2400)
    li(p, a2, 0x3000)
    emit(addi(a1, x0, 0))            # the mismatch accumulator
    for fr, c in ((3, 0x11111110), (4, 0x22222220),
                  (5, 0x33333330), (6, 0x44444440)):
        li(p, t1, c)
        emit(fmv_d_x(fr, t1))
    for i, fr in enumerate((3, 4, 5, 6)):
        emit(fsd(fr, a0, 0x10 + 8 * i))   # nothing between the four stores
    for i, c in enumerate((0x11111110, 0x22222220,
                           0x33333330, 0x44444440)):
        emit(lw(t3, a0, 0x10 + 8 * i))    # the stored constant
        li(p, t1, c)
        emit(xor_(t3, t3, t1))
        emit(or_(a1, a1, t3))
        emit(lw(t3, a0, 0x14 + 8 * i))    # the word above it: zero
        emit(or_(a1, a1, t3))
    emit(lw(t3, a0, 0x14))           # the family tail: the first store
    emit(sw(t3, a2, 0))
    emit(lw(t3, a0, 0x10))
    emit(sw(t3, a2, 4))
    emit(sw(a1, a2, 8))              # accumulated mismatches
    li(p, t3, 4)
    emit(sw(t3, a2, 12))             # stores checked
    emit(jal(x0, 0))
    return p


def ldpress():
    """Step 2du: FLD responses against VPU writebacks, the F5 arbiter's case.

    Two independent fadd.d chains (f8 seeded from 1.0, f9 from 2.0, three
    adds each, exact powers of two) interleave with eight independent FLDs
    -- the two chain seeds plus six adjacent DC-resident doubles at
    0x2450..0x2478 -- so the load responses and the VPU's registered
    writebacks land in the same window and the FLD-response presenter
    (aq_fp_ld_wb_arb) has to steer around the rbus, not through it.  Every
    stored word is read back and xored into the mismatch accumulator,
    twofsd-style: 0x3000/0x3004 carry f8's final (8.0) in the family
    positions, 0x3008 the accumulated mismatch (0) and 0x300C the words
    checked (16).  The expectation is mode-independent: the legacy path
    and the presenter must agree.
    """
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # the family's VS-dirtying vsetvli
    li(p, a0, 0x2400)
    li(p, a2, 0x3000)
    emit(addi(a1, x0, 0))            # the mismatch accumulator
    li(p, t1, 0x3ff00000)            # 1.0 at 0x2400
    emit(sw(t1, a0, 4))
    li(p, t1, 0)
    emit(sw(t1, a0, 0))
    li(p, t1, 0x40000000)            # 2.0 at 0x2408
    emit(sw(t1, a0, 0xc))
    li(p, t1, 0)
    emit(sw(t1, a0, 8))
    for i in range(6):               # six adjacent doubles at 0x2450..
        li(p, t1, 0x2d2d0000 + i)
        emit(sw(t1, a0, 0x50 + 8 * i))
        li(p, t1, 0x3ff00000)
        emit(sw(t1, a0, 0x54 + 8 * i))
    emit(FENCE_IORW)
    # the pressure body: the loads stream out back-to-back (adjacent hits)
    # and both chains' writebacks land inside the load-response burst
    emit(fld(8, a0, 0))              # chain A seed: 1.0
    emit(fld(9, a0, 8))              # chain B seed: 2.0
    emit(fld(1, a0, 0x50))
    emit(fadd_d(8, 8, 8))            # 2.0
    emit(fld(2, a0, 0x58))
    emit(fadd_d(9, 9, 9))            # 4.0
    emit(fld(3, a0, 0x60))
    emit(fadd_d(8, 8, 8))            # 4.0
    emit(fld(4, a0, 0x68))
    emit(fadd_d(9, 9, 9))            # 8.0
    emit(fld(5, a0, 0x70))
    emit(fadd_d(8, 8, 8))            # 8.0
    emit(fld(6, a0, 0x78))
    emit(fadd_d(9, 9, 9))            # 16.0
    # the check phase: every result stored once, then every word verified
    emit(fsd(8, a0, 0x10))           # 8.0, the family positions
    emit(fsd(9, a0, 0x80))           # 16.0
    for i in range(6):
        emit(fsd(i + 1, a0, 0x88 + 8 * i))
    for i in range(6):               # the six round-trips, both words
        emit(lw(t3, a0, 0x88 + 8 * i))
        li(p, t1, 0x2d2d0000 + i)
        emit(xor_(t3, t3, t1))
        emit(or_(a1, a1, t3))
        emit(lw(t3, a0, 0x8c + 8 * i))
        li(p, t1, 0x3ff00000)
        emit(xor_(t3, t3, t1))
        emit(or_(a1, a1, t3))
    emit(lw(t3, a0, 0x10))           # f8's final, both words
    li(p, t1, 0)
    emit(xor_(t3, t3, t1))
    emit(or_(a1, a1, t3))
    emit(lw(t3, a0, 0x14))
    li(p, t1, 0x40200000)            # 8.0
    emit(xor_(t3, t3, t1))
    emit(or_(a1, a1, t3))
    emit(lw(t3, a0, 0x80))           # f9's final, both words
    li(p, t1, 0)
    emit(xor_(t3, t3, t1))
    emit(or_(a1, a1, t3))
    emit(lw(t3, a0, 0x84))
    li(p, t1, 0x40300000)            # 16.0
    emit(xor_(t3, t3, t1))
    emit(or_(a1, a1, t3))
    emit(lw(t3, a0, 0x14))           # the family tail
    emit(sw(t3, a2, 0))
    emit(lw(t3, a0, 0x10))
    emit(sw(t3, a2, 4))
    emit(sw(a1, a2, 8))              # accumulated mismatches
    li(p, t3, 16)
    emit(sw(t3, a2, 12))             # words checked
    emit(jal(x0, 0))
    return p


def csrr(rd, csr):                 return enc_i(0x73, rd, 2, 0, csr)
def csrw(csr, rs1):                return enc_i(0x73, 0, 1, rs1, csr)
ECALL = 0x00000073
MRET  = 0x30200073
MSTATUS, MTVEC, MEPC, MCAUSE, MTVAL = 0x300, 0x305, 0x341, 0x342, 0x343

# Encoder self-test (added in the 2dj review): csrw built funct3 2 (CSRRS),
# so every skeleton "csrw" OR-ed -- the handler's mepc write computed
# mepc|(mepc+4), which is mepc+4 only while bit 2 of mepc is clear.  These
# three words are checked on every generation:
#   0x305e1073  csrrw x0, mtvec, t3   (the mtvec patch word)
#   0x34129073  csrrw x0, mepc, t0    (the handler's return-address write)
#   0x341022f3  csrrs x5, mepc, x0    (the handler's mepc read)
assert csrw(0x305, 28) == 0x305e1073
assert csrw(0x341, 5)  == 0x34129073
assert csrr(5, 0x341)  == 0x341022f3


def skeleton(kind):
    """The trap observability harness (Step 2dg, corrected in 2di).

    The signature window, all four words printed by the tb:

      0x3000  0xbad0 sentinel stored before the body; the handler overwrites
              it with mcause, so "trapped" and "did not trap" stay distinct
      0x3004  mstatus readback before the body; the handler overwrites it
              with mepc -- either way the word is checkable against the build
      0x3008  mtvec readback before the body; the handler overwrites it with
              mtval
      0x300C  0x7ac0 end marker, written on every path that completes, so a
              missing marker means the program hung rather than trapped

    The handler returns with mepc+4 and mret, so a faulting body instruction
    is skipped and the program completes; each body instruction can trap at
    most once.  The first skeleton's handler parked instead, which could not
    tell a taken trap from a hung pipeline.

    The mtvec write is built by csrw() like every other CSR instruction.  The
    2dg skeleton hand-encoded it as 0x30529073 under the comment
    "csrw mtvec, t3", but that word is csrrw x0, mtvec, t0 -- funct3 and rd
    are right, rs1 is 5 (t0), not 28 (t3) -- so mtvec received t0 (16) and
    every fault looped at pc 0x10 with the handler never entered.  That one
    wrong register field is what made 2dg conclude the harness could not
    observe exceptions at all.

    The 2dj review found the symmetric bug, one field over: csrw() built
    funct3 2 (CSRRS), so every skeleton "csrw" OR-ed.  The mstatus and mtvec
    writes only ever set bits (and mtvec resets to 0), so they worked by
    luck -- 2di's no-trap readbacks 0x7f00/0x1f00 are old|value, not the
    written word.  The handler's mepc write computed mepc|(mepc+4), which
    equals mepc+4 only while bit 2 of mepc is clear: the single-trap kinds
    trapped at 0x68 and zero2gap at 0x70, so 2di read them as correct, but
    fstap and zerobad's second trap sat at 0x6c and 0x6c|0x70 = 0x7c sent
    the mret twelve bytes past its landing site -- onto the end-marker store
    with the stale t3, having skipped the fsd trap and the marker lui/addi.
    funct3 is 1 now; the encoder self-test pins it.
    """
    p = []
    emit = p.append
    li(p, t0, 0x6200 if kind in ("trapok", "fsonly", "rmbad", "zerobad",
                                 "zerobad1", "zero2gap", "ecall")
                       else 0x200)  # FS=3 / VS=Initial,FS=Off
    emit(csrw(MSTATUS, t0))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))
    li(p, a0, 0x2400)
    li(p, a2, 0x3000)
    emit(csrr(t0, MSTATUS))            # readback: the mstatus write must land
    emit(sw(t0, a2, 4))
    li(p, t1, 0x3ff00000)
    emit(sw(t1, a0, 4))
    li(p, t1, 0)
    emit(sw(t1, a0, 0))
    emit(FENCE_IORW)
    mtvec_slot = len(p)
    p.extend([0, 0, 0])                # lui / addi / csrw mtvec, patched below
    emit(csrr(t0, MTVEC))              # readback: mtvec must name the handler
    emit(sw(t0, a2, 8))
    li(p, t1, 0xbad0)
    emit(sw(t1, a2, 0))                # sentinel: "did not trap" until proven
    if kind == "fstap":
        emit(fld(0, a0, 0))            # must trap: FS == 0
        emit(fadd_d(2, 0, 0))
        emit(fsd(2, a0, 0x10))
    elif kind == "fsonly":
        emit(fld(0, a0, 0))            # legal
        emit(fadd_d(2, 0, 0))
        emit(fsd(2, a0, 0x10))
    elif kind == "rmbad":
        emit((1 << 25) | (5 << 12) | (2 << 7) | 0x53)   # fadd.d with rm=101
    elif kind == "trapok":
        emit(csrr(t0, 0xfff))          # an unimplemented CSR
    elif kind == "zerobad":
        emit(0x00000000)               # certainly illegal
        emit(0x00000000)               # twice: the slot is consumed whether
                                        # the core decodes it as one 32-bit or
                                        # two 16-bit illegal instructions
    elif kind == "fsoffint":
        emit(addi(t3, x0, 0x123))      # integer work only, FS stays Off
    elif kind == "ecall":
        emit(ECALL)                    # positive control: no decode legality
                                        # involved, mcause must be 11 and the
                                        # end marker proves mret returned
    elif kind == "zerobad1":
        emit(0x00000000)               # single all-zero illegal, the control
                                        # for zerobad's second trap
    elif kind == "zero2gap":
        emit(0x00000000)               # illegal
        emit(addi(x0, x0, 0))          # a legal word at the mret landing site
        emit(0x00000000)               # illegal again, one instruction later
    elif kind == "fldbad":
        emit(fld(0, a0, 0))            # FS=Off: does a load alone trap?
    elif kind == "fsdbad":
        emit(fsd(2, a0, 0x10))         # FS=Off: does a store alone trap?
    elif kind == "segtrap":
        emit(vle8(8, a0) | (1 << 29))  # 2dw: nf=001 unit-stride segment load,
                                        # the fork's decoder trap; mtval must
                                        # carry this very encoding
    li(p, t3, 0x7ac0)
    emit(sw(t3, a2, 12))               # end marker on every completing path
    emit(jal(x0, 0))                   # park
    handler = len(p)
    emit(csrr(t0, MCAUSE))             # the handler: record, then return
    emit(sw(t0, a2, 0))
    emit(csrr(t0, MEPC))
    emit(sw(t0, a2, 4))
    emit(csrr(t0, MTVAL))
    emit(sw(t0, a2, 8))
    emit(csrr(t0, MEPC))
    emit(addi(t0, t0, 4))
    emit(csrw(MEPC, t0))
    emit(MRET)
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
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


def segwhole():
    """2dw: the whole-register contrast to segtrap.  The same nf=001 on the
    whole-register form (lumop 01000) stays legal -- the fork's trap exempts
    f_whole_r -- and executes: two registers load thirty-two seeded bytes
    (VLEN=128, 16 bytes each) and are stored back and checked, so a datapath
    that ignored nf fails the v9 words and a trap would never reach the
    marker."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    li(p, a0, 0x2400)
    li(p, a1, 0x2420)                # v8 stored back here (16 bytes)
    li(p, a2, 0x3000)
    for i, base in enumerate([0x01, 0x05, 0x09, 0x0d,       # bytes 0x01..0x20,
                              0x11, 0x15, 0x19, 0x1d]):     # two registers' worth
        li(p, t0, base | ((base + 1) << 8) | ((base + 2) << 16) | ((base + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1
    li(p, a3, 0x2430)                # v9 stored back here (after v8's 16)
    emit(FENCE_IORW)
    emit(vle8(8, a0) | (1 << 29) | (8 << 20))  # whole-register, nf=001: v8,v9
    emit(vse8(8, a1))                # the first register back
    emit(vse8(9, a3))                # the second: proves nf was honored
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 4))              # 0x3004 = 04030201 (v8)
    emit(lw(t3, a3, 0))
    emit(sw(t3, a2, 8))              # 0x3008 = 14131211 (v9 low)
    emit(lw(t3, a3, 4))
    emit(sw(t3, a2, 12))             # 0x300C = 18171615 (v9 high)
    li(p, t3, 0xbad)
    emit(sw(t3, a2, 0))              # the marker: no trap, program complete
    emit(jal(x0, 0))
    return p


def segwholest():
    """2dx: segwhole's store-side mirror.  The whole-register store
    (sumop 01000, the same nf=001 re-decode) walks vs2r.v v8: two
    registers store thirty-two seeded bytes (VLEN=128, 16 bytes each) and
    the target is read back, so a datapath that ignored nf fails the v9
    words.  The fill stays with the plain unit-stride vle8 -- segwhole
    pins the whole load, this pins the whole store."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    li(p, a0, 0x2440)
    li(p, a1, 0x2460)                # vs2r's target (32 bytes)
    li(p, a2, 0x3000)
    for i, base in enumerate([0x21, 0x25, 0x29, 0x2d,       # bytes 0x21..0x40,
                              0x31, 0x35, 0x39, 0x3d]):     # two registers' worth
        li(p, t0, base | ((base + 1) << 8) | ((base + 2) << 16) | ((base + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1
    li(p, a3, 0x2450)                # v9's source (after v8's 16)
    emit(FENCE_IORW)
    emit(vle8(8, a0))                # v8 = 21..30
    emit(vle8(9, a3))                # v9 = 31..40
    emit(vse8(8, a1) | (1 << 29) | (8 << 20))  # whole-register store, nf=001: v8,v9
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 4))              # 0x3004 = 24232221 (v8)
    emit(lw(t3, a1, 16))
    emit(sw(t3, a2, 8))              # 0x3008 = 34333231 (v9 low)
    emit(lw(t3, a1, 20))
    emit(sw(t3, a2, 12))             # 0x300C = 38373635 (v9 high)
    li(p, t3, 0xbad)
    emit(sw(t3, a2, 0))              # the marker: no trap, program complete
    emit(jal(x0, 0))
    return p


def wholest8r():
    """2e0: the M1 row 1 -- vs8r.v at e32.  The Linux context-save shape:
    eight registers (nf=111) store 128 B at EEW=8 while vtype says e32;
    the 2dx pins rejected it (the store lock plus the EEW!=SEW trap).
    The fill is eight plain e8 loads at e8 -- known-good, decoupled from
    the row -- carrying 128 distinct bytes, and three scalar words of the
    target (offsets 0/60/124) read back: a partial store leaves zeros."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    li(p, a0, 0x2400)
    li(p, a1, 0x2500)                # vs8r's target (128 bytes)
    li(p, a2, 0x3000)
    for i in range(32):              # bytes 0x01..0x80 at the source
        b = 4 * i + 1
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16: the fill's vtype
    li(p, a5, 0x2400)                # a moving base: one register per load
    for r in range(8, 16):
        emit(vle8(r, a5))
        emit(addi(a5, a5, 16))
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))  # e32, m1: the row's vtype
    emit(FENCE_IORW)
    emit(vse8(8, a1) | (7 << 29) | (8 << 20))  # vs8r.v: nf=111, sumop 01000
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 4))              # 0x3004 = 04030201 (v8)
    emit(lw(t3, a1, 60))
    emit(sw(t3, a2, 8))              # 0x3008 = 403f3e3d (v11's last word)
    emit(lw(t3, a1, 124))
    emit(sw(t3, a2, 12))             # 0x300C = 807f7e7d (v15's last word)
    li(p, t3, 0xbad)
    emit(sw(t3, a2, 0))              # the marker: no trap, program complete
    emit(jal(x0, 0))
    return p


def wholee64ld():
    """2e0: the M1 row 2 -- vl2re8.v at e64.  Two registers (nf=001)
    read 32 B at EEW=8 while vtype says e64; the 2dx pins rejected it
    (EEW!=SEW).  The readback is the plain e8 stores, known-good at e8:
    v8's and v9's words prove the 32 B."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    li(p, a0, 0x2400)
    li(p, a1, 0x2420)                # v8 stored back here (16 bytes)
    li(p, a2, 0x3000)
    li(p, a3, 0x2430)                # v9 stored back here
    for i in range(8):               # bytes 0x41..0x60 at the source
        b = 4 * i + 0x41
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    emit(addi(t0, x0, 2))
    emit(vsetvli(x0, t0, vt(3, 0)))  # e64, m1: the row's vtype
    emit(FENCE_IORW)
    emit(vle8(8, a0) | (1 << 29) | (8 << 20))  # vl2re8.v: nf=001, lumop 01000
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1: the readback's vtype
    emit(FENCE_IORW)
    emit(vse8(8, a1))                # v8 = 41..50
    emit(vse8(9, a3))                # v9 = 51..60
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 4))              # 0x3004 = 44434241
    emit(lw(t3, a3, 0))
    emit(sw(t3, a2, 8))              # 0x3008 = 54535251
    emit(lw(t3, a3, 4))
    emit(sw(t3, a2, 12))             # 0x300C = 58575655
    li(p, t3, 0xbad)
    emit(sw(t3, a2, 0))              # the marker: no trap, program complete
    emit(jal(x0, 0))
    return p


def wholev0():
    """2e0: the M1 row 3 -- vl1re8.v at vl=0.  The whole form consults no
    vtype, so cp0's vl=0 must not shrink the 16 B walk -- green on the
    2dx pins, pinned here so it stays green through M1's deletions."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    li(p, a0, 0x2400)
    li(p, a1, 0x2420)                # v8 stored back here (16 bytes)
    li(p, a2, 0x3000)
    for i in range(4):               # bytes 0x61..0x70 at the source
        b = 4 * i + 0x61
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    emit(addi(t0, x0, 0))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=0: the row's vtype
    emit(FENCE_IORW)
    emit(vle8(8, a0) | (8 << 20))    # vl1re8.v: nf=000, lumop 01000
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16: the readback's vtype
    emit(FENCE_IORW)
    emit(vse8(8, a1))                # v8 = 61..70
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 4))              # 0x3004 = 64636261
    emit(lw(t3, a1, 4))
    emit(sw(t3, a2, 8))              # 0x3008 = 68676665
    emit(lw(t3, a1, 12))
    emit(sw(t3, a2, 12))             # 0x300C = 706f6e6d
    li(p, t3, 0xbad)
    emit(sw(t3, a2, 0))              # the marker: no trap, program complete
    emit(jal(x0, 0))
    return p


def wholevstld():
    """2e0: the M1 row 5 -- vl2re8.v at vstart=16.  The whole walk honors
    vtype's vstart: elements 16..31 load, so only v9 changes and v8 keeps
    its pre-fill; the 2dx pins forced vstart to 0 and overwrote both.
    The vstart comes from the CSR (csrw 0x008) -- the only architectural
    write path, first exercised here."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    li(p, a0, 0x2400)
    li(p, a1, 0x2420)                # v8 stored back here (16 bytes)
    li(p, a2, 0x3000)
    li(p, a3, 0x2430)                # v9 stored back here
    li(p, a4, 0x2440)                # the whole load's source (32 bytes)
    for i in range(4):               # bytes 0x71..0x80: v8's pre-fill
        b = 4 * i + 0x71
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    for i in range(8):               # bytes 0x81..0xa0: the source
        b = 4 * i + 0x81
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a4, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16
    emit(FENCE_IORW)
    emit(vle8(8, a0))                # v8 = 71..80: the pre-fill
    emit(addi(t0, x0, 16))
    emit(csrw(0x008, t0))            # vstart = 16
    emit(FENCE_IORW)
    emit(vle8(8, a4) | (1 << 29) | (8 << 20))  # vl2re8.v: elements 16..31
    emit(csrw(0x008, x0))            # vstart = 0
    emit(FENCE_IORW)
    emit(vse8(8, a1))                # v8 keeps 71..80: the row's claim
    emit(vse8(9, a3))                # v9 = 91..a0
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 4))              # 0x3004 = 74737271 (v8 kept)
    emit(lw(t3, a3, 0))
    emit(sw(t3, a2, 8))              # 0x3008 = 94939291
    emit(lw(t3, a3, 4))
    emit(sw(t3, a2, 12))             # 0x300C = 98979695
    li(p, t3, 0xbad)
    emit(sw(t3, a2, 0))              # the marker: no trap, program complete
    emit(jal(x0, 0))
    return p


def wholevstst():
    """2e0: the M1 row 6 -- vs2r.v at vstart=32.  EVL is 32 elements, so
    vstart = EVL stores nothing and the target keeps its scalar seed; the
    2dx pins forced vstart to 0 and wrote the full 32 B.  The readback
    words are the seed's, and a full write shows as the registers'
    bytes."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    li(p, a0, 0x2400)                # v8/v9's fill source (32 bytes)
    li(p, a1, 0x2420)                # vs2r's target (32 bytes), pre-seeded
    li(p, a2, 0x3000)
    li(p, a5, 0x2410)                # v9's source
    for i in range(8):               # bytes 0x41..0x60: the registers' fill
        b = 4 * i + 0x41
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    for i in range(8):               # bytes 0xb1..0xd0: the target's seed
        b = 4 * i + 0xb1
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a1, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16
    emit(FENCE_IORW)
    emit(vle8(8, a0))                # v8 = 41..50
    emit(vle8(9, a5))                # v9 = 51..60
    emit(addi(t0, x0, 32))
    emit(csrw(0x008, t0))            # vstart = 32 = EVL
    emit(FENCE_IORW)
    emit(vse8(8, a1) | (1 << 29) | (8 << 20))  # vs2r.v: no element stores
    emit(csrw(0x008, x0))            # vstart = 0
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 4))              # 0x3004 = b4b3b2b1 (the seed kept)
    emit(lw(t3, a1, 28))
    emit(sw(t3, a2, 8))              # 0x3008 = d0cfcecd
    emit(lw(t3, a1, 16))
    emit(sw(t3, a2, 12))             # 0x300C = c4c3c2c1 (a1+16, the seed kept)
    li(p, t3, 0xbad)
    emit(sw(t3, a2, 0))              # the marker: no trap, program complete
    emit(jal(x0, 0))
    return p


def vle8_m(vd, rs1, vm=1):        return (vm << 25) | (rs1 << 15) | (0 << 12) | (vd << 7) | 0x07
def vle32_m(vd, rs1, vm=1):       return (vm << 25) | (rs1 << 15) | (6 << 12) | (vd << 7) | 0x07
def vse32_m(vs3, rs1, vm=1):      return (vm << 25) | (rs1 << 15) | (6 << 12) | (vs3 << 7) | 0x27
def vlm(vd, rs1):                 return (1 << 25) | (11 << 20) | (rs1 << 15) | (0 << 12) | (vd << 7) | 0x07
def vsm(vs3, rs1):                return (1 << 25) | (11 << 20) | (rs1 << 15) | (0 << 12) | (vs3 << 7) | 0x27
# M3 (2e2): strided (mop 10) and indexed (mop 01/11) encoders.
def vlse32(vd, rs1, rs2, vm=1):   return (vm << 25) | (2 << 26) | (rs2 << 20) | (rs1 << 15) | (6 << 12) | (vd << 7) | 0x07
def vsse32(vs3, rs1, rs2, vm=1):  return (vm << 25) | (2 << 26) | (rs2 << 20) | (rs1 << 15) | (6 << 12) | (vs3 << 7) | 0x27
def vlse64(vd, rs1, rs2, vm=1):   return (vm << 25) | (2 << 26) | (rs2 << 20) | (rs1 << 15) | (7 << 12) | (vd << 7) | 0x07
def vluxei8(vd, rs1, vs2, vm=1):  return (vm << 25) | (1 << 26) | (vs2 << 20) | (rs1 << 15) | (0 << 12) | (vd << 7) | 0x07
def vloxei8(vd, rs1, vs2, vm=1):  return (vm << 25) | (3 << 26) | (vs2 << 20) | (rs1 << 15) | (0 << 12) | (vd << 7) | 0x07
def vluxei16(vd, rs1, vs2, vm=1): return (vm << 25) | (1 << 26) | (vs2 << 20) | (rs1 << 15) | (5 << 12) | (vd << 7) | 0x07
def vluxei64(vd, rs1, vs2, vm=1): return (vm << 25) | (1 << 26) | (vs2 << 20) | (rs1 << 15) | (7 << 12) | (vd << 7) | 0x07
def vsuxei8(vs3, rs1, vs2, vm=1): return (vm << 25) | (1 << 26) | (vs2 << 20) | (rs1 << 15) | (0 << 12) | (vs3 << 7) | 0x27
def vsuxei16(vs3, rs1, vs2, vm=1):return (vm << 25) | (1 << 26) | (vs2 << 20) | (rs1 << 15) | (5 << 12) | (vs3 << 7) | 0x27
def vle16(vd, rs1):               return (1 << 25) | (rs1 << 15) | (5 << 12) | (vd << 7) | 0x07
def vle64(vd, rs1):               return (1 << 25) | (rs1 << 15) | (7 << 12) | (vd << 7) | 0x07
def vse64(vs3, rs1):              return (1 << 25) | (rs1 << 15) | (7 << 12) | (vs3 << 7) | 0x27


def eewld8():
    """2e1: the M2 row 1 -- vle8.v at e32, vl=4 reads 4 B, not 16.  The
    unit-stride forms size their memory elements at the instruction's EEW,
    not vtype's SEW: four byte-elements land packed in v8's low lanes and
    the pre-fill beyond them is untouched.  The pre-M2 machine walked vl
    32-bit slots (16 B), so its bytes 4..7 would be the source's 25..28
    where the correct machine keeps the pre-fill's 15..18."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    li(p, a0, 0x2400)                # the load's source (16 bytes)
    li(p, a4, 0x2410)                # v8's pre-fill source
    li(p, a1, 0x2440)                # the readback destination
    li(p, a2, 0x3000)
    for i in range(4):               # bytes 0x21..0x30: the load's source
        b = 4 * i + 0x21
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    for i in range(4):               # bytes 0x11..0x20: v8's pre-fill
        b = 4 * i + 0x11
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a4, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16: the fill's vtype
    emit(FENCE_IORW)
    emit(vle8(8, a4))                # v8 = 11..20: the pre-fill
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))  # e32, m1, vl=4: the row's vtype
    emit(FENCE_IORW)
    emit(vle8(8, a0))                # vle8.v at e32: elements 0..3, 4 bytes
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16: the readback's vtype
    emit(FENCE_IORW)
    emit(vse8(8, a1))                # v8, all sixteen bytes
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 4))              # 0x3004 = 24232221 (the four loaded bytes)
    emit(lw(t3, a1, 4))
    emit(sw(t3, a2, 8))              # 0x3008 = 18171615 (pre-fill kept, not 25..28)
    emit(lw(t3, a1, 8))
    emit(sw(t3, a2, 12))             # 0x300C = 1c1b1a19 (pre-fill kept)
    li(p, t3, 0xbad)
    emit(sw(t3, a2, 0))              # the marker: no trap, program complete
    emit(jal(x0, 0))
    return p


def eewst8():
    """2e1: the M2 row 2 -- vse8.v at e32, vl=4 writes 4 B, not 16.  The
    target beyond the four byte-elements keeps its scalar seed; the pre-M2
    machine wrote sixteen bytes (four 32-bit slots' worth of lanes)."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    li(p, a0, 0x2400)                # v8's fill source
    li(p, a1, 0x2440)                # the store's target (16 bytes), pre-seeded
    li(p, a2, 0x3000)
    for i in range(4):               # bytes 0x21..0x30: the registers' fill
        b = 4 * i + 0x21
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    li(p, t0, 0xaaaaaaaa)
    for i in range(4):               # the target's seed: sixteen aa bytes
        emit(sw(t0, a1, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16: the fill's vtype
    emit(FENCE_IORW)
    emit(vle8(8, a0))                # v8 = 21..30
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))  # e32, m1, vl=4: the row's vtype
    emit(FENCE_IORW)
    emit(vse8(8, a1))                # vse8.v at e32: elements 0..3, 4 bytes
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 4))              # 0x3004 = 24232221 (the four stored bytes)
    emit(lw(t3, a1, 4))
    emit(sw(t3, a2, 8))              # 0x3008 = aaaaaaaa (the seed kept)
    emit(lw(t3, a1, 8))
    emit(sw(t3, a2, 12))             # 0x300C = aaaaaaaa (the seed kept)
    li(p, t3, 0xbad)
    emit(sw(t3, a2, 0))              # the marker: no trap, program complete
    emit(jal(x0, 0))
    return p


def eewld64():
    """2e1: the M2 row 3 -- vle64.v at e8, vl=4 reads 32 B across v8 and
    v9.  EMUL = m1 x 64/8 = m8, so the four doublewords are the unit-stride
    counterpart of vl2re8.v's crossing; the pre-M2 machine sized the
    elements at e8 and moved four bytes into v8's low lanes."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    li(p, a0, 0x2400)                # the load's source (32 bytes)
    li(p, a1, 0x2440)                # v8 stored back here
    li(p, a2, 0x3000)
    li(p, a3, 0x2450)                # v9 stored back here
    for i in range(8):               # bytes 0x21..0x40: the load's source
        b = 4 * i + 0x21
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=4: the row's vtype
    emit(FENCE_IORW)
    emit(vle64(8, a0))               # vle64.v at e8: 4 x 8 B across v8,v9
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16: the readback's vtype
    emit(FENCE_IORW)
    emit(vse8(8, a1))                # v8 = 21..30
    emit(vse8(9, a3))                # v9 = 31..40
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 4))              # 0x3004 = 24232221 (v8 low)
    emit(lw(t3, a1, 12))
    emit(sw(t3, a2, 8))              # 0x3008 = 302f2e2d (v8 high)
    emit(lw(t3, a3, 0))
    emit(sw(t3, a2, 12))             # 0x300C = 34333231 (v9 low)
    li(p, t3, 0xbad)
    emit(sw(t3, a2, 0))              # the marker: no trap, program complete
    emit(jal(x0, 0))
    return p


def eewvst():
    """2e1: the M2 row 4 -- vle8.v at e32 with vstart=1: the element
    alignment.  Elements 1..3 load from memory bytes base+1..base+3 --
    the EEW-scaled address -- into RF bytes 1..3; only RF byte 0 (the
    pre-start element) keeps its pre-fill, so the first word is
    24232211, not 24232221.  The pre-M2 machine placed element i at
    memory byte 4i and RF byte 4i (SEW-scaled): its bytes 1..3 keep the
    pre-fill and the loaded data lands at bytes 4..12."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    li(p, a0, 0x2400)                # the load's source
    li(p, a4, 0x2410)                # v8's pre-fill source
    li(p, a1, 0x2440)                # the readback destination
    li(p, a2, 0x3000)
    for i in range(4):               # bytes 0x21..0x30: the load's source
        b = 4 * i + 0x21
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    for i in range(4):               # bytes 0x11..0x20: v8's pre-fill
        b = 4 * i + 0x11
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a4, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16: the fill's vtype
    emit(FENCE_IORW)
    emit(vle8(8, a4))                # v8 = 11..20: the pre-fill
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))  # e32, m1, vl=4: the row's vtype
    emit(addi(t0, x0, 1))
    emit(csrw(0x008, t0))            # vstart = 1
    emit(FENCE_IORW)
    emit(vle8(8, a0))                # elements 1..3 = memory bytes +1..+3
    emit(csrw(0x008, x0))            # vstart = 0
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16: the readback's vtype
    emit(FENCE_IORW)
    emit(vse8(8, a1))
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 4))              # 0x3004 = 24232211 (byte 0 kept, 1..3 loaded)
    emit(lw(t3, a1, 4))
    emit(sw(t3, a2, 8))              # 0x3008 = 18171615 (pre-fill kept)
    emit(lw(t3, a1, 8))
    emit(sw(t3, a2, 12))             # 0x300C = 1c1b1a19 (pre-fill kept)
    li(p, t3, 0xbad)
    emit(sw(t3, a2, 0))              # the marker: no trap, program complete
    emit(jal(x0, 0))
    return p


def maskld():
    """2e2: the M3 row 1 -- masked unit-stride load.  vle32.v at e32, vl=4
    with v0.t and mask bits 1001: elements 0 and 3 load from base+0/+12,
    elements 1 and 2 are masked off and keep v8's 0xaa pre-fill.  The pre-M3
    machine ignored vm and loaded all four elements."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(0x3002a073)
    li(p, a0, 0x2400)                # source: 16 bytes 0x21..0x30
    li(p, a4, 0x2460)                # pre-fill: 16 bytes 0xaa
    li(p, a1, 0x2450)                # mask source (byte 0 = 0x09: bits 0,3)
    li(p, a2, 0x2470)                # readback destination
    li(p, a3, 0x3000)
    for i in range(4):               # bytes 0x21..0x30 at the source
        b = 4 * i + 0x21
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    li(p, t0, 0xaaaaaaaa)
    for i in range(4):               # the pre-fill
        emit(sw(t0, a4, 4 * i))
    li(p, t0, 0x00000009)
    emit(sw(t0, a1, 0))              # mask byte 0 = 0x09
    li(p, t0, 0)
    for i in range(1, 4):
        emit(sw(t0, a1, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16
    emit(FENCE_IORW)
    emit(vle8(8, a4))                # v8 = aa pre-fill
    emit(vle8(0, a1))                # v0 mask bytes: 09 00 00 ...
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))  # e32, m1, vl=4
    emit(FENCE_IORW)
    emit(vle32_m(8, a0, vm=0))       # vle32.v v8,(a0),v0.t
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16: readback
    emit(FENCE_IORW)
    emit(vse8(8, a2))                # v8 bytes -> a2
    emit(FENCE_IORW)
    emit(lw(t3, a2, 0))
    emit(sw(t3, a3, 4))              # 0x3004 = 24232221 (element 0 loaded)
    emit(lw(t3, a2, 4))
    emit(sw(t3, a3, 8))              # 0x3008 = aaaaaaaa (element 1 masked off)
    emit(lw(t3, a2, 12))
    emit(sw(t3, a3, 12))             # 0x300C = 302f2e2d (element 3 loaded)
    li(p, t3, 0xbad)
    emit(sw(t3, a3, 0))
    emit(jal(x0, 0))
    return p


def maskst():
    """2e2: the M3 row 2 -- masked unit-stride store.  vse32.v at e32, vl=4
    with v0.t and mask bits 0101: elements 0 and 2 store into base+0/+8,
    words 1 and 3 keep the target's aa seed.  Pre-M3 ignored vm."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    li(p, a0, 0x2400)                # v8's fill source (bytes 0x21..0x30)
    li(p, a1, 0x2440)                # store target, pre-seeded aa (16 bytes)
    li(p, a4, 0x2460)                # mask source (byte 0 = 0x05: bits 0,2)
    li(p, a3, 0x3000)
    for i in range(4):
        b = 4 * i + 0x21
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    li(p, t0, 0xaaaaaaaa)
    for i in range(4):
        emit(sw(t0, a1, 4 * i))
    li(p, t0, 0x00000005)
    emit(sw(t0, a4, 0))
    li(p, t0, 0)
    for i in range(1, 4):
        emit(sw(t0, a4, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16
    emit(FENCE_IORW)
    emit(vle8(8, a0))                # v8 = 21..30
    emit(vle8(0, a4))                # v0 mask bytes: 05 00 00 ...
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))  # e32, m1, vl=4
    emit(FENCE_IORW)
    emit(vse32_m(8, a1, vm=0))       # vse32.v v8,(a1),v0.t
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a3, 4))              # 0x3004 = 24232221 (element 0 stored)
    emit(lw(t3, a1, 4))
    emit(sw(t3, a3, 8))              # 0x3008 = aaaaaaaa (element 1 masked off)
    emit(lw(t3, a1, 8))
    emit(sw(t3, a3, 12))             # 0x300C = 2c2b2a29 (element 2 stored)
    li(p, t3, 0xbad)
    emit(sw(t3, a3, 0))
    emit(jal(x0, 0))
    return p


def maskm():
    """2e2: the M3 row 3 -- mask-register load/store and a mask across the
    two-byte v0 window.  vlm.v/vsm.v at e8/m1 vl=16 move ceil(16/8)=2 bytes
    of v0; the loaded mask bytes 05 80 select elements 0,2,15 of a masked
    vle8.v (bit 15 sits in v0's second byte)."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    li(p, a0, 0x2400)                # mask source: bytes 05 80 00 ...
    li(p, a1, 0x2410)                # vsm target, pre-seeded aa
    li(p, a2, 0x2420)                # masked vle8 source: 0x21..0x30
    li(p, a3, 0x2430)                # v8 pre-fill: aa
    li(p, a4, 0x2440)                # v8 readback destination
    li(p, a5, 0x3000)
    li(p, t0, 0x00008005)
    emit(sw(t0, a0, 0))              # mask bytes 05 80
    li(p, t0, 0)
    for i in range(1, 4):
        emit(sw(t0, a0, 4 * i))
    li(p, t0, 0xaaaaaaaa)
    for i in range(4):
        emit(sw(t0, a1, 4 * i))      # vsm target seed
        emit(sw(t0, a3, 4 * i))      # v8 pre-fill
    for i in range(4):               # the masked load's source
        b = 4 * i + 0x21
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a2, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16
    emit(FENCE_IORW)
    emit(vlm(0, a0))                 # v0 bytes 0..1 = 05 80 (2 bytes)
    emit(vle8(8, a3))                # v8 = aa pre-fill
    emit(vsm(0, a1))                 # two bytes of v0 -> a1
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a5, 4))              # 0x3004 = aaaa8005 (bytes 05 80, rest seed)
    emit(vle8_m(8, a2, vm=0))        # mask: elements 0, 2, 15 active
    emit(FENCE_IORW)
    emit(vse8(8, a4))                # v8 back to memory
    emit(FENCE_IORW)
    emit(lw(t3, a4, 0))
    emit(sw(t3, a5, 8))              # 0x3008 = aa23aa21 (bytes 0 and 2)
    emit(lw(t3, a4, 12))
    emit(sw(t3, a5, 12))             # 0x300C = 30aaaaaa (byte 15 = bit 15)
    li(p, t3, 0xbad)
    emit(sw(t3, a5, 0))
    emit(jal(x0, 0))
    return p


M3_W = [0x11223344, 0x55667788, 0x99aabbcc, 0xddeeff00,
        0x12345678, 0x9abcdef0, 0x0badcafe, 0xdeadbeef]


def _m3_words(p, addr_reg, words):
    """Store 32-bit words at the address register (advances no registers)."""
    for i, v in enumerate(words):
        li(p, t0, v)
        p.append(sw(t0, addr_reg, 4 * i))


def strld():
    """2e2: the M3 row 4 -- vlse32.v at e32, vl=4, stride 8, base 0x2404
    (4-byte aligned: every element address has bit 2 set).  Elements come
    from base+0,8,16,24 = words 1,3,5,7 of the data block."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    li(p, a4, 0x2400)                # data block (8 words)
    li(p, a0, 0x2404)                # element base
    li(p, a2, 0x2440)                # readback destination
    li(p, a3, 0x3000)
    _m3_words(p, a4, M3_W)
    li(p, t0, 0x55555555)
    for i in range(4):
        emit(sw(t0, a2, 4 * i))
    li(p, t1, 8)                     # stride = 8
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))  # e32, m1, vl=4
    emit(FENCE_IORW)
    emit(vlse32(8, a0, t1))          # vlse32.v v8,(a0),t1
    emit(FENCE_IORW)
    emit(vse32_m(8, a2, vm=1))
    emit(FENCE_IORW)
    emit(lw(t3, a2, 0))
    emit(sw(t3, a3, 4))              # 0x3004 = 55667788
    emit(lw(t3, a2, 4))
    emit(sw(t3, a3, 8))              # 0x3008 = ddeeff00
    emit(lw(t3, a2, 8))
    emit(sw(t3, a3, 12))             # 0x300C = 9abcdef0
    li(p, t3, 0xbad)
    emit(sw(t3, a3, 0))
    emit(jal(x0, 0))
    return p


def strst():
    """2e2: the M3 row 5 -- vsse32.v at e32, vl=4, stride 8, target base
    0x2444 (bit 2 set).  Stores elements at 0x2444+8i; the gaps keep aa."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    li(p, a0, 0x2408)                # v8 fill bytes 0x21..0x30
    li(p, a4, 0x2440)                # target seed (8 words aa)
    li(p, a1, 0x2444)                # store base
    li(p, a2, 0x3000)
    for i in range(4):
        b = 4 * i + 0x21
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    li(p, t0, 0xaaaaaaaa)
    for i in range(8):
        emit(sw(t0, a4, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16
    emit(FENCE_IORW)
    emit(vle8(8, a0))                # v8 = 21..30
    li(p, t1, 8)                     # stride = 8
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))  # e32, m1, vl=4
    emit(FENCE_IORW)
    emit(vsse32(8, a1, t1))          # vsse32.v v8,(a1),t1
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 4))              # 0x3004 = 24232221 (element 0)
    emit(lw(t3, a1, 4))
    emit(sw(t3, a2, 8))              # 0x3008 = aaaaaaaa (gap kept)
    emit(lw(t3, a1, 8))
    emit(sw(t3, a2, 12))             # 0x300C = 28272625 (element 1 at +8)
    li(p, t3, 0xbad)
    emit(sw(t3, a2, 0))
    emit(jal(x0, 0))
    return p


def strneg():
    """2e2: the M3 row 6 -- vlse32.v with a negative stride (-8), base
    0x241c: elements walk backwards through words 7,5,3,1."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    li(p, a4, 0x2400)
    li(p, a0, 0x241c)                # element base at word 7
    li(p, a2, 0x2440)
    li(p, a3, 0x3000)
    _m3_words(p, a4, M3_W)
    li(p, t0, 0x55555555)
    for i in range(4):
        emit(sw(t0, a2, 4 * i))
    li(p, t1, 0xfffffff8)            # stride = -8 (sign-extended on RV64)
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))
    emit(FENCE_IORW)
    emit(vlse32(8, a0, t1))
    emit(FENCE_IORW)
    emit(vse32_m(8, a2, vm=1))
    emit(FENCE_IORW)
    emit(lw(t3, a2, 0))
    emit(sw(t3, a3, 4))              # 0x3004 = deadbeef
    emit(lw(t3, a2, 4))
    emit(sw(t3, a3, 8))              # 0x3008 = 9abcdef0
    emit(lw(t3, a2, 8))
    emit(sw(t3, a3, 12))             # 0x300C = ddeeff00
    li(p, t3, 0xbad)
    emit(sw(t3, a3, 0))
    emit(jal(x0, 0))
    return p


def strvst():
    """2e2: the M3 row 7 -- strided load with vstart=1: element 0 keeps its
    aa pre-fill, elements 1..3 load from base+8,+16,+24 (vstart is an element
    skip, and the strided start offset is vstart*stride)."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    li(p, a4, 0x2400)
    li(p, a0, 0x2404)
    li(p, a3, 0x2480)                # v8 pre-fill aa
    li(p, a2, 0x2440)
    li(p, a5, 0x3000)
    _m3_words(p, a4, M3_W)
    li(p, t0, 0xaaaaaaaa)
    for i in range(4):
        emit(sw(t0, a3, 4 * i))
    for i in range(4):
        emit(sw(t0, a2, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16
    emit(FENCE_IORW)
    emit(vle8(8, a3))                # v8 = aa..
    li(p, t1, 8)
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))  # e32, m1, vl=4 (clears vstart)
    emit(addi(t0, x0, 1))
    emit(csrw(0x008, t0))            # vstart = 1
    emit(FENCE_IORW)
    emit(vlse32(8, a0, t1))
    emit(csrw(0x008, x0))            # vstart = 0
    emit(FENCE_IORW)
    emit(vse32_m(8, a2, vm=1))
    emit(FENCE_IORW)
    emit(lw(t3, a2, 0))
    emit(sw(t3, a5, 4))              # 0x3004 = aaaaaaaa (element 0 kept)
    emit(lw(t3, a2, 4))
    emit(sw(t3, a5, 8))              # 0x3008 = ddeeff00 (element 1)
    emit(lw(t3, a2, 8))
    emit(sw(t3, a5, 12))             # 0x300C = 9abcdef0 (element 2)
    li(p, t3, 0xbad)
    emit(sw(t3, a5, 0))
    emit(jal(x0, 0))
    return p


def _idx_setup(p, idx_words):
    """Common indexed setup registers: a4=data block 0x2400, a3=indices
    0x2460, a2=readback 0x2440, a5=signature 0x3000."""
    li(p, a4, 0x2400)
    li(p, a3, 0x2460)
    li(p, a2, 0x2440)
    li(p, a5, 0x3000)
    _m3_words(p, a4, M3_W)
    li(p, t0, 0x55555555)
    for i in range(4):
        p.append(sw(t0, a2, 4 * i))
    for i in range(4):
        li(p, t0, idx_words[i] if i < len(idx_words) else 0)
        p.append(sw(t0, a3, 4 * i))


def idxld8():
    """2e2: the M3 row 8 -- vluxei8.v at SEW=e32 (data EEW=SEW=32, index
    EEW=8: the instruction's width sizes vs2, vtype sizes the data).  Index
    bytes [0,8,4,12] gather words 0,2,1,3 in element order."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    _idx_setup(p, [0x0c040800])
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16: load v10 indices
    emit(FENCE_IORW)
    emit(vle8(10, a3))               # v10 bytes 0..3 = 00 08 04 0c
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))  # e32, m1, vl=4: data SEW=32
    emit(FENCE_IORW)
    emit(vluxei8(8, a4, 10))         # vluxei8.v v8,(a4),v10
    emit(FENCE_IORW)
    emit(vse32_m(8, a2, vm=1))
    emit(FENCE_IORW)
    emit(lw(t3, a2, 0))
    emit(sw(t3, a5, 4))              # 0x3004 = 11223344
    emit(lw(t3, a2, 4))
    emit(sw(t3, a5, 8))              # 0x3008 = 99aabbcc
    emit(lw(t3, a2, 8))
    emit(sw(t3, a5, 12))             # 0x300C = 55667788
    li(p, t3, 0xbad)
    emit(sw(t3, a5, 0))
    emit(jal(x0, 0))
    return p


def idxld16():
    """2e2: the M3 row 9 -- vluxei16.v at SEW=e32 (index EEW=16).  Index
    u16s [0,8,4,12] sit in v10's low two words; same gather as idxld8."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    _idx_setup(p, [0x00080000, 0x000c0004])
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))
    emit(FENCE_IORW)
    emit(vle8(10, a3))
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))
    emit(FENCE_IORW)
    emit(vluxei16(8, a4, 10))
    emit(FENCE_IORW)
    emit(vse32_m(8, a2, vm=1))
    emit(FENCE_IORW)
    emit(lw(t3, a2, 0))
    emit(sw(t3, a5, 4))
    emit(lw(t3, a2, 4))
    emit(sw(t3, a5, 8))
    emit(lw(t3, a2, 8))
    emit(sw(t3, a5, 12))
    li(p, t3, 0xbad)
    emit(sw(t3, a5, 0))
    emit(jal(x0, 0))
    return p


def idxst8():
    """2e2: the M3 row 10 -- vsuxei8.v at SEW=e32, index bytes [0,8,4,12]:
    element 0->+0, 1->+8, 2->+4, 3->+12; the target words land permuted."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    li(p, a0, 0x2480)                # v8 fill 0x21..0x30
    li(p, a3, 0x2460)                # index buffer
    li(p, a1, 0x2440)                # target
    li(p, a5, 0x3000)
    for i in range(4):
        b = 4 * i + 0x21
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a0, 4 * i))
    li(p, t0, 0xaaaaaaaa)
    for i in range(8):
        emit(sw(t0, a1, 4 * i))
    li(p, t0, 0x0c040800); emit(sw(t0, a3, 0))
    li(p, t0, 0)
    for i in range(1, 4):
        emit(sw(t0, a3, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16
    emit(FENCE_IORW)
    emit(vle8(8, a0))                # v8 fill
    emit(vle8(10, a3))               # v10 index bytes
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))  # e32, m1, vl=4
    emit(FENCE_IORW)
    emit(vsuxei8(8, a1, 10))
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a5, 4))              # 0x3004 = 24232221 (element 0 at +0)
    emit(lw(t3, a1, 4))
    emit(sw(t3, a5, 8))              # 0x3008 = 2c2b2a29 (element 2 at +4)
    emit(lw(t3, a1, 8))
    emit(sw(t3, a5, 12))             # 0x300C = 28272625 (element 1 at +8)
    li(p, t3, 0xbad)
    emit(sw(t3, a5, 0))
    emit(jal(x0, 0))
    return p


def strmask():
    """2e2: the M3 row 11 -- masked strided load: vlse32.v at e32 vl=4 with
    v0.t, mask bits 0101 (elements 0,2 active), stride 8 from base 0x2400.
    Element 0 -> word 0, element 2 -> word 4 (+16); 1,3 keep the aa pre-fill
    -- the strided offset must keep stepping across masked-off slots."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    li(p, a4, 0x2400)                # data block
    li(p, a1, 0x2400)                # element base
    li(p, a3, 0x2480)                # mask source: byte 0 = 0x05
    li(p, a5, 0x2460)                # v8 pre-fill aa
    li(p, a2, 0x2440)                # readback
    li(p, a0, 0x3000)
    _m3_words(p, a4, M3_W)
    li(p, t0, 0x00000005); emit(sw(t0, a3, 0))
    li(p, t0, 0)
    for i in range(1, 4):
        emit(sw(t0, a3, 4 * i))
    li(p, t0, 0xaaaaaaaa)
    for i in range(4):
        emit(sw(t0, a5, 4 * i))
        emit(sw(t0, a2, 4 * i))
    li(p, t1, 8)
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16
    emit(FENCE_IORW)
    emit(vle8(8, a5))                # v8 = aa pre-fill
    emit(vle8(0, a3))                # v0 mask = 05 ...
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))  # e32, m1, vl=4
    emit(FENCE_IORW)
    emit(vlse32(8, a1, t1, vm=0))    # masked strided load
    emit(FENCE_IORW)
    emit(vse32_m(8, a2, vm=1))
    emit(FENCE_IORW)
    emit(lw(t3, a2, 0))
    emit(sw(t3, a0, 4))              # 0x3004 = 11223344 (element 0)
    emit(lw(t3, a2, 4))
    emit(sw(t3, a0, 8))              # 0x3008 = aaaaaaaa (element 1 masked)
    emit(lw(t3, a2, 8))
    emit(sw(t3, a0, 12))             # 0x300C = 12345678 (element 2)
    li(p, t3, 0xbad)
    emit(sw(t3, a0, 0))
    emit(jal(x0, 0))
    return p


def idxmask():
    """2e2: the M3 row 12 -- masked indexed load: vluxei8.v at SEW=e32 with
    v0.t, mask bits 0101.  Active slots 0 and 2 read their vs2 index (0 and
    4) and load words 0 and 1; masked slots 1,3 keep aa and must not read
    vs2 or memory."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    li(p, a4, 0x2400)                # data block (base)
    li(p, a3, 0x2460)                # index buffer
    li(p, a5, 0x2480)                # v8 pre-fill aa
    li(p, a1, 0x24a0)                # mask source byte 0 = 0x05
    li(p, a2, 0x2440)                # readback
    li(p, a0, 0x3000)
    _m3_words(p, a4, M3_W)
    li(p, t0, 0x0c040800); emit(sw(t0, a3, 0))
    li(p, t0, 0)
    for i in range(1, 4):
        emit(sw(t0, a3, 4 * i))
    li(p, t0, 0x00000005); emit(sw(t0, a1, 0))
    li(p, t0, 0)
    for i in range(1, 4):
        emit(sw(t0, a1, 4 * i))
    li(p, t0, 0xaaaaaaaa)
    for i in range(4):
        emit(sw(t0, a5, 4 * i))
        emit(sw(t0, a2, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))
    emit(FENCE_IORW)
    emit(vle8(8, a5))                # v8 pre-fill
    emit(vle8(10, a3))               # v10 index bytes 00 08 04 0c
    emit(vle8(0, a1))                # v0 mask 05
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))  # e32, m1, vl=4
    emit(FENCE_IORW)
    emit(vluxei8(8, a4, 10, vm=0))
    emit(FENCE_IORW)
    emit(vse32_m(8, a2, vm=1))
    emit(FENCE_IORW)
    emit(lw(t3, a2, 0))
    emit(sw(t3, a0, 4))              # 0x3004 = 11223344 (element 0)
    emit(lw(t3, a2, 4))
    emit(sw(t3, a0, 8))              # 0x3008 = aaaaaaaa (element 1 masked)
    emit(lw(t3, a2, 8))
    emit(sw(t3, a0, 12))             # 0x300C = 55667788 (element 2)
    li(p, t3, 0xbad)
    emit(sw(t3, a0, 0))
    emit(jal(x0, 0))
    return p


def idxldo():
    """2e2: the M3 row 13 -- ordered indexed load vloxei8.v (mop 11): same
    gather as idxld8 (mop 01); ordered/unordered share the element walk."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    _idx_setup(p, [0x0c040800])
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))
    emit(FENCE_IORW)
    emit(vle8(10, a3))
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))
    emit(FENCE_IORW)
    emit(vloxei8(8, a4, 10))
    emit(FENCE_IORW)
    emit(vse32_m(8, a2, vm=1))
    emit(FENCE_IORW)
    emit(lw(t3, a2, 0))
    emit(sw(t3, a5, 4))
    emit(lw(t3, a2, 4))
    emit(sw(t3, a5, 8))
    emit(lw(t3, a2, 8))
    emit(sw(t3, a5, 12))
    li(p, t3, 0xbad)
    emit(sw(t3, a5, 0))
    emit(jal(x0, 0))
    return p


def idxvst():
    """2e2: the M3 row 14 -- indexed load with vstart=1: element 0 (prestart)
    keeps the aa pre-fill; elements 1..3 take index[1..3] (8,4,12) and load
    words 2,1,3.  The per-element index supply starts at ele = vstart."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    li(p, a4, 0x2400)
    li(p, a3, 0x2460)
    li(p, a5, 0x2480)                # v8 pre-fill aa
    li(p, a2, 0x2440)
    li(p, a0, 0x3000)
    _m3_words(p, a4, M3_W)
    li(p, t0, 0x0c040800); emit(sw(t0, a3, 0))
    li(p, t0, 0)
    for i in range(1, 4):
        emit(sw(t0, a3, 4 * i))
    li(p, t0, 0xaaaaaaaa)
    for i in range(4):
        emit(sw(t0, a5, 4 * i))
        emit(sw(t0, a2, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))
    emit(FENCE_IORW)
    emit(vle8(8, a5))
    emit(vle8(10, a3))
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))  # clears vstart
    emit(addi(t0, x0, 1))
    emit(csrw(0x008, t0))            # vstart = 1
    emit(FENCE_IORW)
    emit(vluxei8(8, a4, 10))
    emit(csrw(0x008, x0))
    emit(FENCE_IORW)
    emit(vse32_m(8, a2, vm=1))
    emit(FENCE_IORW)
    emit(lw(t3, a2, 0))
    emit(sw(t3, a0, 4))              # 0x3004 = aaaaaaaa (prestart kept)
    emit(lw(t3, a2, 4))
    emit(sw(t3, a0, 8))              # 0x3008 = 99aabbcc (index 8)
    emit(lw(t3, a2, 8))
    emit(sw(t3, a0, 12))             # 0x300C = 55667788 (index 4)
    li(p, t3, 0xbad)
    emit(sw(t3, a0, 0))
    emit(jal(x0, 0))
    return p


def idxld64():
    """2e2: the M3 row 16 -- vluxei64.v at SEW=e32: index EEW=64 gives the
    index operand EMUL=m2, so the u64 indices [0,8,4,12] span v10/v11 and
    the index supply crosses a register boundary (elements 2,3 sit in v11).
    Same gather as idxld8."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    li(p, a0, 0x2400)                # data block / gather base
    li(p, a3, 0x2460)                # index lo (indices 0,1)
    li(p, a4, 0x2470)                # index hi (indices 2,3)
    li(p, a1, 0x2440)                # readback
    li(p, a5, 0x3000)
    _m3_words(p, a0, M3_W)
    li(p, t0, 0x55555555)
    for i in range(4):
        emit(sw(t0, a1, 4 * i))
    idxw = [0, 0, 8, 0, 4, 0, 12, 0]
    for i in range(4):
        li(p, t0, idxw[i]); emit(sw(t0, a3, 4 * i))
        li(p, t0, idxw[4 + i]); emit(sw(t0, a4, 4 * i))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))
    emit(FENCE_IORW)
    emit(vle8(10, a3))               # v10 = idx0(idx 0), idx1(idx 8)
    emit(vle8(11, a4))               # v11 = idx2(idx 4), idx3(idx 12)
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))  # e32, m1, vl=4
    emit(FENCE_IORW)
    emit(vluxei64(8, a0, 10))        # vs2 group v10/v11
    emit(FENCE_IORW)
    emit(vse32_m(8, a1, vm=1))
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0))
    emit(sw(t3, a5, 4))
    emit(lw(t3, a1, 4))
    emit(sw(t3, a5, 8))
    emit(lw(t3, a1, 8))
    emit(sw(t3, a5, 12))
    li(p, t3, 0xbad)
    emit(sw(t3, a5, 0))
    emit(jal(x0, 0))
    return p


def str64x():
    """2e2: the M3 row 15 -- vlse64.v at SEW=e32: data EEW=64 gives EMUL=m2,
    so the four strided elements span v8 and v9 (like wholee64ld).  Stride 8
    from base 0x2400 reads the 32 contiguous bytes at 0x2400..0x241f."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    li(p, a4, 0x2400)                # 32 source bytes 0x01..0x20
    li(p, a2, 0x2440)
    li(p, a3, 0x2450)
    li(p, a5, 0x3000)
    for i in range(8):
        b = 4 * i + 0x01
        li(p, t0, b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24))
        emit(sw(t0, a4, 4 * i))
    li(p, t1, 8)
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))  # e32, m1, vl=4
    emit(FENCE_IORW)
    emit(vlse64(8, a4, t1))          # vlse64.v v8,(a4),t1
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))  # e8, m1, vl=16: readback
    emit(FENCE_IORW)
    emit(vse8(8, a2))                # v8 = 0x01..0x10
    emit(vse8(9, a3))                # v9 = 0x11..0x20
    emit(FENCE_IORW)
    emit(lw(t3, a2, 0))
    emit(sw(t3, a5, 4))              # 0x3004 = 04030201
    emit(lw(t3, a2, 12))
    emit(sw(t3, a5, 8))              # 0x3008 = 100f0e0d
    emit(lw(t3, a3, 0))
    emit(sw(t3, a5, 12))             # 0x300C = 14131211
    li(p, t3, 0xbad)
    emit(sw(t3, a5, 0))
    emit(jal(x0, 0))
    return p

# ============================================================================
# M4 (2e3): precise exception / restart / FOF, and P0 FP response safety rows.
#
# The M4 family ports the directed probes to the committed generator:
#   faultldfirst  vector load, first element denied -> cause 5, mtval 0x8000,
#                 vstart 0; handler records and skips the instruction
#   faultstr      strided load stride 0x400 reaches denied 0x8000 at element 3
#   faultstrst    strided store stride 0x400 reaches denied 0x8000 at element 3
#   faultmask     masked unit-stride load, active elements 0..2 across 0x7ff8;
#                 element 2 at 0x8000 faults, vstart 2
#   faultidx      indexed load: indices [0,4,8,4] from 0x7ff8; element 2
#                 at 0x8000 faults, vstart 2
#   faultrestart  strided load stride 1, element 1 at 0x7401 misaligned
#                 (cause 4, mtval 0x7401, vstart 1); handler fixes base to
#                 0x7403 and mrets to the same PC; restart resumes at element 1
#                 (0x7404), vstart clears, both words are loaded
#   fofld         fault-only-first load from 0x7ff8: elements 0,1 load,
#                 element 2 faults -> vl becomes 2, no trap, vstart 0
#   foffirst      fault-only-first load from denied 0x8000: element 0 faults,
#                 trap cause 5 mtval 0x8000 vstart 0
#
# The P0 family:
#   fpstfault     scalar FSD to denied 0x8000 traps cause 7 mtval 0x8000;
#                 handler skips it and the following legal FSD executes/verifies
#   fpfsdfull     eight back-to-back FSDs, every word checked; the adapter's
#                 four slots fill and the full backpressure holds dispatch
#   fpldflush     scalar FLD then CSR write (CSR-write flush) then dependent
#                 FSD: the older committed FLD response still lands in FPR
#   fpldtrap      older scalar FLD then ECALL trap, response pending during
#                 FLUSH_WAIT: the FLD result still lands in FPR
#   fpsquash      older FLD, then a page-faulting FSD, then a younger FLD;
#                 handler skips both (mepc+8): older FLD lands, younger
#                 squashed FLD must not overwrite its marker
#
# Trap-window convention: the handler records the trap fields into the
# signature and the body writes a completion marker to 0x2000 (the low byte
# printed by R2B dst 2000 is 0xc0; the handler's cause byte is 0x07 in the
# squash row).  The runner compares the R2B sig and dst lines together.
# ============================================================================

VSTART = 0x008
VLADDR = 0xc20
PMPCFG0, PMPADDR0 = 0x3a0, 0x3b0


def _m4_pmp_deny(p, addr):
    li(p, t0, ((addr >> 12) & 0xfffff) << 10)
    p.append(csrw(PMPADDR0, t0))
    li(p, t0, 0x98)                  # L=1, NAPOT, no RWX
    p.append(csrw(PMPCFG0, t0))


def _m4_preamble(p, deny=True):
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(csrw(MSTATUS, t0))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))
    li(p, a2, 0x3000)
    li(p, a0, 0x7400)                # allowed page
    li(p, a1, 0x8000)                # denied page
    mtvec_slot = len(p)
    p.extend([0, 0, 0])
    if deny:
        _m4_pmp_deny(p, 0x8000)
    return emit, mtvec_slot


def _m4_seed(p, addr_reg, base_idx=0):
    for i, w in enumerate([0x11111111, 0x22222222, 0x33333333,
                           0x44444444, 0x55555555, 0x66666666,
                           0x77777777, 0x88888888]):
        li(p, t0, w)
        p.append(sw(t0, addr_reg, 4 * (base_idx + i)))


def _m4_marker(p, addr_word=0x2010):
    li(p, a5, addr_word)
    li(p, t0, 0x7ac0)
    p.append(sw(t0, a5, 0))


def _m4_handler(p, mtvec_slot, skip=4):
    emit = p.append
    handler = len(p)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, a2, 0))
    emit(csrr(t0, MEPC));   emit(sw(t0, a2, 4))
    emit(csrr(t0, MTVAL));  emit(sw(t0, a2, 8))
    emit(csrr(t0, VSTART)); emit(sw(t0, a2, 12))
    emit(csrr(t0, MEPC));   emit(addi(t0, t0, skip)); emit(csrw(MEPC, t0))
    emit(MRET); emit(jal(x0, 0))
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)


def vle32ff(vd, rs1, vm=1):
    return (vm << 25) | (0x10 << 20) | (rs1 << 15) | (6 << 12) | (vd << 7) | 0x07


def m4_probe(mode):
    p = []
    emit, mtvec_slot = _m4_preamble(p)
    _m4_seed(p, a0)
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))   # e32, m1, vl=4
    if mode == "faultldfirst":
        emit(vle32_m(8, a1, vm=1))
    elif mode == "faultstr":
        li(p, t1, 0x400)
        emit(vlse32(8, a0, t1))
    elif mode == "faultstrst":
        li(p, t1, 0x400)
        emit(vsse32(8, a0, t1))
    elif mode == "faultmask":
        li(p, a3, 0x7ff8)
        li(p, a4, 0x7440)
        li(p, t0, 0x11111111); emit(sw(t0, a3, 0))
        li(p, t0, 0x22222222); emit(sw(t0, a3, 4))
        li(p, t0, 0x00000007); emit(sw(t0, a4, 0))  # bits 0,1,2
        emit(addi(t0, x0, 16)); emit(vsetvli(x0, t0, vt(0, 0)))
        emit(vle8_m(0, a4, vm=1))
        emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))
        emit(vle32_m(8, a3, vm=0))
    elif mode == "faultidx":
        li(p, a3, 0x7ff8)
        li(p, a4, 0x7440)
        li(p, t0, 0x11111111); emit(sw(t0, a3, 0))
        li(p, t0, 0x22222222); emit(sw(t0, a3, 4))
        li(p, t0, 0x04080400); emit(sw(t0, a4, 0))  # bytes 00 04 08 04
        emit(addi(t0, x0, 16)); emit(vsetvli(x0, t0, vt(0, 0)))
        emit(vle8(10, a4))
        emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))
        emit(vluxei8(8, a3, 10))
    elif mode == "foffirst":
        li(p, a3, 0x8000)
        emit(vle32ff(8, a3))
    else:
        raise SystemExit("bad m4_probe mode %s" % mode)
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    _m4_handler(p, mtvec_slot, skip=4)
    return p


def faultrestart():
    p = []
    emit, mtvec_slot = _m4_preamble(p)
    li(p, a3, 0x7440)
    li(p, a4, 0x7420)
    li(p, t0, 0x12345678); emit(sw(t0, a0, 0))
    li(p, t0, 0x9abcdef0); emit(sw(t0, a0, 4))
    li(p, t1, 1)                      # stride = 1
    emit(addi(t0, x0, 2))
    emit(vsetvli(x0, t0, vt(2, 0)))   # e32, vl=2
    emit(FENCE_IORW)
    emit(vlse32(8, a0, t1))           # element 1 at 0x7401 misaligned
    emit(FENCE_IORW)
    emit(vse32_m(8, a3, vm=1))        # after restart: stores elements 0,1
    emit(FENCE_IORW)
    emit(lw(t0, a3, 0)); emit(sw(t0, a2, 0))    # loaded word 0
    emit(lw(t0, a3, 4)); emit(sw(t0, a2, 4))    # loaded word 1
    emit(csrr(t0, VSTART)); emit(sw(t0, a2, 8)) # vstart cleared
    li(p, t0, 0x7ac0); emit(sw(t0, a2, 12))
    emit(jal(x0, 0))
    handler = len(p)
    # Record trap summary low bytes into dst 2010 line: cause, mtval,
    # vstart, handler marker.  Fix the base register and mret to the same PC.
    li(p, a4, 0x2010)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, a4, 0))
    emit(csrr(t0, MTVAL));  emit(sw(t0, a4, 4))
    emit(csrr(t0, VSTART)); emit(sw(t0, a4, 8))
    li(p, t0, 0x7ac0); emit(sw(t0, a4, 12))
    li(p, t0, 0x7403); emit(addi(a0, t0, 0))
    emit(MRET)
    emit(jal(x0, 0))
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def fofld():
    p = []
    emit, mtvec_slot = _m4_preamble(p)
    li(p, a3, 0x7ff8)
    li(p, a5, 0x7440)
    li(p, t0, 0x11111111); emit(sw(t0, a3, 0))
    li(p, t0, 0x22222222); emit(sw(t0, a3, 4))
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))   # e32, m1, vl=4
    emit(FENCE_IORW)
    emit(vle32ff(8, a3))              # partial: elements 0,1; vl -> 2
    emit(FENCE_IORW)
    emit(csrr(t0, VLADDR)); emit(sw(t0, a2, 0))
    emit(csrr(t0, VSTART)); emit(sw(t0, a2, 4))
    emit(vse32_m(8, a5, vm=1))        # store the two loaded elements
    emit(FENCE_IORW)
    emit(lw(t0, a5, 0)); emit(sw(t0, a2, 8))
    emit(lw(t0, a5, 4)); emit(sw(t0, a2, 12))
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    _m4_handler(p, mtvec_slot, skip=4)
    return p


def fpstfault():
    p = []
    emit, mtvec_slot = _m4_preamble(p)
    li(p, t0, 0x12345678); emit(sw(t0, a0, 0))
    li(p, t0, 0x9abcdef0); emit(sw(t0, a0, 4))
    li(p, t0, 0x11223344); emit(fmv_d_x(2, t0))
    li(p, t0, 0x55667788); emit(fmv_d_x(1, t0))
    emit(FENCE_IORW)
    emit(fsd(2, a1, 0))              # denied 0x8000 -> cause 7, mtval 0x8000
    emit(fsd(1, a0, 0))              # after handler skip: legal store
    emit(FENCE_IORW)
    emit(addi(a5, x0, 0))
    emit(lw(t0, a0, 0)); li(p, t1, 0x55667788); emit(xor_(t0, t0, t1)); emit(or_(a5, a5, t0))
    emit(lw(t0, a0, 4)); emit(or_(a5, a5, t0))
    emit(sw(a5, a2, 12))             # sig 0x300C = mismatch (expect 0)
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    handler = len(p)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, a2, 0))
    emit(csrr(t0, MTVAL));  emit(sw(t0, a2, 4))
    emit(csrr(t0, VSTART)); emit(sw(t0, a2, 8))
    emit(csrr(t0, MEPC));   emit(addi(t0, t0, 4)); emit(csrw(MEPC, t0))
    emit(MRET); emit(jal(x0, 0))
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def p0_fpfsdfull():
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(csrw(MSTATUS, t0))
    emit(addi(t0, x0, 16)); emit(vsetvli(x0, t0, vt(0, 0)))
    li(p, a0, 0x7440)
    li(p, a2, 0x3000)
    emit(addi(a1, x0, 0))
    consts = [0x10101010 + 0x10 * i for i in range(8)]
    for i, c in enumerate(consts):
        li(p, t1, c)
        emit(fmv_d_x(3 + i, t1))
    for i in range(8):
        emit(fsd(3 + i, a0, 8 * i))
    emit(FENCE_IORW)
    for i, c in enumerate(consts):
        emit(lw(t3, a0, 8 * i))
        li(p, t1, c)
        emit(xor_(t3, t3, t1))
        emit(or_(a1, a1, t3))
        emit(lw(t3, a0, 8 * i + 4))
        emit(or_(a1, a1, t3))
    emit(lw(t3, a0, 0)); emit(sw(t3, a2, 0))
    emit(lw(t3, a0, 4)); emit(sw(t3, a2, 4))
    emit(sw(a1, a2, 8))
    li(p, t3, 16); emit(sw(t3, a2, 12))
    emit(jal(x0, 0))
    return p


def fpldflush():
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(csrw(MSTATUS, t0))
    emit(addi(t0, x0, 16)); emit(vsetvli(x0, t0, vt(0, 0)))
    li(p, a0, 0x7400)
    li(p, a3, 0x7440)
    li(p, a2, 0x3000)
    li(p, t0, 0x12345678); emit(sw(t0, a0, 0))
    li(p, t0, 0x9abcdef0); emit(sw(t0, a0, 4))
    li(p, t0, 0x55667788); emit(fmv_d_x(1, t0))  # marker
    emit(addi(t1, x0, 0))
    emit(FENCE_IORW)
    emit(fld(1, a0, 0))              # older FLD, response in flight
    emit(csrw(MEPC, t1))             # CSR write -> flush FE/BE
    emit(FENCE_IORW)
    emit(fsd(1, a3, 0))
    emit(FENCE_IORW)
    emit(addi(a5, x0, 0))
    emit(lw(t0, a3, 0)); emit(sw(t0, a2, 0))
    li(p, t1, 0x12345678); emit(xor_(t0, t0, t1)); emit(or_(a5, a5, t0))
    emit(lw(t0, a3, 4)); emit(sw(t0, a2, 4))
    li(p, t1, 0x9abcdef0); emit(xor_(t0, t0, t1)); emit(or_(a5, a5, t0))
    emit(sw(a5, a2, 8))
    li(p, t0, 0x7ac0); emit(sw(t0, a2, 12))
    emit(jal(x0, 0))
    return p


def fpldtrap():
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(csrw(MSTATUS, t0))
    emit(addi(t0, x0, 16)); emit(vsetvli(x0, t0, vt(0, 0)))
    li(p, a0, 0x7400)
    li(p, a3, 0x7440)
    li(p, a2, 0x3000)
    li(p, t0, 0x12345678); emit(sw(t0, a0, 0))
    li(p, t0, 0x9abcdef0); emit(sw(t0, a0, 4))
    li(p, t0, 0x55667788); emit(fmv_d_x(1, t0))
    mtvec_slot = len(p); p.extend([0, 0, 0])
    emit(FENCE_IORW)
    emit(fld(1, a0, 0))              # older FLD
    emit(ECALL)                      # trap while response pending
    emit(FENCE_IORW)
    emit(fsd(1, a3, 0))
    emit(FENCE_IORW)
    emit(addi(a5, x0, 0))
    emit(lw(t0, a3, 0)); emit(sw(t0, a2, 0))
    li(p, t1, 0x12345678); emit(xor_(t0, t0, t1)); emit(or_(a5, a5, t0))
    emit(lw(t0, a3, 4)); emit(sw(t0, a2, 4))
    li(p, t1, 0x9abcdef0); emit(xor_(t0, t0, t1)); emit(or_(a5, a5, t0))
    emit(sw(a5, a2, 8))
    li(p, t0, 0x7ac0); emit(sw(t0, a2, 12))
    emit(jal(x0, 0))
    handler = len(p)
    li(p, a4, 0x2010)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, a4, 0))
    emit(csrr(t0, MEPC)); emit(addi(t0, t0, 4)); emit(csrw(MEPC, t0))
    emit(MRET); emit(jal(x0, 0))
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def fpsquash():
    p = []
    emit, mtvec_slot = _m4_preamble(p)
    li(p, a3, 0x7440)
    li(p, a4, 0x7420)
    li(p, t0, 0x12345678); emit(sw(t0, a0, 0))
    li(p, t0, 0x9abcdef0); emit(sw(t0, a0, 4))
    li(p, t0, 0x11112222); emit(fmv_d_x(2, t0))  # f2 marker
    li(p, t0, 0x33334444); emit(fmv_d_x(3, t0))  # f3 marker
    li(p, t0, 0x55556666); emit(fmv_d_x(4, t0))  # failing store data
    emit(FENCE_IORW)
    emit(fld(2, a0, 0))              # older committed FLD -> f2
    emit(fsd(4, a1, 0))              # faulting FSD -> cause 7
    emit(fld(3, a0, 0))              # younger squashed FLD -> must drop
    emit(FENCE_IORW)
    emit(fsd(2, a3, 0)); emit(fsd(3, a3, 8))
    emit(FENCE_IORW)
    emit(lw(t0, a3, 0)); emit(sw(t0, a2, 0))
    emit(lw(t0, a3, 8)); emit(sw(t0, a2, 4))
    emit(lw(t0, a0, 0)); emit(sw(t0, a2, 8))
    li(p, t0, 0x7ac0); emit(sw(t0, a2, 12))
    emit(jal(x0, 0))
    handler = len(p)
    # cause low bytes in dst 2000 (0x07), skip faulting FSD + younger FLD
    li(p, a4, 0x2000)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, a4, 0))
    emit(csrr(t0, MEPC)); emit(addi(t0, t0, 8)); emit(csrw(MEPC, t0))
    emit(MRET); emit(jal(x0, 0))
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


M4_MODES = ("faultldfirst", "faultstr", "faultstrst", "faultmask",
            "faultidx", "faultrestart", "fofld", "foffirst")
P0_MODES = ("fpstfault", "fpfsdfull", "fpldflush", "fpldtrap", "fpsquash")

FP_MODES = ("flwfsw", "fmvdx", "fadd", "f0case", "twowrites", "fmadd", "fmadd2", "fsw32")
TRAP_MODES = ("fstap", "fsonly", "trapok", "rmbad", "fsoffint", "zerobad",
              "zerobad1", "zero2gap", "fldbad", "fsdbad", "ecall", "segtrap")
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
elif mode == "twofsd":
    words = twofsd()
elif mode == "ldpress":
    words = ldpress()
elif mode == "segwhole":
    words = segwhole()
elif mode == "segwholest":
    words = segwholest()
elif mode == "wholest8r":
    words = wholest8r()
elif mode == "wholee64ld":
    words = wholee64ld()
elif mode == "wholev0":
    words = wholev0()
elif mode == "wholevstld":
    words = wholevstld()
elif mode == "wholevstst":
    words = wholevstst()
elif mode == "eewld8":
    words = eewld8()
elif mode == "eewst8":
    words = eewst8()
elif mode == "eewld64":
    words = eewld64()
elif mode == "eewvst":
    words = eewvst()
elif mode == "maskld":
    words = maskld()
elif mode == "maskst":
    words = maskst()
elif mode == "maskm":
    words = maskm()
elif mode == "strld":
    words = strld()
elif mode == "strst":
    words = strst()
elif mode == "strneg":
    words = strneg()
elif mode == "strvst":
    words = strvst()
elif mode == "idxld8":
    words = idxld8()
elif mode == "idxld16":
    words = idxld16()
elif mode == "idxst8":
    words = idxst8()
elif mode == "strmask":
    words = strmask()
elif mode == "idxmask":
    words = idxmask()
elif mode == "idxldo":
    words = idxldo()
elif mode == "idxvst":
    words = idxvst()
elif mode == "str64x":
    words = str64x()
elif mode == "idxld64":
    words = idxld64()
elif mode in M4_MODES or mode in ("foffirst",):
    if mode == "faultrestart":
        words = faultrestart()
    elif mode == "fofld":
        words = fofld()
    else:
        words = m4_probe(mode)
elif mode == "fpstfault":
    words = fpstfault()
elif mode == "fpfsdfull":
    words = p0_fpfsdfull()
elif mode == "fpldflush":
    words = fpldflush()
elif mode == "fpldtrap":
    words = fpldtrap()
elif mode == "fpsquash":
    words = fpsquash()
else:
    raise SystemExit("unknown mode %s" % mode)
out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n")
print("wrote %s: %d words mode=%s" % (out, len(words), mode))
