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
fsoffint, zerobad, ecall, and M5's segtrap -- an nf=111 e32 unit-stride
segment load at e8/m1 whose EMUL*NFIELDS (4*8) exceeds the architectural
limit of 8, so the decoder traps on its own encoding as mtval.

segwhole (Step 2dw) is the whole-register contrast: nf on the whole-register
form (lumop 01000) counts registers and stays legal (nf=001 moves v8/v9),
loads two registers from thirty-two seeded bytes (VLEN=128) and stores both
back.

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

The M5 family (Step 2e4): segment load/store forms, nf=2..8 fields, with
whole-segment vl/vstart/mask semantics, fractional-EMUL placement, EEW!=SEW
and EMUL>1 group crossing, indexed (unordered and ordered, e16 and e64
indices), and unit-stride FOF segment loads:

  segld      vlseg3e32 at e32/m1 vl=2: field-major placement into v8/v9/v10
  segst      vsseg3e32 at e32/m1 vl=2: segment interleave into target
  seg64      vlseg2e64 at e32/m1 vl=4: EMUL=2, field groups v8/v9 and v10/v11
  seg64st    vsseg2e64 at e32/m1 vl=4: the same field groups on the store side
  segfrac    vlseg2e16 at e16/mf2 vl=4 tu/mu: fields in low halves of v8/v9
  segfracst  vsseg2e16 at e16/mf2 vl=4: fractional field-group store
  segstr     vlsseg2e32/vssseg2e32 stride 16 vl=3: strided tuple offsets + gaps
  segstrvst  vlsseg2e32 stride 16 vstart=1: skips segment 0
  segidx     vluxseg2ei16 at e32/m1 vl=4 index [0,16,8,24]
  segidxo    vloxseg2ei16 ordered (mop 11): same data
  segidx64   vluxseg2ei64: index EMUL=2 spans v10/v11
  segfracidx vluxseg2ei16 at e32/mf2 vl=2: low-half fields, index e16
  segidxst   vsuxseg2ei16 at e32/m1 vl=4: permuted target words
  segmask    vlseg3e32 v0.t mask 0x05 vl=4: whole-segment mask on load
  segmaskst  vsseg3e32 v0.t mask 0x05 vl=4: whole-segment mask on store
  segvstart  vlseg2e32 vl=3 vstart=1: skips both fields of segment 0
  seg8f      vlseg8e32 nf=7 vl=2: eight fields v8..v15, high halves tu
  seg8fst    vsseg8e32 nf=7 vl=2: eight-field store interleave
  segfault   vlseg3e32 boundary 0x8000 at tuple 1 field 1: cause 5, vstart 1
  segfaultst vsseg3e32 boundary: cause 7, vstart 1
  segrestart the segfault shape: handler rebases and mrets to same PC;
             restart at vstart=1 completes segments 1..2, keeps segment 0
  segff      vlseg2e32ff no fault: same data, vl=3 unchanged
  segfftrim  vlseg2e32ff base 0x7ff8: segment 1 faults silently, vl->1
  segfftrap  vlseg2e32ff base 0x7ffc: segment 0 field 1 faults, trap vstart 0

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
def ld(rd, rs1, imm):             return enc_i(0x03, rd, 3, rs1, imm)
def lui(rd, imm20):               return ((imm20 & 0xfffff) << 12) | (rd << 7) | 0x37
def sw(rs2, rs1, imm):            return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x23
def jal(rd, off=0):
    o = off & 0x1fffff
    return (((o >> 20) & 1) << 31) | (((o >> 1) & 0x3ff) << 21) | (((o >> 11) & 1) << 20) | (((o >> 12) & 0xff) << 12) | (rd << 7) | 0x6f
def vsetvli(rd, rs1, vtype):      return ((vtype & 0x7ff) << 20) | (rs1 << 15) | (7 << 12) | (rd << 7) | 0x57
def vsetivli(rd, uimm, vtype):     return (3 << 30) | ((vtype & 0x3ff) << 20) | ((uimm & 0x1f) << 15) | (7 << 12) | (rd << 7) | 0x57
def vsetvl(rd, rs1, rs2):         return (1 << 31) | ((rs2 & 0x1f) << 20) | ((rs1 & 0x1f) << 15) | (7 << 12) | (rd << 7) | 0x57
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
def and_(rd, rs1, rs2):           return (rs2 << 20) | (rs1 << 15) | (7 << 12) | (rd << 7) | 0x33
def add(rd, rs1, rs2):            return (rs2 << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x33
def sub(rd, rs1, rs2):            return (rs2 << 20) | (rs1 << 15) | (0 << 12) | (0x20 << 25) | (rd << 7) | 0x33
def srli(rd, rs1, shamt):         return enc_i(0x13, rd, 5, rs1, shamt & 0x3f)
def slli(rd, rs1, shamt):         return enc_i(0x13, rd, 1, rs1, shamt & 0x3f)
def sll(rd, rs1, rs2):            return (rs2 << 20) | (rs1 << 15) | (1 << 12) | (rd << 7) | 0x33
def bne(rs1, rs2, off):
    o = off & 0x1fff
    return (((o >> 12) & 1) << 31) | (((o >> 5) & 0x3f) << 25) | (rs2 << 20) | (rs1 << 15) | (1 << 12) | (((o >> 1) & 0xf) << 8) | (((o >> 11) & 1) << 7) | 0x63

# vector: the encodings the bring-up cases (mk_brskip, mk_brent) already use
def vle8(vd, rs1):                return (1 << 25) | (rs1 << 15) | (0 << 12) | (vd << 7) | 0x07
def vse8(vs3, rs1):               return (1 << 25) | (rs1 << 15) | (0 << 12) | (vs3 << 7) | 0x27
def vadd_vi(vd, vs2, imm):        return (1 << 25) | (vs2 << 20) | ((imm & 0x1f) << 15) | (3 << 12) | (vd << 7) | 0x57

FENCE_IORW = 0x0ff0000f
x0, t0, t1, t2, t3, t4, t5 = 0, 5, 6, 7, 28, 29, 30
a0, a1, a2 = 10, 11, 12
a3, a4, a5 = 13, 14, 15
s0, s1, s2, s3, s4, s5 = 8, 9, 18, 19, 20, 21
s6, s7, s8, s9, s10, s11 = 22, 23, 24, 25, 26, 27


def li(p, rd, val):
    hi = ((val + 0x800) >> 12) & 0xfffff
    lo = val - (hi << 12)
    p.append(lui(rd, hi))
    p.append(addi(rd, rd, lo))


def li64(p, rd, val, tmp=t4):
    """Load a 64-bit constant (uses tmp, which must differ from rd)."""
    hi = (val >> 32) & 0xffffffff
    lo = val & 0xffffffff
    li(p, rd, hi)
    p.append(slli(rd, rd, 32))
    if lo:
        li(p, tmp, lo)
        p.append(slli(tmp, tmp, 32))
        p.append(srli(tmp, tmp, 32))
        p.append(or_(rd, rd, tmp))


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
def csrs(csr, rs1):                return enc_i(0x73, 0, 2, rs1, csr)
def csrc(csr, rs1):                return enc_i(0x73, 0, 3, rs1, csr)
ECALL = 0x00000073
MRET  = 0x30200073
MSTATUS, MTVEC, MEPC, MCAUSE, MTVAL = 0x300, 0x305, 0x341, 0x342, 0x343
MSCRATCH = 0x340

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
        # M5 (2e4): nf=111 (8 fields) at e32 width under e8/m1 gives
        # EMUL=4 and EMUL*NFIELDS=32>8, reserved by the ISA; mtval carries
        # this encoding.  (2dw's nf=001 e8 form was the temporary fork trap
        # and is legal now.)
        emit(segop(0, 7, 8, a0, 6))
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
def vluxei32(vd, rs1, vs2, vm=1): return (vm << 25) | (1 << 26) | (vs2 << 20) | (rs1 << 15) | (6 << 12) | (vd << 7) | 0x07
def vloxei8(vd, rs1, vs2, vm=1):  return (vm << 25) | (3 << 26) | (vs2 << 20) | (rs1 << 15) | (0 << 12) | (vd << 7) | 0x07
def vluxei16(vd, rs1, vs2, vm=1): return (vm << 25) | (1 << 26) | (vs2 << 20) | (rs1 << 15) | (5 << 12) | (vd << 7) | 0x07
def vluxei64(vd, rs1, vs2, vm=1): return (vm << 25) | (1 << 26) | (vs2 << 20) | (rs1 << 15) | (7 << 12) | (vd << 7) | 0x07
def vsuxei8(vs3, rs1, vs2, vm=1): return (vm << 25) | (1 << 26) | (vs2 << 20) | (rs1 << 15) | (0 << 12) | (vs3 << 7) | 0x27
def vsuxei16(vs3, rs1, vs2, vm=1):return (vm << 25) | (1 << 26) | (vs2 << 20) | (rs1 << 15) | (5 << 12) | (vs3 << 7) | 0x27
def vle16(vd, rs1):               return (1 << 25) | (rs1 << 15) | (5 << 12) | (vd << 7) | 0x07
def vse16_m(vs3, rs1, vm=1):      return (vm << 25) | (rs1 << 15) | (5 << 12) | (vs3 << 7) | 0x27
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
SSTATUS = 0x100
VXSAT = 0x009
VXRM = 0x00a
VCSR = 0x00f
VTYPE = 0xc21
VLENB = 0xc22
PMPCFG0, PMPADDR0 = 0x3a0, 0x3b0
SATP, STVEC = 0x180, 0x105
SIE, SIP = 0x104, 0x144
MEDELEG, MIDELEG, MIE, MIP = 0x302, 0x303, 0x304, 0x344
SEPC, SCAUSE, STVAL = 0x141, 0x142, 0x143
MHCR, MCOR = 0x7c1, 0x7c2
TSELECT, TDATA1, TDATA2, TCONTROL = 0x7a0, 0x7a1, 0x7a2, 0x7a5
# C906 vendor cache instructions (opcode 0x0b, selected by bits[25:20]/rs1).
DCACHE_IALL  = (0 << 25) | (0x02 << 20) | 0x0b
DCACHE_CALL  = (0 << 25) | (0x01 << 20) | 0x0b
DCACHE_CIALL = (0 << 25) | (0x03 << 20) | 0x0b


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


# ============================================================================
# M5 (2e4) segment modes
# ============================================================================

def segop(store, nf, vd, rs1, width, mop=0, vm=1, op=0):
    """Vector segment load/store.  nf is the raw NFIELDS-1 field; width is
    the instruction EEW code (0=e8, 5=e16, 6=e32, 7=e64); op is lumop for
    unit-stride, rs2 for strided, vs2 for indexed (mop=1/3)."""
    opc = 0x27 if store else 0x07
    return ((nf & 7) << 29) | ((mop & 3) << 26) | ((vm & 1) << 25) \
         | ((op & 0x1f) << 20) | ((rs1 & 0x1f) << 15) \
         | ((width & 7) << 12) | ((vd & 0x1f) << 7) | opc


def _seg_bytes(p, addr_reg, start, nwords):
    """Store nwords consecutive little-endian words with byte i = start+i."""
    for i in range(nwords):
        b = 4 * i + start
        w = b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24)
        li(p, t0, w)
        p.append(sw(t0, addr_reg, 4 * i))


def _seg_prefill(p, vregs, addr_reg=14, value=0xaaaaaaaa):
    """Fill the given vector registers with `value` via e8/m1 vl=16."""
    li(p, addr_reg, 0x2480)
    li(p, t0, value)
    for i in range(4):
        p.append(sw(t0, addr_reg, 4 * i))
    p.append(addi(t0, x0, 16))
    p.append(vsetvli(x0, t0, vt(0, 0)))
    p.append(FENCE_IORW)
    for v in vregs:
        p.append(vle8(v, addr_reg))


def _seg_spill(p, addr, vregs, base_reg=6):
    """Spill 16 bytes per vector register to consecutive addresses, after
    switching to the e8/m1 vl=16 spill vtype."""
    p.append(addi(t0, x0, 16))
    p.append(vsetvli(x0, t0, vt(0, 0)))
    p.append(FENCE_IORW)
    for k, v in enumerate(vregs):
        li(p, base_reg, addr + 16 * k)
        p.append(vse8(v, base_reg))
    p.append(FENCE_IORW)


def _seg_sig(p, sig_reg, tgt_reg, checks, marker=True):
    """Read four 32-bit words from tgt_reg+off into sig 0x3000..0x300C and
    write the 0x7ac0 completion marker at 0x2010 (the low byte shows in the
    R2B dst 2010 dump as c0).  marker=False leaves 0x2010 to a trap handler."""
    for i, c in enumerate(checks):
        if isinstance(c, tuple):
            reg, off = c
        else:
            reg, off = tgt_reg, c
        p.append(lw(t3, reg, off))
        p.append(sw(t3, sig_reg, 4 * i))
    if marker:
        li(p, a4, 0x2010)
        li(p, t0, 0x7ac0)
        p.append(sw(t0, a4, 0))
    p.append(jal(x0, 0))


def segld():
    """2e4 segment unit-stride load: vlseg3e32.v v8,(a0), e32/m1 vl=2.
    Source bytes 01..18; field f of segment i comes from (i*3+f)*4.  The
    spilled fields check v8[0], v9[0], v10[0] and v8[1]."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    li(p, a0, 0x2400)
    _seg_bytes(p, a0, 1, 6)
    _seg_prefill(p, (8, 9, 10))
    emit(FENCE_IORW)
    emit(addi(t0, x0, 2))
    emit(vsetvli(x0, t0, vt(2, 0)))   # e32, m1, vl=2
    emit(FENCE_IORW)
    emit(segop(0, 2, 8, a0, 6))       # vlseg3e32.v v8,(a0)
    _seg_spill(p, 0x24a0, (8, 9, 10))
    li(p, a2, 0x24a0)
    li(p, a3, 0x3000)
    _seg_sig(p, a3, a2, (0, 16, 32, 4))
    return p


def segst():
    """2e4 segment unit-stride store: vsseg3e32.v v8,(a1), e32/m1 vl=2.
    v8/v9/v10 low elements 11/33/55 and 22/44/66; target 0x24c0 pre-seeded
    aa.  Fields land as (i*3+f)*4 with segment stride 12 bytes."""
    p = []
    emit = p.append
    li(p, t0, 0x6200)
    emit(0x3002a073)
    li(p, a0, 0x2400)                 # three 16-byte vreg fill blocks
    _m3_words(p, a0, [0x11111111, 0x22222222, 0, 0,
                      0x33333333, 0x44444444, 0, 0,
                      0x55555555, 0x66666666, 0, 0])
    li(p, a1, 0x24c0)
    li(p, t0, 0xaaaaaaaa)
    for i in range(6):
        emit(sw(t0, a1, 4 * i))       # target seed (24 bytes)
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0)))
    emit(FENCE_IORW)
    emit(vle8(8, a0))
    li(p, t1, 0x2410); emit(vle8(9, t1))
    li(p, t1, 0x2420); emit(vle8(10, t1))
    emit(addi(t0, x0, 2))
    emit(vsetvli(x0, t0, vt(2, 0)))   # e32, m1, vl=2
    emit(FENCE_IORW)
    emit(segop(1, 2, 8, a1, 6))       # vsseg3e32.v v8,(a1)
    emit(FENCE_IORW)
    li(p, a3, 0x3000)
    _seg_sig(p, a3, a1, (0, 4, 12, 20))
    return p


def seg64():
    """2e4 segment data EEW!=SEW: vlseg2e64.v v8,(a0) at e32/m1 vl=4.
    EMUL=2 makes field 0 occupy v8/v9 and field 1 v10/v11; each group's
    element layout is checked at the low words of all four registers."""
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(0x3002a073)
    li(p, a0, 0x2400)
    _seg_bytes(p, a0, 1, 16)          # 64 bytes 01..40
    emit(FENCE_IORW)
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))   # e32, m1, vl=4
    emit(FENCE_IORW)
    emit(segop(0, 1, 8, a0, 7))       # vlseg2e64.v v8,(a0)
    _seg_spill(p, 0x24a0, (8, 9, 10, 11))
    li(p, a2, 0x24a0)
    li(p, a3, 0x3000)
    _seg_sig(p, a3, a2, (0, 16, 32, 48))
    return p


def segfrac():
    """2e4 segment fractional LMUL placement: vlseg2e16.v v8,(a0) at
    e16/mf2 (lmul=7) tu/mu vl=4.  Field 0 uses the low 8 bytes of v8 and
    field 1 the low 8 bytes of v9; both high halves stay 0xaa."""
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(0x3002a073)
    li(p, a0, 0x2400)
    _seg_bytes(p, a0, 1, 4)           # 16 bytes 01..10
    _seg_prefill(p, (8, 9))
    emit(FENCE_IORW)
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(1, 7, ta=0, ma=0)))  # e16, mf2, vl=4, tu/mu
    emit(FENCE_IORW)
    emit(segop(0, 1, 8, a0, 5))       # vlseg2e16.v v8,(a0)
    _seg_spill(p, 0x24a0, (8, 9))
    li(p, a2, 0x24a0)
    li(p, a3, 0x3000)
    _seg_sig(p, a3, a2, (0, 4, 8, 16))
    return p


def segstr():
    """2e4 strided segment load and store: vlsseg2e32/vssseg2e32 at e32/m1
    vl=3, stride 16.  Loads fields from base+i*16+f*4 and stores the same
    fields to a seeded target; the stride gaps keep aa."""
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(0x3002a073)
    li(p, a0, 0x2400)
    _seg_bytes(p, a0, 1, 10)
    _seg_prefill(p, (8, 9))
    li(p, a1, 0x2600)
    li(p, t0, 0xaaaaaaaa)
    for i in range(10):
        emit(sw(t0, a1, 4 * i))
    li(p, t1, 16)                     # stride
    emit(addi(t0, x0, 3))
    emit(vsetvli(x0, t0, vt(2, 0)))   # e32, m1, vl=3
    emit(FENCE_IORW)
    emit(segop(0, 1, 8, a0, 6, mop=2, op=t1))  # vlsseg2e32.v
    _seg_spill(p, 0x24a0, (8, 9))
    li(p, t1, 16)
    emit(addi(t0, x0, 3))
    emit(vsetvli(x0, t0, vt(2, 0)))   # e32, m1, vl=3
    emit(FENCE_IORW)
    emit(segop(1, 1, 8, a1, 6, mop=2, op=t1))  # vssseg2e32.v
    emit(FENCE_IORW)
    li(p, a2, 0x24a0)
    li(p, a3, 0x3000)
    _seg_sig(p, a3, a2, ((a2, 4), (a2, 24), (a1, 4), (a1, 8)))
    return p


def segidx(ordered=False):
    """2e4 indexed segment load: vluxseg2ei16 (or ordered vloxseg2ei16) at
    e32/m1 vl=4, index e16 [0,16,8,24] in v10.  Data EEW=SEW=32; fields are
    contiguous at index[i] and +4."""
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(0x3002a073)
    li(p, a0, 0x2400)
    _seg_bytes(p, a0, 1, 8)
    _seg_prefill(p, (8, 9))
    li(p, a3, 0x2460)
    li(p, t0, 0x00100000); emit(sw(t0, a3, 0))
    li(p, t0, 0x00180008); emit(sw(t0, a3, 4))
    li(p, t0, 0); emit(sw(t0, a3, 8)); emit(sw(t0, a3, 12))
    emit(addi(t0, x0, 16)); emit(vsetvli(x0, t0, vt(0, 0)))
    emit(FENCE_IORW)
    emit(vle8(10, a3))
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))
    emit(FENCE_IORW)
    emit(segop(0, 1, 8, a0, 5, mop=(3 if ordered else 1), op=10))
    _seg_spill(p, 0x24a0, (8, 9))
    li(p, a2, 0x24a0)
    li(p, a3, 0x3000)
    _seg_sig(p, a3, a2, (0, 4, 16, 24))
    return p


def segidx64():
    """2e4 indexed segment with a wider index than SEW: vluxseg2ei64 at
    e32/m1 vl=4, index EMUL=2 spans v10/v11; u64 offsets [0,16,8,24]."""
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(0x3002a073)
    li(p, a0, 0x2400)
    _seg_bytes(p, a0, 1, 8)
    _seg_prefill(p, (8, 9))
    li(p, a3, 0x2460)
    for i, w in enumerate([0, 0, 0x10, 0, 8, 0, 0x18, 0]):
        li(p, t0, w); emit(sw(t0, a3, 4 * i))
    emit(addi(t0, x0, 16)); emit(vsetvli(x0, t0, vt(0, 0)))
    emit(FENCE_IORW)
    emit(vle8(10, a3))
    li(p, t1, 0x2470); emit(vle8(11, t1))
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))
    emit(FENCE_IORW)
    emit(segop(0, 1, 8, a0, 7, mop=1, op=10))
    _seg_spill(p, 0x24a0, (8, 9))
    li(p, a2, 0x24a0); li(p, a3, 0x3000)
    _seg_sig(p, a3, a2, (0, 4, 16, 24))
    return p


def segfracidx():
    """2e4 fractional indexed segment load: vluxseg2ei16 at e32/mf2
    (lmul=7) tu/mu vl=2, index e16 [0,8].  Both data fields sit in the low
    halves of successive registers v8/v9; the high halves keep 0xaa."""
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(0x3002a073)
    li(p, a0, 0x2400)
    _seg_bytes(p, a0, 1, 4)
    _seg_prefill(p, (8, 9))
    li(p, a3, 0x2460)
    li(p, t0, 0x00080000); emit(sw(t0, a3, 0))
    li(p, t0, 0); emit(sw(t0, a3, 4)); emit(sw(t0, a3, 8)); emit(sw(t0, a3, 12))
    emit(addi(t0, x0, 16)); emit(vsetvli(x0, t0, vt(0, 0)))
    emit(FENCE_IORW)
    emit(vle8(10, a3))
    emit(addi(t0, x0, 2))
    emit(vsetvli(x0, t0, vt(2, 7, ta=0, ma=0)))  # e32, mf2, vl=2, tu/mu
    emit(FENCE_IORW)
    emit(segop(0, 1, 8, a0, 5, mop=1, op=10))    # vluxseg2ei16.v
    _seg_spill(p, 0x24a0, (8, 9))
    li(p, a2, 0x24a0); li(p, a3, 0x3000)
    _seg_sig(p, a3, a2, (0, 4, 8, 16))
    return p


def segidxst():
    """2e4 indexed segment store: vsuxseg2ei16 at e32/m1 vl=4, index e16
    [0,16,8,24] in v10.  Distinct v8/v9 elements land at the permuted
    index[i]/index[i]+4 positions in the aa-seeded target."""
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(0x3002a073)
    li(p, a0, 0x2400)
    _seg_bytes(p, a0, 1, 8)
    li(p, a3, 0x2460)
    li(p, t0, 0x00100000); emit(sw(t0, a3, 0))
    li(p, t0, 0x00180008); emit(sw(t0, a3, 4))
    li(p, t0, 0); emit(sw(t0, a3, 8)); emit(sw(t0, a3, 12))
    li(p, a1, 0x2600)
    li(p, t0, 0xaaaaaaaa)
    for i in range(8):
        emit(sw(t0, a1, 4 * i))
    emit(addi(t0, x0, 16)); emit(vsetvli(x0, t0, vt(0, 0)))
    emit(FENCE_IORW)
    emit(vle8(8, a0))
    li(p, t1, 0x2410); emit(vle8(9, t1))
    emit(vle8(10, a3))
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))
    emit(FENCE_IORW)
    emit(segop(1, 1, 8, a1, 5, mop=1, op=10))    # vsuxseg2ei16.v
    emit(FENCE_IORW)
    li(p, a3, 0x3000)
    _seg_sig(p, a3, a1, (0, 8, 16, 28))
    return p


def segmask():
    """2e4 masked segment load: vlseg3e32.v v8,(a0),v0.t at e32/m1 vl=4,
    mask 0x05 selects whole segments 0 and 2; inactive segments 1 and 3
    leave every field's prefilled 0xaa word untouched."""
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(0x3002a073)
    li(p, a0, 0x2400)
    _seg_bytes(p, a0, 1, 16)          # 64 bytes
    _seg_prefill(p, (8, 9, 10))
    li(p, a1, 0x2460)
    li(p, t0, 0x00000005); emit(sw(t0, a1, 0))
    li(p, t0, 0); emit(sw(t0, a1, 4)); emit(sw(t0, a1, 8)); emit(sw(t0, a1, 12))
    emit(addi(t0, x0, 16)); emit(vsetvli(x0, t0, vt(0, 0)))
    emit(FENCE_IORW)
    emit(vle8(0, a1))                 # v0 mask bits 0 and 2
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))  # e32 m1 vl4
    emit(FENCE_IORW)
    emit(segop(0, 2, 8, a0, 6, vm=0)) # vlseg3e32.v with v0.t
    _seg_spill(p, 0x24a0, (8, 9, 10))
    li(p, a2, 0x24a0); li(p, a3, 0x3000)
    _seg_sig(p, a3, a2, (0, 20, 8, 32))
    return p


def segmaskst():
    """2e4 masked segment store: vsseg3e32.v v8,(a1),v0.t at e32/m1 vl=4,
    mask 0x05 stores whole segments 0 and 2; inactive segments 1 and 3 keep
    the aa-seeded words at offsets 12..20 and 36..44."""
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(0x3002a073)
    li(p, a0, 0x2400)
    _m3_words(p, a0, [0x11111111, 0x22222222, 0x33333333, 0x44444444,
                      0x55555555, 0x66666666, 0x77777777, 0x88888888,
                      0x99999999, 0xaaaaaaaa, 0xbbbbbbbb, 0xcccccccc])
    li(p, a1, 0x2600)
    li(p, t0, 0xaaaaaaaa)
    for i in range(12):
        emit(sw(t0, a1, 4 * i))
    li(p, a4, 0x2460)
    li(p, t0, 0x00000005); emit(sw(t0, a4, 0))
    li(p, t0, 0); emit(sw(t0, a4, 4)); emit(sw(t0, a4, 8)); emit(sw(t0, a4, 12))
    emit(addi(t0, x0, 16)); emit(vsetvli(x0, t0, vt(0, 0)))
    emit(FENCE_IORW)
    emit(vle8(8, a0))
    li(p, t1, 0x2410); emit(vle8(9, t1))
    li(p, t1, 0x2420); emit(vle8(10, t1))
    emit(vle8(0, a4))                 # v0 mask 0x05
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))
    emit(FENCE_IORW)
    emit(segop(1, 2, 8, a1, 6, vm=0)) # vsseg3e32.v with v0.t
    emit(FENCE_IORW)
    li(p, a3, 0x3000)
    _seg_sig(p, a3, a1, (0, 12, 24, 32))
    return p


def segvstart():
    """2e4 segment vstart: vlseg2e32.v at e32/m1 vl=3 with vstart=1 skips
    whole segment 0 (both fields), loads segments 1 and 2, and clears CSR
    vstart on completion."""
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(0x3002a073)
    li(p, a0, 0x2400)
    _seg_bytes(p, a0, 0x21, 6)        # 24 bytes 21..38
    _seg_prefill(p, (8, 9))
    emit(addi(t0, x0, 3))
    emit(vsetvli(x0, t0, vt(2, 0)))   # e32/m1 vl=3, clears vstart
    emit(addi(t0, x0, 1))
    emit(csrw(VSTART, t0))            # vstart = 1 segment
    emit(FENCE_IORW)
    emit(segop(0, 1, 8, a0, 6))       # vlseg2e32.v
    emit(csrr(t0, VSTART))
    li(p, a4, 0x3000)
    emit(sw(t0, a4, 12))              # sig word 3 = vstart (expect 0)
    _seg_spill(p, 0x24a0, (8, 9))
    li(p, a2, 0x24a0)
    _seg_sig(p, a4, a2, (0, 4, 24))   # word3 already written; helper would rewrite it
    return p


def seg8f():
    """2e4 max segment nf=7 (8 fields): vlseg8e32.v v8,(a0) at e32/m1 vl=2.
    Fields land in v8..v15; only the low 8 bytes of each are data, the high
    halves stay 0xaa under tu."""
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(0x3002a073)
    li(p, a0, 0x2400)
    _seg_bytes(p, a0, 1, 16)          # 64 bytes
    _seg_prefill(p, tuple(range(8, 16)))
    emit(addi(t0, x0, 2))
    emit(vsetvli(x0, t0, vt(2, 0, ta=0, ma=0)))  # e32/m1 vl=2, tu/mu
    emit(FENCE_IORW)
    emit(segop(0, 7, 8, a0, 6))       # vlseg8e32.v v8,(a0)
    _seg_spill(p, 0x24a0, tuple(range(8, 16)))
    li(p, a2, 0x24a0); li(p, a3, 0x3000)
    _seg_sig(p, a3, a2, (0, 4, 7*16, 8*16-4))  # v8[0], v8[1], v15[0], v15 word3
    return p


def seg8fst():
    """2e4 max-field store: vsseg8e32.v v8,(a1) at e32/m1 vl=2.  Eight
    distinct vreg blocks are interleaved into 16 target words."""
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(0x3002a073)
    li(p, a0, 0x2400)
    # 8 register blocks at 0x2400 + 16*f, two words each
    for f in range(8):
        w0 = 0x11000000 + f
        w1 = 0x22000000 + f
        li(p, t0, w0); emit(sw(t0, a0, 16 * f))
        li(p, t0, w1); emit(sw(t0, a0, 16 * f + 4))
        li(p, t0, 0); emit(sw(t0, a0, 16 * f + 8)); emit(sw(t0, a0, 16 * f + 12))
    li(p, a1, 0x2600)
    li(p, t0, 0xaaaaaaaa)
    for i in range(16):
        emit(sw(t0, a1, 4 * i))
    emit(addi(t0, x0, 16)); emit(vsetvli(x0, t0, vt(0, 0)))
    emit(FENCE_IORW)
    for f in range(8):
        li(p, t1, 0x2400 + 16 * f)
        emit(vle8(8 + f, t1))
    emit(addi(t0, x0, 2)); emit(vsetvli(x0, t0, vt(2, 0)))
    emit(FENCE_IORW)
    emit(segop(1, 7, 8, a1, 6))       # vsseg8e32.v v8,(a1)
    emit(FENCE_IORW)
    li(p, a3, 0x3000)
    _seg_sig(p, a3, a1, (0, 28, 32, 60))
    return p


def segfault():
    """2e4 segment precise trap: vlseg3e32.v at e32/m1 vl=3, base 0x7ff0.
    Segment 0 fields 0x7ff0..0x7ff8 fit; segment 1 field 0 is 0x7ffc (fits)
    and field 1 is 0x8000 (PMP-denied), so the trap is on tuple 1 with
    vstart=1 and tval=0x8000; the handler skips the instruction."""
    p = []
    emit, mtvec_slot = _m4_preamble(p)
    dot = len(p)                      # mepc of the segment instruction
    li(p, a3, 0x7ff0)
    for i, w in enumerate([0x11111111, 0x22222222, 0x33333333, 0x44444444]):
        li(p, t0, w); emit(sw(t0, a3, 4 * i))
    emit(addi(t0, x0, 3))
    emit(vsetvli(x0, t0, vt(2, 0)))   # e32/m1 vl=3
    li(p, a0, 0x7ff0)
    emit(FENCE_IORW)
    emit(segop(0, 2, 8, a0, 6))       # vlseg3e32.v v8,(a0)
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    _m4_handler(p, mtvec_slot, skip=4)
    # record the instruction's own pc next to the metadata? handler already
    # writes mcause/mepc/mtval/vstart to sig 0..3.
    return p


def segrestart():
    """2e4 segment fault restart: the same boundary segment load traps at
    tuple 1 field 1; the handler changes a0 to a new base (0x73f4) and
    returns without advancing mepc.  Restart at vstart=1 finishes segments
    1..2 from the new base and leaves segment 0's committed fields alone."""
    p = []
    emit, mtvec_slot = _m4_preamble(p)
    li(p, a3, 0x7ff0)
    for i, w in enumerate([0x11111111, 0x22222222, 0x33333333, 0x44444444]):
        li(p, t0, w); emit(sw(t0, a3, 4 * i))
    li(p, a4, 0x7400)
    for i, w in enumerate([0x40000001, 0x40000002, 0x40000003,
                           0x40000004, 0x40000005, 0x40000006]):
        li(p, t0, w); emit(sw(t0, a4, 4 * i))
    _seg_prefill(p, (8, 9, 10))
    emit(addi(t0, x0, 3))
    emit(vsetvli(x0, t0, vt(2, 0)))   # e32/m1 vl=3
    li(p, a0, 0x7ff0)
    emit(FENCE_IORW)
    emit(segop(0, 2, 8, a0, 6))       # vlseg3e32.v v8,(a0)
    _seg_spill(p, 0x24a0, (8, 9, 10))
    li(p, a2, 0x24a0); li(p, a3, 0x3000)
    _seg_sig(p, a3, a2, (0, 4, 20, 40), marker=False)
    handler = len(p)
    li(p, a4, 0x2010)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, a4, 0))
    emit(csrr(t0, MTVAL));  emit(sw(t0, a4, 4))
    emit(csrr(t0, VSTART)); emit(sw(t0, a4, 8))
    li(p, t0, 0x7ac0); emit(sw(t0, a4, 12))
    li(p, t0, 0x73f4); emit(addi(a0, t0, 0))
    emit(MRET); emit(jal(x0, 0))
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def segff(trim=False, first=False):
    """2e4 fault-only-first segment load: vlseg2e32ff.v v8,(a0) at e32/m1
    vl=3.  `segff` is the no-fault form (vl unchanged); `segfftrim` has
    segment 0 at 0x7ff8..0x7fff and faults at segment 1, trimming vl to 1
    without trapping; `segfftrap` faults on segment 0 field 1 (0x7ffc at
    base 0x7ffc) and must trap with vstart=0."""
    p = []
    emit, mtvec_slot = _m4_preamble(p)
    if not trim and not first:
        li(p, a0, 0x2400)
        _seg_bytes(p, a0, 0x21, 6)
        _seg_prefill(p, (8, 9))
        emit(addi(t0, x0, 3))
        emit(vsetvli(x0, t0, vt(2, 0)))
        emit(FENCE_IORW)
        emit(segop(0, 1, 8, a0, 6, op=0x10))  # vlseg2e32ff.v
        emit(csrr(t0, VLADDR))
        li(p, a4, 0x3000); emit(sw(t0, a4, 12))
        _seg_spill(p, 0x24a0, (8, 9))
        li(p, a2, 0x24a0)
        _seg_sig(p, a4, a2, (0, 4, 24))
        _m4_handler(p, mtvec_slot, skip=4)
        return p
    if trim:
        li(p, a3, 0x7ff8)
        li(p, t0, 0x11111111); emit(sw(t0, a3, 0))
        li(p, t0, 0x22222222); emit(sw(t0, a3, 4))
        _seg_prefill(p, (8, 9))
        emit(addi(t0, x0, 3)); emit(vsetvli(x0, t0, vt(2, 0)))
        li(p, a0, 0x7ff8)
        emit(FENCE_IORW)
        emit(segop(0, 1, 8, a0, 6, op=0x10))  # vlseg2e32ff.v
        emit(csrr(t0, VLADDR)); li(p, a4, 0x3000); emit(sw(t0, a4, 8))
        emit(csrr(t0, VSTART)); emit(sw(t0, a4, 12))
        _seg_spill(p, 0x24a0, (8, 9))
        li(p, a2, 0x24a0)
        _seg_sig(p, a4, a2, (0, 16))
        _m4_handler(p, mtvec_slot, skip=4)
        return p
    # first-segment fault: base 0x7ffc, field0 allowed, field1 denied
    dot = len(p)
    li(p, a3, 0x7ffc)
    li(p, t0, 0x33333333); emit(sw(t0, a3, 0))
    emit(addi(t0, x0, 3)); emit(vsetvli(x0, t0, vt(2, 0)))
    li(p, a0, 0x7ffc)
    emit(FENCE_IORW)
    emit(segop(0, 1, 8, a0, 6, op=0x10))  # vlseg2e32ff.v
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    _m4_handler(p, mtvec_slot, skip=4)
    return p


def seg64st():
    """2e4 segment store with EMUL>1: vsseg2e64.v v8,(a1) at e32/m1 vl=4.
    Field 0's four e64 elements span v8/v9 and field 1's span v10/v11; the
    target words verify both the 16-byte segment stride and group crossing."""
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(0x3002a073)
    li(p, a0, 0x2400)
    _m3_words(p, a0, [0x11110001, 0x11110002, 0x11110003, 0x11110004,
                      0x22220001, 0x22220002, 0x22220003, 0x22220004,
                      0x33330001, 0x33330002, 0x33330003, 0x33330004,
                      0x44440001, 0x44440002, 0x44440003, 0x44440004])
    li(p, a1, 0x2600)
    li(p, t0, 0xaaaaaaaa)
    for i in range(16):
        emit(sw(t0, a1, 4 * i))
    emit(addi(t0, x0, 16)); emit(vsetvli(x0, t0, vt(0, 0)))
    emit(FENCE_IORW)
    emit(vle8(8, a0))
    for k, v in enumerate((9, 10, 11)):
        li(p, t1, 0x2410 + 16 * k); emit(vle8(v, t1))
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))
    emit(FENCE_IORW)
    emit(segop(1, 1, 8, a1, 7))       # vsseg2e64.v v8,(a1)
    emit(FENCE_IORW)
    li(p, a3, 0x3000)
    _seg_sig(p, a3, a1, (0, 20, 24, 40))
    return p


def segfracst():
    """2e4 fractional-EMUL store: vsseg2e16.v v8,(a1) at e16/mf2 (lmul=7)
    vl=4.  Field 0 comes from the low 8 bytes of v8 and field 1 from the low
    8 bytes of v9; they interleave into four 32-bit target words."""
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(0x3002a073)
    li(p, a0, 0x2400)
    _m3_words(p, a0, [0x02020101, 0x04040303, 0, 0,
                      0x22221111, 0x44443333, 0, 0])
    li(p, a1, 0x2600)
    li(p, t0, 0xaaaaaaaa)
    for i in range(4):
        emit(sw(t0, a1, 4 * i))
    emit(addi(t0, x0, 16)); emit(vsetvli(x0, t0, vt(0, 0)))
    emit(FENCE_IORW)
    emit(vle8(8, a0))
    li(p, t1, 0x2410); emit(vle8(9, t1))
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(1, 7, ta=0, ma=0)))  # e16/mf2 vl4 tu/mu
    emit(FENCE_IORW)
    emit(segop(1, 1, 8, a1, 5))       # vsseg2e16.v v8,(a1)
    emit(FENCE_IORW)
    li(p, a3, 0x3000)
    _seg_sig(p, a3, a1, (0, 4, 8, 12))
    return p


def segstrvst():
    """2e4 strided segment vstart: vlsseg2e32.v at e32/m1 vl=3, stride 16,
    vstart=1 skips whole segment 0 and loads segments 1 and 2."""
    p = []
    emit = p.append
    li(p, t0, 0x6200); emit(0x3002a073)
    li(p, a0, 0x2400)
    _seg_bytes(p, a0, 0x21, 10)
    _seg_prefill(p, (8, 9))
    li(p, t1, 16)
    emit(addi(t0, x0, 3)); emit(vsetvli(x0, t0, vt(2, 0)))
    emit(addi(t0, x0, 1)); emit(csrw(VSTART, t0))
    emit(FENCE_IORW)
    emit(segop(0, 1, 8, a0, 6, mop=2, op=t1))
    _seg_spill(p, 0x24a0, (8, 9))
    li(p, a2, 0x24a0); li(p, a3, 0x3000)
    _seg_sig(p, a3, a2, (0, 4, 20, 24))
    return p


def segfaultst():
    """2e4 segment store precise trap: vsseg3e32.v v8,(a0) at e32/m1 vl=3,
    base 0x7ff0.  Stores reach tuple 1 field 1 at 0x8000 (PMP-denied), giving
    cause 7, tval 0x8000, vstart 1; the handler skips the instruction."""
    p = []
    emit, mtvec_slot = _m4_preamble(p)
    _seg_prefill(p, (8, 9, 10))
    emit(addi(t0, x0, 3)); emit(vsetvli(x0, t0, vt(2, 0)))
    li(p, a0, 0x7ff0)
    emit(FENCE_IORW)
    emit(segop(1, 2, 8, a0, 6))       # vsseg3e32.v v8,(a0)
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    _m4_handler(p, mtvec_slot, skip=4)
    return p


# ============================================================================
# M6 (2e5) Linux vector context save/restore modes
# ============================================================================

def _m6_branch_back(p, rs1, rs2, target_idx):
    b = len(p)
    p.append(0)
    p[b] = bne(rs1, rs2, (target_idx - b) * 4)


def _m6_seed_blocks(p):
    """Seed 0x2400..0x25ff with 128 distinct words (0x25000001 + i*0x101)
    and zero 0x2600..0x27ff using compact scalar loops."""
    emit = p.append
    li(p, a0, 0x2400)
    li(p, t1, 0x25000001)
    li(p, t2, 0x2600)
    loop = len(p)
    emit(sw(t1, a0, 0))
    emit(addi(t1, t1, 0x101))
    emit(addi(a0, a0, 4))
    _m6_branch_back(p, a0, t2, loop)
    li(p, a4, 0x2600)
    li(p, t2, 0x2800)
    loop = len(p)
    emit(sw(x0, a4, 0))
    emit(addi(a4, a4, 4))
    _m6_branch_back(p, a4, t2, loop)


def _m6_check(p, reg, val, acc):
    li(p, t4, val)
    p.append(xor_(t3, reg, t4))
    p.append(or_(acc, acc, t3))


def _m6_fold_acc(p, acc):
    """Fold a 64-bit mismatch accumulator into its low 32 bits so the
    32-bit signature store cannot hide a mismatch in the high half."""
    p.append(srli(t3, acc, 32))
    p.append(or_(acc, acc, t3))


def _m6_seed_pattern_ab(p):
    """Seed two distinct 512-byte VRF patterns (A at 0x2400, B at 0x2800)
    and zero the clobber block 0x2600..0x27ff, with compact scalar loops."""
    emit = p.append
    li(p, a0, 0x2400); li(p, t1, 0x25000001); li(p, t2, 0x2600)
    loop = len(p)
    emit(sw(t1, a0, 0)); emit(addi(t1, t1, 0x101)); emit(addi(a0, a0, 4))
    _m6_branch_back(p, a0, t2, loop)
    li(p, a0, 0x2800); li(p, t1, 0x2b000003); li(p, t2, 0x2a00)
    loop = len(p)
    emit(sw(t1, a0, 0)); emit(addi(t1, t1, 0x103)); emit(addi(a0, a0, 4))
    _m6_branch_back(p, a0, t2, loop)
    li(p, a4, 0x2600); li(p, t2, 0x2800)
    loop = len(p)
    emit(sw(x0, a4, 0)); emit(addi(a4, a4, 4))
    _m6_branch_back(p, a4, t2, loop)


def _m6_verify(p, src_reg, dst_reg, end_reg, acc):
    """Compare doublewords at src/dst into acc; pointers advance to end.
    64-bit loads keep the loop within the 20k-cycle R2B budget."""
    emit = p.append
    loop = len(p)
    emit(ld(t3, src_reg, 0))
    emit(ld(t4, dst_reg, 0))
    emit(xor_(t3, t3, t4))
    emit(or_(acc, acc, t3))
    emit(addi(src_reg, src_reg, 8))
    emit(addi(dst_reg, dst_reg, 8))
    _m6_branch_back(p, src_reg, end_reg, loop)


def m6ctx():
    """2e5: full Linux standard-V context save/restore.  Saves vstart=0x11,
    vtype=0xC3 (e8,m8,ta,ma), vl=128, vcsr=5, vlenb=16; saves all 32 vector
    registers with four vse8 groups using the t0 returned by
    `vsetvli t0,x0,e8,m8,ta,ma` (Linux's pointer step), clobbers them from a
    zero block, restores all 32 via four vle8 groups, restores CSRs in Linux
    order (`vsetvl x0, saved_vl, saved_vtype`; `csrw vstart`; `csrw vcsr`),
    verifies all 512 bytes and CSR readbacks, and disables VS.  Expected
    sig: vstart=0x11, vtype=0xC3, mismatch=0, marker 0x7ac0; restored spill
    at 0x2010 appears in the TB's sparse lane dump as 01 02 03 04
    (lanes +0/+4/+8/+12; contiguous bytes are 01 00 00 25 ...)."""
    p = []
    emit = p.append
    _m6_seed_blocks(p)
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))  # VS=Dirty (Linux enable)
    # Establish the state to be saved (e8,m8 ta/ma, vl=128)
    emit(addi(t0, x0, 128))
    emit(vsetvli(x0, t0, vt(0, 3)))            # arms TB vset_dirty_seen
    li(p, a5, 0x2400)
    for v in (0, 8, 16, 24):
        emit(vle8(v, a5))
        if v != 24:
            emit(add(a5, a5, t0))
    emit(addi(t1, x0, 0x11)); emit(csrw(VSTART, t1))
    emit(addi(t1, x0, 5));     emit(csrw(VCSR, t1))
    # Save CSRs into s0..s4 (runs before the Linux copy vsetvli)
    emit(csrr(s0, VSTART)); emit(csrr(s1, VTYPE)); emit(csrr(s2, VLADDR))
    emit(csrr(s3, VCSR));   emit(csrr(s4, VLENB))
    emit(addi(s5, x0, 0))
    for reg, val in ((s0, 0x11), (s1, 0xc3), (s2, 128),
                     (s3, 5), (s4, 16)):
        _m6_check(p, reg, val, s5)
    # Linux register save.  Clobber t0 first so missing rd writeback is
    # observable (the sequence's pointer step depends on t0=128).
    emit(addi(t0, x0, 7))
    emit(vsetvli(t0, x0, vt(0, 3)))            # rd!=x0, rs1=x0 -> t0=128
    li(p, a1, 0x1000)
    for v in (0, 8, 16, 24):
        emit(vse8(v, a1))
        if v != 24:
            emit(add(a1, a1, t0))
    emit(FENCE_IORW)
    # Clobber all 32 registers from the zero block
    li(p, a5, 0x2600)
    for v in (0, 8, 16, 24):
        emit(vle8(v, a5))
        if v != 24:
            emit(add(a5, a5, t0))
    # Linux register restore (again clobber t0 first)
    emit(addi(t0, x0, 3))
    emit(vsetvli(t0, x0, vt(0, 3)))            # t0=128
    li(p, a5, 0x1000)
    for v in (0, 8, 16, 24):
        emit(vle8(v, a5))
        if v != 24:
            emit(add(a5, a5, t0))
    # Spill restored registers for external inspection / local compare
    li(p, a3, 0x2010)
    for v in (0, 8, 16, 24):
        emit(vse8(v, a3))
        if v != 24:
            emit(add(a3, a3, t0))
    emit(FENCE_IORW)
    # Linux CSR restore order: vsetvl clears vstart; then vstart and vcsr
    emit(vsetvl(x0, s2, s1))                   # saved_vl, saved_vtype
    emit(csrw(VSTART, s0))
    emit(csrw(VCSR, s3))
    # Check restored CSRs (s5 accumulates mismatches)
    emit(csrr(t3, VSTART)); _m6_check(p, t3, 0x11, s5)
    emit(csrr(t3, VTYPE));  _m6_check(p, t3, 0xc3, s5)
    emit(csrr(t3, VLADDR)); _m6_check(p, t3, 128, s5)
    emit(csrr(t3, VCSR));   _m6_check(p, t3, 5, s5)
    emit(csrr(t3, VLENB));  _m6_check(p, t3, 16, s5)
    # Compare all 512 restored bytes with the original source
    li(p, a0, 0x2400); li(p, a3, 0x2010); li(p, t2, 0x2600)
    _m6_verify(p, a0, a3, t2, s5)
    # Signature: restored vstart, restored vtype low word, mismatch, marker
    li(p, a2, 0x3000)
    emit(csrr(t3, VSTART)); emit(sw(t3, a2, 0))
    emit(csrr(t3, VTYPE));  emit(sw(t3, a2, 4))
    _m6_fold_acc(p, s5)
    emit(sw(s5, a2, 8))
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 12))
    # Linux disable VS
    li(p, t0, 0x600); emit(csrc(SSTATUS, t0))
    emit(jal(x0, 0))
    return p


def m6whole():
    """2e5: alternative whole-register context save/restore via
    vl8re8/vs8r (nf=111, lumop/sumop 01000) at v0/v8/v16/v24.  Whole forms
    ignore vtype/vl: run with e32,m1 vl=4, vstart=0, save and restore all
    512 bytes, verify all words and that vstart/vtype/vl stayed 0/0xd0/4."""
    p = []
    emit = p.append
    _m6_seed_blocks(p)
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    emit(addi(t0, x0, 4))
    emit(vsetvli(x0, t0, vt(2, 0)))            # e32,m1 vl=4; arms TB
    li(p, a5, 0x2400)
    for v in (0, 8, 16, 24):
        emit(vle8(v, a5) | (7 << 29) | (8 << 20))  # vl8re8.v
        emit(addi(a5, a5, 128))
    li(p, a5, 0x1000)
    for v in (0, 8, 16, 24):
        emit(vse8(v, a5) | (7 << 29) | (8 << 20))  # vs8r.v
        emit(addi(a5, a5, 128))
    emit(FENCE_IORW)
    li(p, a5, 0x2600)
    for v in (0, 8, 16, 24):
        emit(vle8(v, a5) | (7 << 29) | (8 << 20))
        emit(addi(a5, a5, 128))
    li(p, a5, 0x1000)
    for v in (0, 8, 16, 24):
        emit(vle8(v, a5) | (7 << 29) | (8 << 20))
        emit(addi(a5, a5, 128))
    li(p, a5, 0x2010)
    for v in (0, 8, 16, 24):
        emit(vse8(v, a5) | (7 << 29) | (8 << 20))
        emit(addi(a5, a5, 128))
    emit(FENCE_IORW)
    emit(addi(s5, x0, 0))
    emit(csrr(t3, VSTART)); _m6_check(p, t3, 0, s5)
    emit(csrr(t3, VTYPE));  _m6_check(p, t3, 0xd0, s5)
    emit(csrr(t3, VLADDR)); _m6_check(p, t3, 4, s5)
    li(p, a0, 0x2400); li(p, a3, 0x2010); li(p, t2, 0x2600)
    _m6_verify(p, a0, a3, t2, s5)
    li(p, a2, 0x3000)
    emit(csrr(t3, VSTART)); emit(sw(t3, a2, 0))
    emit(csrr(t3, VTYPE));  emit(sw(t3, a2, 4))
    _m6_fold_acc(p, s5)
    emit(sw(s5, a2, 8))
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 12))
    li(p, t0, 0x600); emit(csrc(SSTATUS, t0))
    emit(jal(x0, 0))
    return p



def m6ctx_ab():
    """2e5-review: two genuinely different vector contexts A and B.
    A: VRF Pattern A (0x2400), e32/m2, vl=5, vstart=3, vxrm=1, vxsat=1
       (vtype 0xD1, vcsr 3).
    B: VRF Pattern B (0x2800), e16/m4, vl=23, vstart=7, vxrm=2, vxsat=0
       (vtype 0xCA, vcsr 4).
    Both are saved with the Linux standard e8/m8 spill/restore sequence,
    restored in Linux order, and verified by spilling all 512 bytes of
    restored VRF and comparing against their own pattern source.  Sig:
    restored B vstart, B vtype low word, mismatch (both halves folded), marker;
    dst2010 shows spill A lanes (01 02 03 04)."""
    p = []
    emit = p.append
    _m6_seed_pattern_ab(p)
    emit(FENCE_IORW)
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))   # VS Dirty
    emit(addi(t0, x0, 128)); emit(vsetvli(x0, t0, vt(0, 3)))
    # load Pattern A into all 512 bytes (temp e8/m8, vl=128)
    li(p, a5, 0x2400)
    for v in (0, 8, 16, 24):
        emit(vle8(v, a5))
        if v != 24:
            emit(add(a5, a5, t0))
    # establish Context A
    emit(addi(t0, x0, 5)); emit(vsetvli(x0, t0, vt(2, 1)))   # e32/m2, vl=5
    emit(addi(t0, x0, 3)); emit(csrw(VSTART, t0))
    emit(addi(t0, x0, 3)); emit(csrw(VCSR, t0))             # vxrm=1 vxsat=1
    emit(csrr(s0, VSTART)); emit(csrr(s1, VTYPE))
    emit(csrr(s2, VLADDR)); emit(csrr(s3, VCSR))
    # save Context A with Linux temp e8/m8 (rd writeback check)
    emit(addi(t0, x0, 7)); emit(vsetvli(t0, x0, vt(0, 3)))
    li(p, a1, 0x1000)
    for v in (0, 8, 16, 24):
        emit(vse8(v, a1))
        if v != 24:
            emit(add(a1, a1, t0))
    emit(FENCE_IORW)
    # load Pattern B (still temp e8/m8)
    li(p, a5, 0x2800)
    for v in (0, 8, 16, 24):
        emit(vle8(v, a5))
        if v != 24:
            emit(add(a5, a5, t0))
    # establish Context B
    emit(addi(t0, x0, 23)); emit(vsetvli(x0, t0, vt(1, 2)))  # e16/m4, vl=23
    emit(addi(t0, x0, 7)); emit(csrw(VSTART, t0))
    emit(addi(t0, x0, 4)); emit(csrw(VCSR, t0))              # vxrm=2 vxsat=0
    emit(csrr(s6, VSTART)); emit(csrr(s7, VTYPE))
    emit(csrr(s8, VLADDR)); emit(csrr(s9, VCSR))
    # save Context B with Linux temp e8/m8
    emit(addi(t0, x0, 5)); emit(vsetvli(t0, x0, vt(0, 3)))
    li(p, a1, 0x1200)
    for v in (0, 8, 16, 24):
        emit(vse8(v, a1))
        if v != 24:
            emit(add(a1, a1, t0))
    emit(FENCE_IORW)
    emit(addi(s5, x0, 0))
    # restore Context A (Linux order): temp e8/m8 load, spill, verify VRF, then CSRs
    emit(addi(t0, x0, 128)); emit(vsetvli(x0, t0, vt(0, 3)))
    li(p, a5, 0x1000)
    for v in (0, 8, 16, 24):
        emit(vle8(v, a5))
        if v != 24:
            emit(add(a5, a5, t0))
    li(p, a3, 0x2010)
    for v in (0, 8, 16, 24):
        emit(vse8(v, a3))
        if v != 24:
            emit(add(a3, a3, t0))
    emit(FENCE_IORW)
    li(p, a0, 0x2400); li(p, a3, 0x2010); li(p, t2, 0x2600)
    _m6_verify(p, a0, a3, t2, s5)
    emit(vsetvl(x0, s2, s1)); emit(csrw(VSTART, s0)); emit(csrw(VCSR, s3))
    emit(csrr(t3, VSTART)); _m6_check(p, t3, 0x3, s5)
    emit(csrr(t3, VTYPE));  _m6_check(p, t3, 0xD1, s5)
    emit(csrr(t3, VLADDR)); _m6_check(p, t3, 5, s5)
    emit(csrr(t3, VCSR));   _m6_check(p, t3, 3, s5)
    # restore Context B: temp e8/m8 load, spill B to 0x2a00, compare Pattern B
    emit(addi(t0, x0, 128)); emit(vsetvli(x0, t0, vt(0, 3)))
    li(p, a5, 0x1200)
    for v in (0, 8, 16, 24):
        emit(vle8(v, a5))
        if v != 24:
            emit(add(a5, a5, t0))
    li(p, a3, 0x2a00)
    for v in (0, 8, 16, 24):
        emit(vse8(v, a3))
        if v != 24:
            emit(add(a3, a3, t0))
    emit(FENCE_IORW)
    li(p, a0, 0x2800); li(p, a3, 0x2a00); li(p, t2, 0x2a00)
    _m6_verify(p, a0, a3, t2, s5)
    emit(vsetvl(x0, s8, s7)); emit(csrw(VSTART, s6)); emit(csrw(VCSR, s9))
    emit(csrr(t3, VSTART)); _m6_check(p, t3, 0x7, s5)
    emit(csrr(t3, VTYPE));  _m6_check(p, t3, 0xCA, s5)
    emit(csrr(t3, VLADDR)); _m6_check(p, t3, 23, s5)
    emit(csrr(t3, VCSR));   _m6_check(p, t3, 4, s5)
    # signature
    li(p, a2, 0x3000)
    emit(csrr(t3, VSTART)); emit(sw(t3, a2, 0))
    emit(csrr(t3, VTYPE));  emit(sw(t3, a2, 4))
    _m6_fold_acc(p, s5)
    emit(sw(s5, a2, 8))
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 12))
    li(p, t0, 0x600); emit(csrc(SSTATUS, t0))
    emit(jal(x0, 0))
    return p

def m6vsetx0():
    """2e5: vset AVL/writeback edge forms.  t0 from `vsetvli t0,x0,e8,m8`
    is 128 (rs1=x0, rd!=x0); `vsetvl t2,x0,x0` is 16 (VLMAX e8,m1);
    `vsetivli t1,5,e8,m1` is 5 (rd writeback); `vsetvli x0,x0,e8,m1` keeps
    current vl=5 after the vsetivli."""
    p = []
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))  # VS Dirty
    emit(addi(t0, x0, 7))                       # clobber rd before vset
    emit(vsetvli(t0, x0, vt(0, 3)))            # t0=128, arming vset
    li(p, a2, 0x3000)
    emit(sw(t0, a2, 0))
    emit(vsetvl(t2, x0, x0))                   # rd!=x0, rs1=x0 -> VLMAX=16
    emit(sw(t2, a2, 4))
    emit(vsetivli(t1, 5, vt(0, 0)))            # rd=5, vl=5 e8,m1
    emit(sw(t1, a2, 8))
    emit(vsetvli(x0, x0, vt(0, 0)))            # rs1=x0,rd=x0 -> keep vl=5
    emit(csrr(t3, VLADDR))
    emit(sw(t3, a2, 12))
    li(p, a4, 0x2010); li(p, t3, 0x7ac0); emit(sw(t3, a4, 0))
    emit(jal(x0, 0))
    return p


def m6csr():
    """2e5: VS transitions and CSR aliasing.  mstatus=0x200 readback (VS
    Initial); csrs sstatus,0x600 -> VS Dirty (0x600); vsetivli t1,5,e8,m1
    (rd=5); VCSR=5; VS Clean (0x400) + csrw vxrm,2 -> VS Dirty; VS Initial
    + csrw vcsr,5 -> Dirty; vector CSR read keeps Clean; vector load and
    store completions from Clean set Dirty; VCSR/VXRM/VXSAT/VLENB/VL/VTYPE
    readbacks; final disable clears VS.  Sig: mstr=0x200, mstr=0x600,
    vcsr=5, mismatch=0; marker dst2010."""
    p = []
    emit = p.append
    li(p, a2, 0x3000)
    li(p, t0, 0x200); emit(csrw(MSTATUS, t0))
    emit(csrr(t3, MSTATUS)); emit(sw(t3, a2, 0))
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    emit(csrr(t3, MSTATUS)); emit(sw(t3, a2, 4))
    emit(addi(s5, x0, 0))
    # vsetivli writeback and TB vset_dirty_seen
    emit(vsetivli(t1, 5, vt(0, 0)))
    _m6_check(p, t1, 5, s5)
    # Clean -> Dirty on vxrm write
    li(p, t0, 0x400); emit(csrw(MSTATUS, t0))
    emit(csrr(t3, MSTATUS)); _m6_check(p, t3, 0x400, s5)
    emit(addi(t3, x0, 2)); emit(csrw(VXRM, t3))
    emit(csrr(t3, MSTATUS)); _m6_check(p, t3, 0x600, s5)
    # Initial -> Dirty on vcsr write
    li(p, t0, 0x200); emit(csrw(MSTATUS, t0))
    emit(addi(t3, x0, 5)); emit(csrw(VCSR, t3))
    emit(csrr(t3, MSTATUS)); _m6_check(p, t3, 0x600, s5)
    # CSR read leaves Clean alone
    li(p, t0, 0x400); emit(csrw(MSTATUS, t0))
    emit(csrr(t3, VCSR))
    emit(csrr(t3, MSTATUS)); _m6_check(p, t3, 0x400, s5)
    # Vector load completion from Clean sets Dirty
    li(p, t0, 0x400); emit(csrw(MSTATUS, t0))
    li(p, a0, 0x2400)
    emit(vle8(8, a0))
    emit(csrr(t3, MSTATUS)); _m6_check(p, t3, 0x600, s5)
    # Vector store completion from Clean sets Dirty
    li(p, t0, 0x400); emit(csrw(MSTATUS, t0))
    li(p, a1, 0x2500)
    emit(vse8(8, a1))
    emit(csrr(t3, MSTATUS)); _m6_check(p, t3, 0x600, s5)
    # Alias/value readbacks
    emit(csrr(t3, VXRM));  _m6_check(p, t3, 2, s5)
    emit(csrr(t3, VXSAT)); _m6_check(p, t3, 1, s5)
    emit(csrr(t3, VCSR));  _m6_check(p, t3, 5, s5)
    emit(csrr(t3, VLENB)); _m6_check(p, t3, 16, s5)
    emit(csrr(t3, VLADDR)); _m6_check(p, t3, 5, s5)
    emit(csrr(t3, VTYPE)); _m6_check(p, t3, 0xc0, s5)
    emit(csrr(t4, VCSR)); emit(sw(t4, a2, 8))
    emit(sw(s5, a2, 12))
    li(p, a4, 0x2010); li(p, t3, 0x7ac0); emit(sw(t3, a4, 0))
    # Final disable: clear VS (expected mstatus 0 after last 0x400 + csrc)
    li(p, t0, 0x600); emit(csrc(SSTATUS, t0))
    emit(jal(x0, 0))
    return p


def m6vsoff():
    """2e5: vector instruction with VS=Off traps cause2, mtval=instruction,
    and leaves vstart=3 unchanged.  Arms TB with a legal vsetvli while VS is
    enabled, then clears VS before the faulting vle8; the handler re-enables
    VS (VS=Initial) to read vstart, records cause/mepc/mtval/vstart and
    skips the instruction; VS is cleared again for the final state."""
    p = []
    emit, mtvec_slot = _m4_preamble(p, deny=False)  # VS Dirty + TB armed
    emit(addi(t0, x0, 3)); emit(csrw(VSTART, t0))
    li(p, t0, 0x600); emit(csrc(SSTATUS, t0))       # VS Off
    dot = len(p)
    emit(vle8(8, a0))                               # must trap
    li(p, t0, 0x200); emit(csrw(MSTATUS, t0))       # VS Initial to read CSR
    emit(csrr(t0, VSTART)); emit(sw(t0, a2, 12))
    li(p, t0, 0x600); emit(csrc(SSTATUS, t0))
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    handler = len(p)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, a2, 0))
    emit(csrr(t0, MEPC));   emit(sw(t0, a2, 4))
    emit(csrr(t0, MTVAL));  emit(sw(t0, a2, 8))
    emit(csrr(t0, MEPC)); emit(addi(t0, t0, 4)); emit(csrw(MEPC, t0))
    emit(MRET); emit(jal(x0, 0))
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def m6vsoffcsr():
    """2e5: vector CSR access with VS=Off traps cause2; handler re-enables
    VS to observe preserved vstart=3; instruction is csrr t4, vl."""
    p = []
    emit, mtvec_slot = _m4_preamble(p, deny=False)
    emit(addi(t0, x0, 3)); emit(csrw(VSTART, t0))
    li(p, t0, 0x600); emit(csrc(SSTATUS, t0))       # VS Off
    dot = len(p)
    emit(csrr(t4, VLADDR))                          # vector CSR read traps
    li(p, t0, 0x200); emit(csrw(MSTATUS, t0))
    emit(csrr(t0, VSTART)); emit(sw(t0, a2, 12))
    li(p, t0, 0x600); emit(csrc(SSTATUS, t0))
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    handler = len(p)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, a2, 0))
    emit(csrr(t0, MEPC));   emit(sw(t0, a2, 4))
    emit(csrr(t0, MTVAL));  emit(sw(t0, a2, 8))
    emit(csrr(t0, MEPC)); emit(addi(t0, t0, 4)); emit(csrw(MEPC, t0))
    emit(MRET); emit(jal(x0, 0))
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def m6rocsr():
    """2e5: writing RO VLENB with VS Clean traps cause2, leaves vstart=3
    (readable because VS Clean is not Off) and keeps VS Clean; handler skips
    the CSR write.  Sig: cause, mepc, mtval=csrw word, vstart=3."""
    p = []
    emit, mtvec_slot = _m4_preamble(p, deny=False)  # VS Dirty + TB armed
    emit(addi(t0, x0, 3)); emit(csrw(VSTART, t0))
    li(p, t0, 0x400); emit(csrw(MSTATUS, t0))       # VS Clean
    li(p, t0, 0x1234)
    dot = len(p)
    emit(csrw(VLENB, t0))                           # RO CSR write traps
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    handler = len(p)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, a2, 0))
    emit(csrr(t0, MEPC));   emit(sw(t0, a2, 4))
    emit(csrr(t0, MTVAL));  emit(sw(t0, a2, 8))
    emit(csrr(t0, VSTART)); emit(sw(t0, a2, 12))
    emit(csrr(t0, MEPC)); emit(addi(t0, t0, 4)); emit(csrw(MEPC, t0))
    emit(MRET); emit(jal(x0, 0))
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def m6holdcsr():
    """2e5: a CSR write immediately behind a faulting vector load sits in
    EX1 through rvv_lsu_freeze and must not commit before the trap.  vcsr is
    cleared, vle32 at 0x7ff8 faults at element 2 (0x8000); the following
    `csrw vcsr,5` must still be held.  Handler records cause/mepc/mtval and
    VCSR (must be 0), skips both via mepc+8; marker dst2010."""
    p = []
    emit, mtvec_slot = _m4_preamble(p)              # deny page 0x8000
    li(p, a3, 0x7ff8)
    li(p, t0, 0x11111111); emit(sw(t0, a3, 0))
    li(p, t0, 0x22222222); emit(sw(t0, a3, 4))
    emit(csrw(VCSR, x0))                            # vcsr = 0
    emit(addi(t1, x0, 5))                           # value for held write
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))  # e32,m1 vl4
    li(p, a0, 0x7ff8)
    emit(FENCE_IORW)
    dot = len(p)
    emit(vle32_m(8, a0, vm=1))                      # faults at element 2
    emit(csrw(VCSR, t1))                            # held behind freeze
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    handler = len(p)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, a2, 0))
    emit(csrr(t0, MEPC));   emit(sw(t0, a2, 4))
    emit(csrr(t0, MTVAL));  emit(sw(t0, a2, 8))
    emit(csrr(t0, VCSR));   emit(sw(t0, a2, 12))
    emit(csrr(t0, MEPC)); emit(addi(t0, t0, 8)); emit(csrw(MEPC, t0))
    emit(MRET); emit(jal(x0, 0))
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def m6csrrace():
    """2e5: vector memory completion immediately followed by CSR writes.
    vstart is pre-set to 3, so the load's completion clears it through the
    separate VSTART data path in the same window in which the held
    `csrw vxrm,2` / `csrw vcsr,5` commit.  The shared-data mux this replaces
    would have overwritten vxrm/vcsr with the zeroing vstart data.  Sig:
    vstart=0, vxrm=2, vcsr=5, marker 0x7ac0."""
    p = []
    emit = p.append
    li(p, a2, 0x3000)
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    emit(addi(t0, x0, 16)); emit(vsetvli(x0, t0, vt(0, 0)))  # arm TB
    emit(csrw(VCSR, x0))                            # clear vcsr
    emit(addi(t0, x0, 3)); emit(csrw(VSTART, t0))   # nonzero resume point
    li(p, a0, 0x2400)
    emit(addi(t1, x0, 2)); emit(addi(t2, x0, 5))
    emit(vle8(8, a0))                               # walk completes, vstart->0
    emit(csrw(VXRM, t1))                            # immediately held
    emit(csrw(VCSR, t2))
    emit(csrr(t3, VSTART)); emit(sw(t3, a2, 0))
    emit(csrr(t3, VXRM));   emit(sw(t3, a2, 4))
    emit(csrr(t3, VCSR));   emit(sw(t3, a2, 8))
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 12))
    emit(jal(x0, 0))
    return p


def m6vsetvl():
    """2e5: dynamic vsetvl sets a reserved vtype (vill=1, vl=0) on the
    instruction immediately before a vtype-dependent vector load; without
    the front-end flush the load might decode under the old legal vtype
    instead of trapping.  Handler records cause2, mepc, mtval=vle8 word,
    vstart=0."""
    p = []
    emit, mtvec_slot = _m4_preamble(p, deny=False)  # VS Dirty + TB armed
    emit(addi(t1, x0, 4))
    emit(addi(t2, x0, 0x1f))                        # e64/mf2 -> vill
    emit(vsetvl(x0, t1, t2))
    dot = len(p)
    emit(vle8(8, a0))                               # must trap under vill
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    handler = len(p)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, a2, 0))
    emit(csrr(t0, MEPC));   emit(sw(t0, a2, 4))
    emit(csrr(t0, MTVAL));  emit(sw(t0, a2, 8))
    emit(csrr(t0, VSTART)); emit(sw(t0, a2, 12))
    emit(csrr(t0, MEPC)); emit(addi(t0, t0, 4)); emit(csrw(MEPC, t0))
    emit(MRET); emit(jal(x0, 0))
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def m6vill():
    """2e5: save/restore a vill context via full XLEN vtype.  Sets reserved
    vtype 0xDF (e64/mf2), saves VTYPE in s1, sets legal e8,m1 vl5, then
    restores with `vsetvl x0, saved_vl(=0), saved_vtype(=vill)` and checks
    VTYPE high word 0x80000000, VL=0 and full-64 equality mismatch=0."""
    p = []
    emit, mtvec_slot = _m4_preamble(p, deny=False)  # arms TB, VS Dirty
    emit(addi(t1, x0, 1))
    emit(vsetvli(x0, t1, vt(3, 7)))                 # reserved -> vill, vl0
    emit(csrr(s1, VTYPE))
    emit(csrr(s2, VLADDR))                          # saved vl = 0
    emit(addi(t5, x0, 5))
    emit(vsetvli(x0, t5, vt(0, 0)))                 # legal e8,m1 vl5
    emit(vsetvl(x0, s2, s1))                        # restore vill context
    emit(addi(s5, x0, 0))
    emit(csrr(t3, VTYPE))
    emit(srli(t4, t3, 32))
    emit(xor_(t3, t3, s1))
    emit(or_(s5, s5, t3))
    emit(csrr(t3, VLADDR)); _m6_check(p, t3, 0, s5)
    li(p, a2, 0x3000)
    emit(csrr(t3, VTYPE)); emit(srli(t4, t3, 32)); emit(sw(t4, a2, 0))
    emit(csrr(t3, VLADDR)); emit(sw(t3, a2, 4))
    emit(sw(s5, a2, 8))
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 12))
    emit(jal(x0, 0))
    _m4_handler(p, mtvec_slot, skip=4)
    return p



def _m6_check_mem(p, base, off, val, acc):
    p.append(lw(t3, base, off))
    _m6_check(p, t3, val, acc)


def m6alignld():
    """2e5: P0-4 naturally aligned but not 8-byte aligned bases.  e32/m1
    vl=4 `vle32` at 0x2404, e16/m1 vl=8 `vle16` at 0x2402 and e8/m1 vl=8
    `vle8` at 0x2401 each load the right elements (the element walk path),
    spill them to aligned 0x2010/0x2020/0x2030 and verify every word."""
    p = []
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))   # e32,m1 vl4
    li(p, a0, 0x2400)
    for i, v in enumerate([0x11111111, 0x22222222, 0x33333333,
                           0x44444444, 0x55555555]):
        li(p, t0, v); emit(sw(t0, a0, 4 * i))
    emit(FENCE_IORW)
    emit(addi(s5, x0, 0))
    # vle32 at 0x2404 (e32 aligned, not doubleword aligned)
    li(p, a1, 0x2404)
    emit(vle32_m(8, a1, vm=1))
    li(p, a2, 0x2010); emit(vse32_m(8, a2, vm=1))
    emit(FENCE_IORW)
    for i, v in enumerate([0x22222222, 0x33333333, 0x44444444, 0x55555555]):
        _m6_check_mem(p, a2, 4 * i, v, s5)
    # vle16 at 0x2402 (e16 aligned, not doubleword aligned)
    emit(addi(t0, x0, 8)); emit(vsetvli(x0, t0, vt(1, 0)))   # e16,m1 vl8
    li(p, a1, 0x2402); emit(vle16(16, a1))
    li(p, a3, 0x2020); emit(vse16_m(16, a3, vm=1))
    emit(FENCE_IORW)
    for i, v in enumerate([0x22221111, 0x33332222, 0x44443333, 0x55554444]):
        _m6_check_mem(p, a3, 4 * i, v, s5)
    # vle8 at 0x2401 (e8 aligned, not doubleword aligned)
    emit(addi(t0, x0, 8)); emit(vsetvli(x0, t0, vt(0, 0)))   # e8,m1 vl8
    li(p, a1, 0x2401); emit(vle8(24, a1))
    li(p, a4, 0x2030); emit(vse8(24, a4))
    emit(FENCE_IORW)
    _m6_check_mem(p, a4, 0, 0x22111111, s5)
    _m6_check_mem(p, a4, 4, 0x33222222, s5)
    li(p, a5, 0x3000)
    emit(sw(s5, a5, 0))
    li(p, t3, 0x22222222); emit(sw(t3, a5, 4))
    li(p, t3, 0x55555555); emit(sw(t3, a5, 8))
    li(p, t3, 0x7ac0); emit(sw(t3, a5, 12))
    emit(jal(x0, 0))
    return p


def m6alignst():
    """2e5: P0-4 naturally aligned but not 8-byte aligned vector store.
    `vse32` at 0x2404 writes exactly 0x2404..0x2413 inside a line whose
    0x2400 and 0x2414 words are pre-filled 0xaaaaaaaa and must stay intact."""
    p = []
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))   # e32,m1 vl4
    li(p, a0, 0x2500)
    for i, v in enumerate([0x66666666, 0x77777777, 0x88888888, 0x99999999]):
        li(p, t0, v); emit(sw(t0, a0, 4 * i))
    li(p, a1, 0x2400); li(p, t0, 0xaaaaaaaa)
    for i in range(6):
        emit(sw(t0, a1, 4 * i))
    emit(FENCE_IORW)
    emit(vle32_m(8, a0, vm=1))
    emit(addi(a2, a1, 4))
    emit(vse32_m(8, a2, vm=1))
    emit(FENCE_IORW)
    emit(addi(s5, x0, 0))
    _m6_check_mem(p, a1, 0, 0xaaaaaaaa, s5)
    for i, v in enumerate([0x66666666, 0x77777777, 0x88888888, 0x99999999]):
        _m6_check_mem(p, a2, 4 * i, v, s5)
    _m6_check_mem(p, a1, 0x14, 0xaaaaaaaa, s5)
    li(p, a5, 0x3000)
    emit(sw(s5, a5, 0))
    emit(lw(t3, a2, 0)); emit(sw(t3, a5, 4))
    emit(lw(t3, a2, 12)); emit(sw(t3, a5, 8))
    li(p, t3, 0x7ac0); emit(sw(t3, a5, 12))
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    return p


def _m6_misalign_row(base, store):
    p = []
    emit, mtvec_slot = _m4_preamble(p, deny=False)
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))   # e32,m1 vl4
    li(p, a0, base)
    emit(FENCE_IORW)
    if store:
        emit(vse32_m(8, a0, vm=1))
    else:
        emit(vle32_m(8, a0, vm=1))
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    handler = len(p)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, a2, 0))
    emit(csrr(t0, MEPC));   emit(sw(t0, a2, 4))
    emit(csrr(t0, MTVAL));  emit(sw(t0, a2, 8))
    emit(csrr(t0, VSTART)); emit(sw(t0, a2, 12))
    emit(csrr(t0, MEPC)); emit(addi(t0, t0, 4)); emit(csrw(MEPC, t0))
    emit(MRET); emit(jal(x0, 0))
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def m6misalign():
    """2e5: P0-3/P0-4 positive control -- e32 unit-stride load at 0x2401 is
    not naturally aligned, so the element-walk AG check must trap cause 4
    with mtval=0x2401 and vstart 0 instead of walking.  Sig: cause, mepc,
    mtval, vstart; dst2010 marker."""
    return _m6_misalign_row(0x2401, False)


def m6misst():
    """2e5: e32 unit-stride store at 0x2403 traps cause 6, mtval=0x2403,
    vstart 0.  Sig: cause, mepc, mtval, vstart; dst2010 marker."""
    return _m6_misalign_row(0x2403, True)


def m6dchit():
    """2e5: P0-2 D-cache enabled (MHCR.DE=1) vector hit/miss.  The first
    `vle32` at 0x2400 misses and installs the line, the second hits; both
    spills verify equal to the seed, MHCR reads back 0x10a, mismatch 0.
    dst2010 lanes expose 11 22 33 44."""
    p = []
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))   # e32,m1 vl4
    li(p, a0, 0x2400)
    for i, v in enumerate([0x11111111, 0x22222222, 0x33333333, 0x44444444]):
        li(p, t0, v); emit(sw(t0, a0, 4 * i))
    emit(FENCE_IORW)
    li(p, t0, 2); emit(csrw(0x7c1, t0))       # MHCR.DE=1
    emit(csrr(s1, 0x7c1))
    emit(addi(s5, x0, 0))
    _m6_check(p, s1, 0x10a, s5)
    emit(vle32_m(8, a0, vm=1))                # miss, line fill
    li(p, a1, 0x2010); emit(vse32_m(8, a1, vm=1))
    emit(vle32_m(16, a0, vm=1))               # hit
    li(p, a2, 0x2020); emit(vse32_m(16, a2, vm=1))
    emit(FENCE_IORW)
    for i, v in enumerate([0x11111111, 0x22222222, 0x33333333, 0x44444444]):
        _m6_check_mem(p, a1, 4 * i, v, s5)
        _m6_check_mem(p, a2, 4 * i, v, s5)
    li(p, a3, 0x3000)
    emit(sw(s5, a3, 0))
    emit(sw(s1, a3, 4))
    emit(lw(t3, a1, 0)); emit(sw(t3, a3, 8))
    li(p, t3, 0x7ac0); emit(sw(t3, a3, 12))
    emit(jal(x0, 0))
    return p


def m6dcfwd():
    """2e5: P0-2 D-cache coherence/STB forwarding and FP same-line traffic.
    With MHCR.DE=1: scalar store (no fence) is seen by an immediate vector
    load; a vector store is seen by an immediate scalar load; an FP fld/fsd
    round-trip inside the same 0x2400 line is correct; mismatch 0.
    Sig: mismatch, s2 (0x77777777), s4 (0x88888888), marker."""
    p = []
    emit = p.append
    li(p, t0, 0x6600); emit(csrw(MSTATUS, t0))  # FS=3, VS=Dirty
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))
    li(p, a0, 0x2400)
    for i, v in enumerate([0x11111111, 0x22222222, 0x33333333, 0x44444444]):
        li(p, t0, v); emit(sw(t0, a0, 4 * i))
    emit(FENCE_IORW)
    li(p, t0, 2); emit(csrw(0x7c1, t0))
    emit(addi(s5, x0, 0))
    emit(vle32_m(8, a0, vm=1))                 # miss/fill
    li(p, a1, 0x2010); emit(vse32_m(8, a1, vm=1))
    # scalar store without fence -> vector load same line
    li(p, t0, 0x77777777); emit(sw(t0, a0, 4))
    emit(vle32_m(16, a0, vm=1))
    li(p, a2, 0x2020); emit(vse32_m(16, a2, vm=1))
    # vector store without fence -> scalar loads
    emit(vse32_m(16, a0, vm=1))
    emit(lw(s1, a0, 0)); emit(lw(s2, a0, 4))
    # scalar store without fence -> vector load -> spill -> scalar load
    li(p, t0, 0x88888888); emit(sw(t0, a0, 8))
    emit(vle32_m(24, a0, vm=1))
    li(p, a3, 0x2030); emit(vse32_m(24, a3, vm=1))
    emit(lw(s3, a0, 0)); emit(lw(s4, a0, 8))
    # FP doubleword round-trip inside the same line (0x2438)
    emit(fld(0, a0, 0)); emit(fsd(0, a0, 0x38))
    emit(FENCE_IORW)
    _m6_check(p, s1, 0x11111111, s5)
    _m6_check(p, s2, 0x77777777, s5)
    _m6_check(p, s4, 0x88888888, s5)
    _m6_check_mem(p, a3, 8, 0x88888888, s5)
    _m6_check_mem(p, a0, 0x38, 0x11111111, s5)
    _m6_check_mem(p, a0, 0x3c, 0x77777777, s5)
    li(p, a5, 0x3000)
    emit(sw(s5, a5, 0))
    emit(sw(s2, a5, 4))
    emit(sw(s4, a5, 8))
    li(p, t3, 0x7ac0); emit(sw(t3, a5, 12))
    emit(jal(x0, 0))
    return p


def m6dcevict():
    """2e5: P0-2 D-cache dirty eviction.  A dirty vector-store line at
    0x2400 is forced out by five aliases sharing its set/bank (0x6400,
    0xa400, 0xe400, 0x12400, 0x16400); the reload sees the new words and
    mismatch 0.  dst2010 lanes expose 5a 6b 7c 8d."""
    p = []
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))
    li(p, a0, 0x2400); li(p, a1, 0x2500)
    old = [0x11111111, 0x22222222, 0x33333333, 0x44444444]
    new = [0x5a5a5a5a, 0x6b6b6b6b, 0x7c7c7c7c, 0x8d8d8d8d]
    for i, (ov, nv) in enumerate(zip(old, new)):
        li(p, t0, ov); emit(sw(t0, a0, 4 * i))
        li(p, t0, nv); emit(sw(t0, a1, 4 * i))
    emit(FENCE_IORW)
    li(p, t0, 2); emit(csrw(0x7c1, t0))
    emit(vle32_m(8, a0, vm=1))
    emit(vle32_m(16, a1, vm=1))
    emit(vse32_m(16, a0, vm=1))               # dirty 0x2400
    emit(FENCE_IORW)
    for addr in (0x6400, 0xa400, 0xe400, 0x12400, 0x16400):
        li(p, a2, addr)
        emit(vle32_m(24, a2, vm=1))
        emit(FENCE_IORW)
    li(p, a0, 0x2400)
    emit(vle32_m(24, a0, vm=1))               # miss after eviction
    li(p, a2, 0x2010); emit(vse32_m(24, a2, vm=1))
    emit(FENCE_IORW)
    emit(addi(s5, x0, 0))
    for i, nv in enumerate(new):
        _m6_check_mem(p, a2, 4 * i, nv, s5)
    li(p, a3, 0x3000)
    emit(sw(s5, a3, 0))
    emit(sw(s5, a3, 4))
    emit(sw(s5, a3, 8))
    li(p, t3, 0x7ac0); emit(sw(t3, a3, 12))
    emit(jal(x0, 0))
    return p


def m6dccross():
    """2e6: D-cache ON cross-page vector fault and restart from S-mode (bare,
    satp=0).  PMP entry 0 denies 0x8000 with no lock and entry 1 allows the
    64KB low region as NAPOT RWX.  e32/m2 vl=8 from 0x7ff8: elements 0,1 load
    from the cached page 0x7000; element 2 at 0x8000 traps cause 5, mtval
    0x8000, vstart 2.  The M-mode handler records cause/mepc/mtval/vstart in
    0x3000, opens PMP entry 0, and returns to the same PC; the S-mode restart
    completes elements 2..7.  SIG3000 = cause/mepc/mtval/vstart;
    dst2010 = marker, mismatch, first and last spill low bytes."""
    p = []
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    li(p, a4, 0x7ff8)
    vals = [0x11111111, 0x22222222, 0x33333333, 0x44444444,
            0x55555555, 0x66666666, 0x77777777, 0x88888888]
    for i, v in enumerate(vals):
        li(p, t0, v)
        emit(sw(t0, a4, 4 * i))
    emit(FENCE_IORW)
    # PMP: entry 0 denies page 0x8000 (NAPOT, unlocked); entry 1 allows the
    # whole 64KB low region as NAPOT RWX so S-mode reaches code and data.
    li(p, t0, 0x2000); emit(csrw(PMPADDR0, t0))
    li(p, t0, 0x1e00); emit(csrw(0x3b1, t0))       # PMPADDR1 = base0, 64KB
    li(p, t0, 0x1f18); emit(csrw(PMPCFG0, t0))
    li(p, t0, 2); emit(csrw(MHCR, t0))             # D-cache ON
    emit(addi(t0, x0, 8)); emit(vsetvli(x0, t0, vt(2, 1)))  # e32,m2 vl=8
    mtvec_slot = len(p); p.extend([0, 0, 0])
    # enter S-mode at the S label with MPP=S, FS/VS bits kept
    li(p, t0, 0x6a00); emit(csrw(MSTATUS, t0))
    mepc_slot = len(p); p.extend([0, 0])           # li t0,<S entry>
    emit(csrw(MEPC, t0))
    emit(MRET)
    s_start = len(p) * 4
    # S-mode body
    li(p, t1, 0x7ff8)
    emit(FENCE_IORW)
    emit(vle32_m(8, t1, vm=1))
    emit(FENCE_IORW)
    li(p, a3, 0x2020); emit(vse32_m(8, a3, vm=1))
    emit(FENCE_IORW)
    emit(addi(s5, x0, 0))
    for i, v in enumerate(vals):
        emit(lw(t3, a3, 4 * i))
        _m6_check(p, t3, v, s5)
    li(p, a2, 0x2010)
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 0))
    emit(sw(s5, a2, 4))
    emit(lw(t3, a3, 0));  emit(sw(t3, a2, 8))
    emit(lw(t3, a3, 28)); emit(sw(t3, a2, 12))
    emit(DCACHE_CALL)                              # clean dirty lines to memory
    emit(FENCE_IORW)
    emit(jal(x0, 0))
    handler = len(p)
    li(p, a2, 0x3000)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, a2, 0))
    emit(csrr(t0, MEPC));   emit(sw(t0, a2, 4))
    emit(csrr(t0, MTVAL));  emit(sw(t0, a2, 8))
    emit(csrr(t0, VSTART)); emit(sw(t0, a2, 12))
    li(p, t0, 0x1f1f); emit(csrw(PMPCFG0, t0))     # allow entry 0 too
    emit(csrw(SATP, x0))                           # write satp -> flush uTLB
    emit(MRET)
    emit(jal(x0, 0))
    # patch mepc slot (S entry) and mtvec slot (M handler)
    hi = ((s_start + 0x800) >> 12) & 0xfffff
    lo = s_start - (hi << 12)
    p[mepc_slot] = lui(t0, hi); p[mepc_slot + 1] = addi(t0, t0, lo)
    p[mtvec_slot] = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def _m6_sv39_row(user, dcache):
    """2e6: S/U-mode Sv39 3-level PTW with a cross-page load page fault and
    restart.  The L2/L1/L0 tables live at physical 0xA000/0xB000/0xC000;
    virtual pages 0..7 are identity-mapped 4KB leaves with cacheable PMA bits,
    and page 8 (VA 0x8000) is initially invalid.  e32/m2 vl=8 from 0x7ff8
    loads elements 0,1 from page 7, then faults at element 2 (VA 0x8000) with
    cause 13 and vstart 2.  The M-mode handler records the trap, writes the
    valid leaf PTE for page 8, does sfence.vma, and returns to the same PC.
    The S/U-mode restart completes elements 2..7; the restored vector is
    spilled and checked over all eight words.  The S-mode row runs with
    D-cache ON (MHCR.DE=1), exercising the PTW/dcache path and cleaning all
    dirty lines before TB sampling; the U-mode row runs with D-cache OFF and
    exercises U-mode translation/fault.  Sig 0x3000 = cause/mepc/mtval/vstart;
    dst2010 = marker, mismatch, first and last loaded low bytes."""
    p = []
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    vals = [0x11111111, 0x22222222, 0x33333333, 0x44444444,
            0x55555555, 0x66666666, 0x77777777, 0x88888888]
    # seed the two pages straddling the 0x8000 boundary
    li(p, a4, 0x7ff8)
    for i, v in enumerate(vals):
        li(p, t0, v); emit(sw(t0, a4, 4 * i))
    emit(FENCE_IORW)
    # 3-level identity page tables.  L2 root @0xA000, L1 @0xB000, L0 @0xC000
    li(p, a0, 0xA000); emit(sw(x0, a0, 4))
    li(p, t0, 0x2C01); emit(sw(t0, a0, 0))       # PTE -> 0xB000 | V
    li(p, a0, 0xB000); emit(sw(x0, a0, 4))
    li(p, t0, 0x3001); emit(sw(t0, a0, 0))       # PTE -> 0xC000 | V
    flags = 0xDF if user else 0xCF               # V R W X [U] A D
    li(p, a0, 0xC000)
    for i in range(9):
        # entry 8 is left invalid so the first walk faults on page 8
        if i == 8:
            emit(sw(x0, a0, 8 * i))
            emit(sw(x0, a0, 8 * i + 4))
        else:
            li(p, t0, ((i << 10) | flags) & 0xffffffff)
            emit(sw(t0, a0, 8 * i))
            li(p, t0, 0x78000000)                 # PMA bits[63:59]=01111
            emit(sw(t0, a0, 8 * i + 4))
    emit(FENCE_IORW)
    # PMP entry 0: allow 64KB low region as NAPOT RWX for S/U modes.
    li(p, t0, 0x1e00); emit(csrw(PMPADDR0, t0))
    li(p, t0, 0x1f);   emit(csrw(PMPCFG0, t0))
    if dcache:
        li(p, t0, 2); emit(csrw(MHCR, t0))
    mtvec_slot = len(p); p.extend([0, 0, 0])
    # enable Sv39: mode 8 in satp[63:60], root PPN = 0xA000 >> 12 = 0xA
    emit(addi(t0, x0, 8)); p.append(slli(t0, t0, 60))
    emit(addi(t1, x0, 0xA)); p.append(or_(t0, t0, t1))
    emit(csrw(SATP, t0))
    # enter S (MPP=01) or U (MPP=00); FS=3, VS=Initial remain set
    li(p, t0, 0x6200 | (0x800 if not user else 0))
    emit(csrw(MSTATUS, t0))
    mepc_slot = len(p); p.extend([0, 0])
    emit(csrw(MEPC, t0))
    emit(MRET)
    entry_idx = len(p)
    emit(addi(t0, x0, 8)); emit(vsetvli(x0, t0, vt(2, 1)))  # e32,m2 vl=8
    li(p, t1, 0x7ff8)
    emit(FENCE_IORW)
    emit(vle32_m(8, t1, vm=1))                    # faults at element 2 / 0x8000
    emit(FENCE_IORW)
    li(p, a3, 0x2020); emit(vse32_m(8, a3, vm=1))
    emit(FENCE_IORW)
    emit(addi(s5, x0, 0))
    for i, v in enumerate(vals):
        emit(lw(t3, a3, 4 * i))
        _m6_check(p, t3, v, s5)
    li(p, a2, 0x2010)
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 0))
    emit(sw(s5, a2, 4))
    emit(lw(t3, a3, 0));  emit(sw(t3, a2, 8))
    emit(lw(t3, a3, 28)); emit(sw(t3, a2, 12))
    if dcache:
        emit(DCACHE_CALL)                        # write back dirty lines for TB
    emit(FENCE_IORW)
    emit(jal(x0, 0))
    handler = len(p)
    li(p, a2, 0x3000)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, a2, 0))
    emit(csrr(t0, MEPC));   emit(sw(t0, a2, 4))
    emit(csrr(t0, MTVAL));  emit(sw(t0, a2, 8))
    emit(csrr(t0, VSTART)); emit(sw(t0, a2, 12))
    # map page 8 (physical 0x8000, identical VA/PA) with the S/U leaf flags
    li(p, a3, 0xC000 + 8 * 8)
    li(p, t0, ((8 << 10) | flags) & 0xffffffff)
    emit(sw(t0, a3, 0))
    li(p, t0, 0x78000000)
    emit(sw(t0, a3, 4))
    emit(0x12000073)                             # sfence.vma x0,x0
    emit(MRET)
    emit(jal(x0, 0))
    hi = ((entry_idx * 4 + 0x800) >> 12) & 0xfffff
    lo = entry_idx * 4 - (hi << 12)
    p[mepc_slot] = lui(t0, hi); p[mepc_slot + 1] = addi(t0, t0, lo)
    p[mtvec_slot] = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def m6sv39s():
    return _m6_sv39_row(False, True)


def m6sv39u():
    return _m6_sv39_row(True, False)


def m6dccmo():
    """2e6: D-cache clean/invalidate coverage.  Four phases with cache ON:
    (A) dirty vector line 0x2400 cleaned by MCOR=0x22;
    (B) dirty vector line 0x2480 cleaned by dcache.call;
    (C) dirty vector line 0x2500 cleaned+invalidated by dcache.ciall;
    (D) clean cached line 0x2580, overwrite memory with cache bypassed, then
        dcache.iall, and reload through the cache to observe the new words.
    Clean phases disable the cache and check physical memory against the new
    source block; the invalidate phase reloads/spills through the cache and
    checks all eight words.  Final dst2010 = marker, accumulated mismatch,
    first and last phase-D spill low bytes."""
    p = []
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    emit(addi(t0, x0, 8)); emit(vsetvli(x0, t0, vt(2, 1)))  # e32,m2 vl=8
    old_vals = [0xaaaaaaaa] * 8
    new_vals = [0x1a1a1a1a, 0x2b2b2b2b, 0x3c3c3c3c, 0x4d4d4d4d,
                0x5e5e5e5e, 0x6f6f6f6f, 0x70707070, 0x81818181]
    # seed old target lines and the source block with cache OFF
    for tgt in (0x2400, 0x2480, 0x2500, 0x2580):
        li(p, a0, tgt)
        for i, v in enumerate(old_vals):
            li(p, t0, v); emit(sw(t0, a0, 4 * i))
    li(p, a0, 0x2800)
    for i, v in enumerate(new_vals):
        li(p, t0, v); emit(sw(t0, a0, 4 * i))
    emit(FENCE_IORW)
    emit(addi(s5, x0, 0))                         # mismatch accumulator

    def en():  emit(addi(t0, x0, 2)); emit(csrw(MHCR, t0))
    def dis(): emit(addi(t0, x0, 0)); emit(csrw(MHCR, t0))
    def dirty(tgt):
        li(p, a1, tgt)
        emit(vle32_m(8, a1, vm=1))               # allocate target line (old)
        li(p, a2, 0x2800)
        emit(vle32_m(16, a2, vm=1))              # new source
        emit(vse32_m(16, a1, vm=1))              # hit -> dirty new
    def verify_mem(tgt):
        li(p, a1, tgt)
        for i, v in enumerate(new_vals):
            emit(lw(t3, a1, 4 * i))
            _m6_check(p, t3, v, s5)

    # A: MCOR clean-all (dcache clean only)
    en(); dirty(0x2400)
    li(p, t0, 0x22); emit(csrw(MCOR, t0))
    dis(); verify_mem(0x2400)
    # B: dcache.call instruction clean-all
    en(); dirty(0x2480); emit(DCACHE_CALL)
    dis(); verify_mem(0x2480)
    # C: dcache.ciall clean+invalidate
    en(); dirty(0x2500); emit(DCACHE_CIALL)
    dis(); verify_mem(0x2500)
    # D: fill clean old line, bypass-store new words, invalidate, re-enable & load
    en(); li(p, a1, 0x2580); emit(vle32_m(8, a1, vm=1))
    dis(); li(p, a1, 0x2580)
    for i, v in enumerate(new_vals):
        li(p, t0, v); emit(sw(t0, a1, 4 * i))
    emit(DCACHE_IALL)
    en(); li(p, a1, 0x2580); emit(vle32_m(8, a1, vm=1))
    li(p, a3, 0x2200); emit(vse32_m(8, a3, vm=1))
    dis(); emit(FENCE_IORW)
    for i, v in enumerate(new_vals):
        emit(lw(t3, a3, 4 * i))
        _m6_check(p, t3, v, s5)
    li(p, a2, 0x2010)
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 0))
    emit(sw(s5, a2, 4))
    emit(lw(t3, a3, 0));  emit(sw(t3, a2, 8))
    emit(lw(t3, a3, 28)); emit(sw(t3, a2, 12))
    emit(jal(x0, 0))
    return p


def m6dcfence():
    """2e6: D-cache ON fence + STB drain.  A cached vector-line hit is made
    dirty at 0x2400, then the same 32-byte vector block is stored to four
    uncached miss lines 0x2500/2540/2580/25c0 so the STB carries multiple
    store transactions.  FENCE_IORW must drain/order them; dcache.call then
    cleans the dirty cache line; MHCR.DE is cleared and five physical lines
    are checked against the source block with the cache bypassed.
    dst2010 = marker, mismatch, first and last source low bytes."""
    p = []
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    emit(addi(t0, x0, 8)); emit(vsetvli(x0, t0, vt(2, 1)))  # e32,m2 vl=8
    new_vals = [0x1a1a1a1a, 0x2b2b2b2b, 0x3c3c3c3c, 0x4d4d4d4d,
                0x5e5e5e5e, 0x6f6f6f6f, 0x70707070, 0x81818181]
    li(p, a0, 0x2400)
    for i in range(8):
        li(p, t0, 0xaaaaaaaa); emit(sw(t0, a0, 4 * i))
    li(p, a0, 0x2600)
    for i, v in enumerate(new_vals):
        li(p, t0, v); emit(sw(t0, a0, 4 * i))
    emit(FENCE_IORW)
    li(p, t0, 2); emit(csrw(MHCR, t0))            # D-cache ON
    # allocate the cached target line clean, then fetch the new source block
    li(p, a1, 0x2400); emit(vle32_m(8, a1, vm=1))
    li(p, a2, 0x2600); emit(vle32_m(16, a2, vm=1))
    # dirty cache hit on 0x2400
    emit(vse32_m(16, a1, vm=1))
    # four store misses feeding the STB (write-through, no allocation)
    for tgt in (0x2500, 0x2540, 0x2580, 0x25c0):
        li(p, a1, tgt); emit(vse32_m(16, a1, vm=1))
    emit(FENCE_IORW)                              # drain the STB
    emit(DCACHE_CALL)                             # write back the dirty line
    li(p, t0, 0); emit(csrw(MHCR, t0))            # bypass cache for checks
    emit(addi(s5, x0, 0))
    for tgt in (0x2400, 0x2500, 0x2540, 0x2580, 0x25c0):
        li(p, a1, tgt)
        for i, v in enumerate(new_vals):
            emit(lw(t3, a1, 4 * i))
            _m6_check(p, t3, v, s5)
    li(p, a2, 0x2010)
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 0))
    emit(sw(s5, a2, 4))
    li(p, t3, new_vals[0]); emit(sw(t3, a2, 8))
    li(p, t3, new_vals[-1]); emit(sw(t3, a2, 12))
    emit(jal(x0, 0))
    return p


def m6foftrig(first=False):
    """2e6: fault-only-first unit-stride load with a real hardware mcontrol
    address trigger.  Trigger 0 is configured in M-mode (type 2 mcontrol,
    M=1, load=1, size=any (0), TCONTROL.MTE=1) at address 0x2400 when
    `first` is set or 0x2408 otherwise -- element pair 0/1 or pair 2/3 of
    e32/m1 vl=4 from 0x2400.  The AG reports a vector beat to the DTU as a
    128-bit access, so a 32-bit size trigger never matches during the walk;
    size=0 matches the address check.  The DTU cancels the triggering beat
    before it reaches memory (AG gates the vector beat create while
    dt_stall and maps the cancel to breakpoint cause 3).  The FOF filter
    must not absorb the debug trap as a memory fault: the handler records
    mcause=3, mepc=0xa8, mtval=0, vstart=0/2 in 0x3000 and skips the load;
    dst2010 marker."""
    p = []
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))  # e32,m1 vl=4
    li(p, a4, 0x2400)
    for i, v in enumerate([0x11111111, 0x22222222, 0x33333333, 0x44444444]):
        li(p, t0, v); emit(sw(t0, a4, 4 * i))
    emit(FENCE_IORW)
    # trigger 0: mcontrol type 2, M=1, load=1, size=any (0)
    emit(csrw(TSELECT, x0))
    li64(p, t0, 0x2000000000000041, t1)
    emit(csrw(TDATA1, t0))
    li(p, t0, 0x2400 if first else 0x2408); emit(csrw(TDATA2, t0))
    li(p, t0, 8); emit(csrw(TCONTROL, t0))
    mtvec_slot = len(p); p.extend([0, 0, 0])
    li(p, a0, 0x2400)
    emit(FENCE_IORW)
    emit(vle32ff(8, a0))              # FOF: beat 0/1 triggers at 0x2400/0x2408
    emit(FENCE_IORW)
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    handler = len(p)
    li(p, a2, 0x3000)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, a2, 0))
    emit(csrr(t0, MEPC));   emit(sw(t0, a2, 4))
    emit(csrr(t0, MTVAL));  emit(sw(t0, a2, 8))
    emit(csrr(t0, VSTART)); emit(sw(t0, a2, 12))
    emit(csrr(t0, MEPC)); emit(addi(t0, t0, 4)); emit(csrw(MEPC, t0))
    emit(MRET); emit(jal(x0, 0))
    p[mtvec_slot] = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def _m6_axi_err_row(store):
    """2e6: AXI response-error path via the AHB err_gen window.  A scalar
    load/store to 0x1f020000 reaches axi2ahb -> hsel_s3 err_gen, which returns
    an AXI SLVERR.  The load takes an access fault (cause 5, mtval 0x1f020000)
    delivered asynchronously by the LFB/DA path, so mepc is the next
    instruction (0x60) and the handler's skip=0 resumes it; the handler
    records cause/mepc/mtval/vstart at 0x3000.  The store reaches the same
    AXI B-channel error response, but aq_biu_write_channel ignores
    pad_biu_bresp (no consumer), so no exception is raised and the pin is the
    0xbad0 no-trap sentinel; the regression classifies these rows XFAIL
    (known limitation, pending the BIU store-error feedback work).  Sig 0x3000 = cause/mepc/mtval/vstart (or 0xbad0
    sentinel if no trap); dst2010 marker."""
    p = []
    emit, mtvec_slot = _m4_preamble(p, deny=False)
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))  # e32,m1 vl4
    li(p, a0, 0x1f020000)
    li(p, t3, 0xbad0); emit(sw(t3, a2, 0))
    emit(FENCE_IORW)
    if store:
        li(p, t0, 0x12345678); emit(sw(t0, a0, 0))
    else:
        emit(lw(t3, a0, 0))
    emit(FENCE_IORW)
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    _m4_handler(p, mtvec_slot, skip=0)
    return p


def m6axild():
    return _m6_axi_err_row(False)


def m6axist():
    return _m6_axi_err_row(True)


def _m6_axi_vec_row(store):
    """2e6: vector AXI response-error path.  A vector load/store targets
    0x1f020000 (axi2ahb -> err_gen SLVERR).  The load traps cause 5 at
    mepc=0x90 (the vector load instruction), mtval 0x1f020000, vstart 0; the
    handler records mcause/mepc/mtval/vstart and jumps to a fixed continuation
    after the vector op so an asynchronous LFB error cannot loop.  The vector
    store's SLVERR B-channel response is ignored by aq_biu_write_channel, so
    the row pins the 0xbad0 no-trap sentinel and is classified XFAIL (known
    limitation, pending the BIU store-error feedback work).  Sig 0x3000 =
    cause/mepc/mtval/vstart (0xbad0 sentinel if no trap); dst2010 marker."""
    p = []
    emit, mtvec_slot = _m4_preamble(p, deny=False)
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))  # e32,m1 vl4
    li(p, a0, 0x1f020000)
    li(p, a1, 0x2400)
    for i, v in enumerate([0x11111111, 0x22222222, 0x33333333, 0x44444444]):
        li(p, t0, v); emit(sw(t0, a1, 4 * i))
    li(p, t3, 0xbad0); emit(sw(t3, a2, 0))
    emit(FENCE_IORW)
    if store:
        emit(vle32_m(8, a1, vm=1))
        emit(FENCE_IORW)
        emit(vse32_m(8, a0, vm=1))
    else:
        emit(vle32_m(8, a0, vm=1))
    emit(FENCE_IORW)
    cont = len(p) * 4
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    handler = len(p)
    li(p, a3, 0x3000)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, a3, 0))
    emit(csrr(t0, MEPC));   emit(sw(t0, a3, 4))
    emit(csrr(t0, MTVAL));  emit(sw(t0, a3, 8))
    emit(csrr(t0, VSTART)); emit(sw(t0, a3, 12))
    hi = ((cont + 0x800) >> 12) & 0xfffff
    lo = cont - (hi << 12)
    p.append(lui(t0, hi)); p.append(addi(t0, t0, lo))
    emit(csrw(MEPC, t0))
    emit(MRET); emit(jal(x0, 0))
    p[mtvec_slot] = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def m6axivld():
    return _m6_axi_vec_row(False)


def m6axivst():
    return _m6_axi_vec_row(True)


def _m6_irq_boot(p):
    """Common M-mode interrupt setup: mtvec placeholder + MEIE + FS/VS/MIE and
    the MSCRATCH arm sentinel (the TB +RVV_IRQ_MID hook waits for it so setup
    vector loads never trigger the injection)."""
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    mtvec_slot = len(p); p.extend([0, 0, 0])
    li(p, t0, 0x800); emit(csrw(MIE, t0))
    li(p, t0, 0x6208); emit(csrw(MSTATUS, t0))
    li(p, t0, 1); emit(csrw(MSCRATCH, t0))
    return mtvec_slot


def _m6_irq_handler(p, mtvec_slot, modify_v8=False, new_src_addr=0x2500):
    """M-mode interrupt handler.  Records mcause/mepc/mtval at 0x3000.. and
    writes vstart with mcause[63] folded into bit 31, so the pin checks the
    full interrupt-valid bit, not only the low cause id.  With modify_v8 it
    rewrites v8 from new_src_addr before returning, after saving/restoring
    the interrupted instruction's vstart (handler vector ops clear vstart).
    Uses s8..s10 so main-row operand/stride registers (t1 etc.) survive the
    return and the resumed vector instruction re-executes with intact state."""
    emit = p.append
    handler = len(p)
    li(p, a2, 0x3000)
    emit(csrr(s8, MCAUSE))
    emit(srli(s9, s8, 63)); emit(slli(s9, s9, 31))
    emit(sw(s8, a2, 0))
    emit(csrr(s8, MEPC)); emit(sw(s8, a2, 4))
    emit(csrr(s8, MTVAL)); emit(sw(s8, a2, 8))
    emit(csrr(s8, VSTART)); emit(or_(s9, s9, s8))
    emit(sw(s9, a2, 12))
    if modify_v8:
        emit(csrr(s6, VSTART))
        emit(csrw(VSTART, x0))
        li(p, s8, 4); emit(vsetvli(x0, s8, vt(2, 0)))
        li(p, a3, new_src_addr); emit(vle32_m(8, a3, vm=1))
        emit(csrw(VSTART, s6))
    emit(MRET); emit(jal(x0, 0))
    p[mtvec_slot] = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)


def _m6_irq_spill_check(p, src_reg, spill_addr, vals, expect_words=None):
    """Spill a vector group and check it into the standard dst2010 layout."""
    emit = p.append
    li(p, a3, spill_addr)
    emit(vse32_m(src_reg, a3, vm=1))
    emit(FENCE_IORW)
    emit(addi(s5, x0, 0))
    for i, v in enumerate(vals):
        emit(lw(t3, a3, 4 * i))
        _m6_check(p, t3, v, s5)
    li(p, a2, 0x2010)
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 0))
    emit(sw(s5, a2, 4))
    emit(lw(t3, a3, 0)); emit(sw(t3, a2, 8))
    emit(lw(t3, a3, 4 * (len(vals) - 1))); emit(sw(t3, a2, 12))


def m6irqmid():
    """2e6/2e7: interrupt at a non-zero vector element.  e32/m1 vl=4 strided
    element walk from 0x2400 (stride 4); +RVV_IRQ_MID arms on MSCRATCH then
    forces MEIP once ele>=2 while the walk is in flight.  The handler records
    mcause/mepc/mtval and vstart|mcause[63]<<31 in 0x3000 and returns; the
    load completes, spills and checks all four words.  dst2010 = marker,
    mismatch, first and last low bytes."""
    p = []
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    vals = [0x11111111, 0x22222222, 0x33333333, 0x44444444]
    li(p, a4, 0x2400)
    for i, v in enumerate(vals):
        li(p, t0, v); emit(sw(t0, a4, 4 * i))
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))  # e32,m1 vl=4
    emit(FENCE_IORW)
    mtvec_slot = _m6_irq_boot(p)
    li(p, a0, 0x2400)
    emit(addi(t1, x0, 4))                          # stride 4 (one beat/element)
    emit(FENCE_IORW)
    emit(vlse32(8, a0, t1))
    emit(FENCE_IORW)
    _m6_irq_spill_check(p, 8, 0x2020, vals)
    emit(jal(x0, 0))
    _m6_irq_handler(p, mtvec_slot)
    return p


def m6irqmask():
    """2e7: interrupt during a masked vector load (vle32.v vm=0, vl=4):
    v0 mask bits 0..3 active; +RVV_IRQ_MID injects at ele>=2; handler records
    cause[63]/mepc/mtval/vstart and returns from the same PC.  All four words
    must be present after resume and spill.  dst2010 = marker, mismatch,
    first and last low bytes."""
    p = []
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    vals = [0x11111111, 0x22222222, 0x33333333, 0x44444444]
    li(p, a4, 0x2400)
    for i, v in enumerate(vals):
        li(p, t0, v); emit(sw(t0, a4, 4 * i))
    # v0 mask byte 0x0f in the low byte at 0x2600; e8/m1 vl=16
    li(p, a4, 0x2600); li(p, t0, 0x0f); emit(sw(t0, a4, 0))
    emit(addi(t0, x0, 16)); emit(vsetvli(x0, t0, vt(0, 0)))
    emit(FENCE_IORW); emit(vle8(0, a4))
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))  # e32,m1 vl=4
    emit(FENCE_IORW)
    mtvec_slot = _m6_irq_boot(p)
    li(p, a0, 0x2400)
    emit(vle32_m(8, a0, vm=0))                     # masked load
    emit(FENCE_IORW)
    _m6_irq_spill_check(p, 8, 0x2020, vals)
    emit(jal(x0, 0))
    _m6_irq_handler(p, mtvec_slot)
    return p


def m6irqidx():
    """2e7: interrupt during an indexed load with allowed source/destination
    overlap: vluxei32.v v8,(a0),v8 (vs2==vd=v8, index EEW=SEW=e32/m1 vl=4).
    v8 holds indices [0,4,8,12] (loaded from 0x2600), data at 0x2400.  After
    elements 0,1 commit and overwrite v8[0],v8[1], the interrupt resumes at
    vstart=2 and must read untouched v8[2],v8[3] indices; all four results
    must be correct.  dst2010 = marker, mismatch, first and last low bytes."""
    p = []
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    vals = [0x11111111, 0x22222222, 0x33333333, 0x44444444]
    idxs = [0, 4, 8, 12]
    li(p, a4, 0x2400)
    for i, v in enumerate(vals):
        li(p, t0, v); emit(sw(t0, a4, 4 * i))
    li(p, a4, 0x2600)
    for i, v in enumerate(idxs):
        li(p, t0, v); emit(sw(t0, a4, 4 * i))
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))  # e32,m1 vl=4
    emit(FENCE_IORW)
    li(p, a4, 0x2600); emit(vle32_m(8, a4, vm=1))  # v8 = indices
    emit(FENCE_IORW)
    mtvec_slot = _m6_irq_boot(p)
    li(p, a0, 0x2400)
    emit(vluxei32(8, a0, 8))                        # vd == vs2 overlap
    emit(FENCE_IORW)
    _m6_irq_spill_check(p, 8, 0x2020, vals)
    emit(jal(x0, 0))
    _m6_irq_handler(p, mtvec_slot)
    return p


def m6irqseg():
    """2e7: interrupt during a segment load (vlseg2e32.v v8,(a0), e32/m1
    vl=4).  Memory holds [f0s0,f1s0,f0s1,f1s1,...]; +RVV_IRQ_MID injects at a
    tuple boundary (ele>=2), the handler records cause[63]/mepc/mtval/vstart
    and returns; resume completes both fields of segments 2,3.  v8/v9 are
    spilled/checked as 8 words; dst2010 = marker, mismatch, first and last
    low bytes."""
    p = []
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    words = [0x11111111, 0x22222222, 0x33333333, 0x44444444,
             0x55555555, 0x66666666, 0x77777777, 0x88888888]
    li(p, a4, 0x2400)
    for i, v in enumerate(words):
        li(p, t0, v); emit(sw(t0, a4, 4 * i))
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))  # e32,m1 vl=4
    emit(FENCE_IORW)
    mtvec_slot = _m6_irq_boot(p)
    li(p, a0, 0x2400)
    emit(segop(0, 1, 8, a0, 6))                     # vlseg2e32 v8,(a0)
    emit(FENCE_IORW)
    li(p, a3, 0x2020); emit(vse32_m(8, a3, vm=1))
    li(p, a3, 0x2040); emit(vse32_m(9, a3, vm=1))
    emit(FENCE_IORW)
    emit(addi(s5, x0, 0))
    li(p, a3, 0x2020)
    for i, v in enumerate([words[0], words[2], words[4], words[6]]):
        emit(lw(t3, a3, 4 * i)); _m6_check(p, t3, v, s5)
    li(p, a3, 0x2040)
    for i, v in enumerate([words[1], words[3], words[5], words[7]]):
        emit(lw(t3, a3, 4 * i)); _m6_check(p, t3, v, s5)
    li(p, a2, 0x2010)
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 0))
    emit(sw(s5, a2, 4))
    li(p, a3, 0x2020); emit(lw(t3, a3, 0));  emit(sw(t3, a2, 8))
    li(p, a3, 0x2040); emit(lw(t3, a3, 12)); emit(sw(t3, a2, 12))
    emit(jal(x0, 0))
    _m6_irq_handler(p, mtvec_slot)
    return p


def m6irqfo():
    """2e7: interrupt during a fault-only-first unit-stride load
    (vle32ff e32/m2 vl=8 from 0x2400).  +RVV_IRQ_MID injects at ele>=2 (four
    beats total) and the handler returns to the same PC; resume completes the
    remaining beats.  v8/v9 spill/check all 8 words; dst2010 = marker,
    mismatch, first and last low bytes."""
    p = []
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    vals = [0x11111111, 0x22222222, 0x33333333, 0x44444444,
            0x55555555, 0x66666666, 0x77777777, 0x88888888]
    li(p, a4, 0x2400)
    for i, v in enumerate(vals):
        li(p, t0, v); emit(sw(t0, a4, 4 * i))
    emit(addi(t0, x0, 8)); emit(vsetvli(x0, t0, vt(2, 1)))  # e32,m2 vl=8
    emit(FENCE_IORW)
    mtvec_slot = _m6_irq_boot(p)
    li(p, a0, 0x2400)
    emit(vle32ff(8, a0))                           # FOF unit-stride load
    emit(FENCE_IORW)
    _m6_irq_spill_check(p, 8, 0x2020, vals)
    emit(jal(x0, 0))
    _m6_irq_handler(p, mtvec_slot)
    return p


def m6irqstore():
    """2e7: interrupt during a strided vector store (vsse32.v v8,(a0),stride 4,
    e32/m1 vl=4) after two elements are accepted into the STB.  The handler
    saves/restores vstart, reloads v8 with new values from 0x2500, and
    returns; memory must keep old values at committed elements (<vstart) and
    new values only at resumed elements (>=vstart).  The program computes the
    expected word from the recorded resume vstart: old[i] if i<vstart else
    new[i], so a replay of a committed store or a skipped uncommitted store
    fails.  dst2010 = marker, mismatch, first, last."""
    p = []
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    old = [0x11111111, 0x22222222, 0x33333333, 0x44444444]
    new = [0x55555555, 0x66666666, 0x77777777, 0x88888888]
    li(p, a4, 0x2500)
    for i, v in enumerate(new):
        li(p, t0, v); emit(sw(t0, a4, 4 * i))
    li(p, a4, 0x2600)
    for i, v in enumerate(old):
        li(p, t0, v); emit(sw(t0, a4, 4 * i))
    li(p, a4, 0x2400)
    li(p, t0, 0xaaaaaaaa)
    for i in range(4):
        emit(sw(t0, a4, 4 * i))
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))  # e32,m1 vl=4
    emit(FENCE_IORW)
    li(p, a4, 0x2600); emit(vle32_m(8, a4, vm=1))  # v8 = old values
    emit(FENCE_IORW)
    mtvec_slot = _m6_irq_boot(p)
    li(p, a0, 0x2400)
    emit(addi(t1, x0, 4))
    emit(vsse32(8, a0, t1))                        # strided store
    emit(FENCE_IORW)
    emit(FENCE_IORW)
    # expected word i = old[i] if i < vstart else new[i].  Load recorded
    # vstart (mask off bit31), compute with slt/branchless selects via sub/and.
    li(p, a2, 0x2010)
    li(p, a3, 0x3000); emit(lw(s6, a3, 12))
    # drop the sign/bit31 flag and keep the 7-bit resume vstart
    emit(slli(s6, s6, 33)); emit(srli(s6, s6, 33))
    emit(addi(s5, x0, 0))
    for i, (ov, nv) in enumerate(zip(old, new)):
        li(p, t0, i)
        # t1 = (i < s6) ? old : new; slt t0,t0,s6
        p.append((s6 << 20) | (t0 << 15) | (2 << 12) | (t0 << 7) | 0x33)
        li(p, t1, nv); li(p, t2, ov); emit(sub(t2, t2, t1))  # t2=ov-nv
        emit(sub(t3, x0, t0)); emit(and_(t2, t2, t3)); emit(add(t1, t1, t2))
        emit(lw(t3, a0, 4 * i))
        emit(xor_(t3, t3, t1)); emit(or_(s5, s5, t3))
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 0))
    emit(sw(s5, a2, 4))
    emit(lw(t3, a0, 0)); emit(sw(t3, a2, 8))
    emit(lw(t3, a0, 12)); emit(sw(t3, a2, 12))
    emit(jal(x0, 0))
    _m6_irq_handler(p, mtvec_slot, modify_v8=True, new_src_addr=0x2500)
    return p


def sfence_vma(rs1=0, rs2=0):
    return 0x12000073 | ((rs2 & 0x1f) << 20) | ((rs1 & 0x1f) << 15)


def _m6_patch_abs_li(p, slot, byte_addr, rd=t0):
    hi = ((byte_addr + 0x800) >> 12) & 0xfffff
    lo = byte_addr - (hi << 12)
    p[slot] = lui(rd, hi)
    p[slot + 1] = addi(rd, rd, lo)


def _m6_pmp_allow_low64k(p):
    emit = p.append
    li(p, t0, 0x1e00); emit(csrw(PMPADDR0, t0))
    li(p, t0, 0x1f);   emit(csrw(PMPCFG0, t0))


def _m6_sv39_leaves(p, leaves):
    """Write Sv39 3-level identity tables at 0xA000/B000/C000.
    leaves maps VPN -> (ppn, flags) or None for an invalid leaf."""
    emit = p.append
    li(p, a0, 0xA000); emit(sw(x0, a0, 4)); emit(sw(x0, a0, 0))
    li(p, t0, 0x2C01); emit(sw(t0, a0, 0))        # root -> L1
    li(p, a0, 0xB000); emit(sw(x0, a0, 4)); emit(sw(x0, a0, 0))
    li(p, t0, 0x3001); emit(sw(t0, a0, 0))        # L1 -> L0
    li(p, a0, 0xC000)
    for vpn, val in leaves.items():
        if val is None:
            emit(sw(x0, a0, 8 * vpn)); emit(sw(x0, a0, 8 * vpn + 4))
        else:
            ppn, flags = val
            li(p, t0, ((ppn & 0xfffff) << 10) | (flags & 0xffffffff))
            emit(sw(t0, a0, 8 * vpn))
            li(p, t0, 0x78000000)                 # cacheable PMA bits
            emit(sw(t0, a0, 8 * vpn + 4))


def _m6_s_start(p, leaves, priv_mstatus=0x6a00, medeleg=0, mideleg=0,
                sum_bit=False, satp=True, asid=0, mie=0):
    """M-mode setup for a true S/U-mode body: PMP, Sv39 leaves, delegation,
    stvec placeholder, satp/ASID, MIE, mstatus and mret.  Returns the stvec
    patch slot, mepc patch slot and the S/U entry word index."""
    emit = p.append
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    _m6_pmp_allow_low64k(p)
    if leaves is not None:
        _m6_sv39_leaves(p, leaves)
    if medeleg:
        li(p, t0, medeleg); emit(csrw(MEDELEG, t0))
    if mideleg:
        li(p, t0, mideleg); emit(csrw(MIDELEG, t0))
    if mie:
        li(p, t0, mie); emit(csrw(MIE, t0))
    stvec_slot = len(p); p.extend([0, 0]); emit(csrw(STVEC, t0))
    if satp:
        val = (8 << 60) | ((asid & 0xffff) << 44) | 0xA
        li64(p, t0, val, t4); emit(csrw(SATP, t0))
    mv = priv_mstatus | (0x40000 if sum_bit else 0)
    li(p, t0, mv); emit(csrw(MSTATUS, t0))
    mepc_slot = len(p); p.extend([0, 0]); emit(csrw(MEPC, t0))
    emit(MRET)
    entry_idx = len(p)
    return stvec_slot, mepc_slot, entry_idx


def _m6_s_handler(p, stvec_slot, map_leaf=None, skip=0,
                  word3="sstatus", clear_timer=False, set_sum=False):
    """True S-mode trap handler (stvec target): records scause/sepc/stval and
    either sstatus, vstart, or scause[63]|sstatus in 0x300c, optionally maps
    a leaf, optionally skips the faulting 4-byte instruction, clears the S
    timer enables, and sret returns to sepc."""
    emit = p.append
    handler = len(p)
    li(p, a2, 0x3000)
    emit(csrr(s9, SCAUSE)); emit(sw(s9, a2, 0))
    emit(csrr(s8, SEPC));   emit(sw(s8, a2, 4))
    emit(csrr(s8, STVAL));  emit(sw(s8, a2, 8))
    if word3 == "sstatus":
        emit(csrr(s8, SSTATUS)); emit(sw(s8, a2, 12))
    elif word3 == "vstart":
        emit(csrr(s8, VSTART)); emit(sw(s8, a2, 12))
    elif word3 == "cause_msb_sstatus":
        emit(srli(s8, s9, 63)); emit(slli(s8, s8, 31))
        emit(csrr(s10, SSTATUS)); emit(or_(s8, s8, s10))
        emit(sw(s8, a2, 12))
    if map_leaf is not None:
        vpn, ppn, flags = map_leaf
        li(p, a3, 0xC000 + 8 * vpn)
        li(p, s8, ((ppn & 0xfffff) << 10) | (flags & 0xffffffff))
        emit(sw(s8, a3, 0))
        li(p, s8, 0x78000000); emit(sw(s8, a3, 4))
        emit(sfence_vma(0, 0))
    if skip:
        emit(csrr(s8, SEPC)); emit(addi(s8, s8, skip)); emit(csrw(SEPC, s8))
    if set_sum:
        li(p, s8, 0x40000); emit(csrs(SSTATUS, s8))
    if clear_timer:
        li(p, s8, 0x20)
        emit(csrc(SSTATUS, s8))
        emit(csrc(SIE, s8))
    emit(0x10200073)                    # sret
    emit(jal(x0, 0))
    _m6_patch_abs_li(p, stvec_slot, handler * 4, t0)
    return handler


def m6ssum():
    """2e7: PTE U-permission/SUM check.  Page 8 is mapped R/W/X/A/D/U, the
    S-mode body starts with SUM=0 and vector-loads VA 0x8000; the delegated
    S handler records the page fault, sets sstatus.SUM=1, and sret resumes
    the load, which then completes and spills all four values."""
    p = []
    emit = p.append
    vals = [0x11111111, 0x22222222, 0x33333333, 0x44444444]
    leaves = {i: (i, 0xCF) for i in range(8)}
    leaves[12] = (12, 0xCF)
    leaves[8] = (8, 0xDF)           # U=1
    li(p, a4, 0x8000)
    for i, v in enumerate(vals):
        li(p, t0, v); emit(sw(t0, a4, 4 * i))
    stvec_slot, mepc_slot, entry_idx = _m6_s_start(
        p, leaves, priv_mstatus=0x6a00, medeleg=0x2000, satp=True)
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))
    emit(FENCE_IORW)
    li(p, a0, 0x8000); emit(vle32_m(8, a0, vm=1))
    emit(FENCE_IORW)
    li(p, a3, 0x2020); emit(vse32_m(8, a3, vm=1))
    emit(FENCE_IORW)
    li(p, a3, 0x2020)
    emit(addi(s5, x0, 0))
    for i, v in enumerate(vals):
        emit(lw(t3, a3, 4 * i)); _m6_check(p, t3, v, s5)
    li(p, a2, 0x2010)
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 0))
    emit(sw(s5, a2, 4))
    emit(lw(t3, a3, 0)); emit(sw(t3, a2, 8))
    emit(lw(t3, a3, 12)); emit(sw(t3, a2, 12))
    emit(jal(x0, 0))
    _m6_s_handler(p, stvec_slot, word3="sstatus", set_sum=True)
    _m6_patch_abs_li(p, mepc_slot, entry_idx * 4, t0)
    return p


def _m6_s_vec_fault_row(user, store):
    """2e7: true S-mode handler (or U-mode body delegated to S-mode handler)
    resumes a cross-page RVV load/store fault from vstart.  Pages 0..7 are
    identity-mapped (U=1 for the U row), page 8 is invalid; a cross-page
    vector access from 0x7ff8 faults at element 2 (stval 0x8000, vstart 2,
    cause 13 load / 15 store).  The S-mode stvec handler maps page 8 with
    sfence.vma and sret; the resumed instruction completes and the spill or
    memory check verifies all four elements.  Signature word3 is vstart."""
    p = []
    emit = p.append
    vals = [0x11111111, 0x22222222, 0x33333333, 0x44444444]
    leaf_flags = 0xDF if user else 0xCF
    leaves = {i: (i, leaf_flags) for i in range(8)}
    leaves[12] = (12, 0xCF)
    leaves[8] = None
    # seed the physical pages straddling the 0x8000 boundary (M mode)
    li(p, a4, 0x7ff8)
    for i, v in enumerate(vals):
        li(p, t0, v); emit(sw(t0, a4, 4 * i))
    if store:
        li(p, a4, 0x2400)
        for i, v in enumerate(vals):
            li(p, t0, v); emit(sw(t0, a4, 4 * i))
    medeleg = 0x8000 if store else 0x2000
    priv = 0x6200 if user else 0x6a00
    stvec_slot, mepc_slot, entry_idx = _m6_s_start(
        p, leaves, priv_mstatus=priv, medeleg=medeleg, satp=True,
        sum_bit=user)
    # S/U body
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))
    emit(FENCE_IORW)
    if store:
        li(p, a4, 0x2400); emit(vle32_m(8, a4, vm=1))
        emit(FENCE_IORW)
        li(p, a0, 0x7ff8); emit(vse32_m(8, a0, vm=1))
        emit(FENCE_IORW)
        emit(FENCE_IORW)
        emit(addi(s5, x0, 0))
        li(p, a0, 0x7ff8)
        for i, v in enumerate(vals):
            emit(lw(t3, a0, 4 * i)); _m6_check(p, t3, v, s5)
        li(p, a2, 0x2010)
        li(p, t3, 0x7ac0); emit(sw(t3, a2, 0))
        emit(sw(s5, a2, 4))
        li(p, a0, 0x7ff8)
        emit(lw(t3, a0, 0)); emit(sw(t3, a2, 8))
        emit(lw(t3, a0, 12)); emit(sw(t3, a2, 12))
    else:
        li(p, a0, 0x7ff8); emit(vle32_m(8, a0, vm=1))
        emit(FENCE_IORW)
        li(p, a3, 0x2020); emit(vse32_m(8, a3, vm=1))
        emit(FENCE_IORW)
        li(p, a3, 0x2020)
        emit(addi(s5, x0, 0))
        for i, v in enumerate(vals):
            emit(lw(t3, a3, 4 * i)); _m6_check(p, t3, v, s5)
        li(p, a2, 0x2010)
        li(p, t3, 0x7ac0); emit(sw(t3, a2, 0))
        emit(sw(s5, a2, 4))
        emit(lw(t3, a3, 0)); emit(sw(t3, a2, 8))
        emit(lw(t3, a3, 12)); emit(sw(t3, a2, 12))
    emit(jal(x0, 0))
    _m6_s_handler(p, stvec_slot, map_leaf=(8, 8, leaf_flags),
                  word3="vstart")
    _m6_patch_abs_li(p, mepc_slot, entry_idx * 4, t0)
    return p


def m6sspfload():
    return _m6_s_vec_fault_row(user=False, store=False)


def m6ssv39u():
    return _m6_s_vec_fault_row(user=True, store=False)


def m6sstore():
    return _m6_s_vec_fault_row(user=False, store=True)


def m6snonid():
    """2e7: S-mode non-identity mapping.  VA page 9 (0x9000) maps to PA page 8
    (0x8000); physical 0x8000 holds the seeded vector, while VA 0x9000 is
    otherwise untouched, so the spill matching proves the translated address
    is used."""
    p = []
    emit = p.append
    vals = [0x11111111, 0x22222222, 0x33333333, 0x44444444]
    leaves = {i: (i, 0xCF) for i in range(8)}
    leaves[12] = (12, 0xCF)
    leaves[9] = (8, 0xCF)
    li(p, a4, 0x8000)
    for i, v in enumerate(vals):
        li(p, t0, v); emit(sw(t0, a4, 4 * i))
    stvec_slot, mepc_slot, entry_idx = _m6_s_start(
        p, leaves, priv_mstatus=0x6a00, satp=True)
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))
    li(p, a0, 0x9000)
    emit(FENCE_IORW)
    emit(vle32_m(8, a0, vm=1))
    emit(FENCE_IORW)
    li(p, a3, 0x2020); emit(vse32_m(8, a3, vm=1))
    emit(FENCE_IORW)
    emit(addi(s5, x0, 0))
    for i, v in enumerate(vals):
        emit(lw(t3, a3, 4 * i)); _m6_check(p, t3, v, s5)
    li(p, a2, 0x2010)
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 0))
    emit(sw(s5, a2, 4))
    emit(lw(t3, a3, 0)); emit(sw(t3, a2, 8))
    emit(lw(t3, a3, 12)); emit(sw(t3, a2, 12))
    emit(jal(x0, 0))
    _m6_s_handler(p, stvec_slot, word3="sstatus")
    _m6_patch_abs_li(p, mepc_slot, entry_idx * 4, t0)
    return p


def _m6_s_pte_fault_row(flags, store, expected_sig_cause, pte_expect,
                        load_after_ok):
    """2e7: S-mode PTE permission/A-D fault, delegated to the true S handler,
    which records scause/sepc/stval/sstatus and skips the scalar access.  The
    program re-reads the PTE word from VA 0xC040 and checks the hardware left
    it unchanged (no A/D update); for D0/RO it also reads 0x8000 (allowed with
    D=1/A=1/R=1) to prove the store did not retire."""
    p = []
    emit = p.append
    leaves = {i: (i, 0xCF) for i in range(8)}
    leaves[12] = (12, 0xCF)
    leaves[8] = (8, flags)
    # seed physical page 8 and signature sentinel
    li(p, a4, 0x8000); li(p, t0, 0xaaaaaaaa); emit(sw(t0, a4, 0))
    li(p, a4, 0x3000); li(p, t0, 0xbad0); emit(sw(t0, a4, 0))
    medeleg = 0x8000 if store else 0x2000
    stvec_slot, mepc_slot, entry_idx = _m6_s_start(
        p, leaves, priv_mstatus=0x6a00, medeleg=medeleg, satp=True)
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))
    li(p, a0, 0x8000)
    if store:
        li(p, t0, 0x12345678); emit(sw(t0, a0, 0))
    else:
        emit(lw(t3, a0, 0))
    # after handler skip=4 returns here
    li(p, a3, 0xC040)
    emit(lw(s6, a3, 0))                 # PTE low word after the fault
    emit(addi(s5, x0, 0))
    _m6_check(p, s6, pte_expect, s5)
    li(p, a2, 0x2010)
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 0))
    emit(sw(s5, a2, 4))
    emit(sw(s6, a2, 8))
    if load_after_ok:
        li(p, a3, 0x8000); emit(lw(t3, a3, 0)); emit(sw(t3, a2, 12))
    else:
        emit(sw(x0, a2, 12))
    emit(jal(x0, 0))
    _m6_s_handler(p, stvec_slot, skip=4, word3="sstatus")
    _m6_patch_abs_li(p, mepc_slot, entry_idx * 4, t0)
    return p


def m6sa0():
    """2e7: PTE A=0 load page fault (cause 13) with PTE left unmodified."""
    return _m6_s_pte_fault_row(0x8F, False, 0x000d, 0x208F, False)


def m6sd0():
    """2e7: PTE A=1 D=0 store page fault (cause 15) with D left 0."""
    return _m6_s_pte_fault_row(0x4F, True, 0x000f, 0x204F, True)


def m6sro():
    """2e7: read-only PTE (W=0) store page fault (cause 15), memory unchanged."""
    return _m6_s_pte_fault_row(0xCB, True, 0x000f, 0x20CB, True)


def m6sasid():
    """2e7: ASID isolation, ASID-only/VMA shootdown and global PTE survival.
    M setup enters S with ASID 1 and leaves VA page 9 -> PA page 8 (value
    0x11111111), page 10 (global G=1) -> PA page 4 (0x22222222).  S changes
    both leaf PTEs to the other physical page and checks: ASID1 still sees
    its stale JTLB entry; ASID2 sees the new page; returning to ASID1 revives
    the stale entry; sfence.vma x0,asid1 drops non-global page 9 but keeps
    global page 10; sfence.vma x0,x0 drops page 10 too.  Sig words record
    the four page-9 loads; mismatch s5 covers the remaining checks."""
    p = []
    emit = p.append
    leaves = {i: (i, 0xCF) for i in range(8)}
    leaves[12] = (12, 0xCF)
    leaves[9] = (8, 0xCF)
    leaves[10] = (4, 0xEF)              # G=1
    li(p, a4, 0x8000); li(p, t0, 0x11111111); emit(sw(t0, a4, 0))
    li(p, a4, 0x4000); li(p, t0, 0x22222222); emit(sw(t0, a4, 0))
    stvec_slot, mepc_slot, entry_idx = _m6_s_start(
        p, leaves, priv_mstatus=0x6a00, satp=True, asid=1)
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))
    li(p, a2, 0x3000)
    emit(addi(s5, x0, 0))
    li(p, a0, 0x9000)
    emit(lw(t3, a0, 0)); emit(sw(t3, a2, 0))
    _m6_check(p, t3, 0x11111111, s5)
    # PTE9 -> PA page 4 (0x10CF)
    li(p, a3, 0xC048); li(p, t0, 0x10CF); emit(sw(t0, a3, 0))
    emit(lw(t3, a0, 0)); emit(sw(t3, a2, 4))
    _m6_check(p, t3, 0x11111111, s5)
    # switch to ASID2: misses ASID1 entry, walks updated PTE -> 0x22222222
    li64(p, t0, 0x800020000000000A, t4); emit(csrw(SATP, t0))
    emit(lw(t3, a0, 0)); emit(sw(t3, a2, 8))
    _m6_check(p, t3, 0x22222222, s5)
    # back to ASID1: stale ASID1 JTLB entry still returns 0x11111111
    li64(p, t0, 0x800010000000000A, t4); emit(csrw(SATP, t0))
    emit(lw(t3, a0, 0)); emit(sw(t3, a2, 12))
    _m6_check(p, t3, 0x11111111, s5)
    # populate the global page-10 TLB entry (PA page 4 -> 0x22222222) before
    # changing its PTE; it must survive the ASID-only shootdown below
    li(p, a1, 0xA000)
    emit(lw(t3, a1, 0)); _m6_check(p, t3, 0x22222222, s5)
    # PTE10 global -> PA page 8 (new value 0x11111111)
    li(p, a3, 0xC050); li(p, t0, 0x20EF); emit(sw(t0, a3, 0))
    # ASID-only sfence for current ASID1: page9 invalidated, global page10 kept
    li(p, t1, 1); emit(sfence_vma(0, t1))
    emit(lw(t3, a0, 0)); _m6_check(p, t3, 0x22222222, s5)
    li(p, a1, 0xA000)
    emit(lw(t3, a1, 0)); _m6_check(p, t3, 0x22222222, s5)
    # all-entry sfence: global page10 now sees PA page 8 value 0x11111111
    emit(sfence_vma(0, 0))
    emit(lw(t3, a1, 0)); _m6_check(p, t3, 0x11111111, s5)
    li(p, a2, 0x2010)
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 0))
    emit(sw(s5, a2, 4))
    li(p, t3, 0x11111111); emit(sw(t3, a2, 8))
    li(p, t3, 0x22222222); emit(sw(t3, a2, 12))
    emit(jal(x0, 0))
    _m6_s_handler(p, stvec_slot, word3="sstatus")
    _m6_patch_abs_li(p, mepc_slot, entry_idx * 4, t0)
    return p


def m6stimer():
    """2e7: S-mode timer interrupt.  M setup programs CLINT STIMECMP=0
    (pending immediately), delegates STIE via mideleg bit 5, installs the
    S-mode stvec handler and enters S; S enables SIE/STIE and takes the
    interrupt at stvec with scause=5 (bit63 folded into word3 bit31), then
    clears its timer enables and sret returns to the marker path."""
    p = []
    emit = p.append
    # sentinel in signature until the handler overwrites it
    li(p, a2, 0x3000); li(p, t0, 0xbad0); emit(sw(t0, a2, 0))
    # program the CLINT S timer comparator to 0 (mtime >= 0 -> STIP)
    li64(p, a4, 0x400400D000, t4)
    emit(sw(x0, a4, 0)); emit(sw(x0, a4, 4))
    stvec_slot, mepc_slot, entry_idx = _m6_s_start(
        p, leaves=None, priv_mstatus=0x6a00, mideleg=0x20, satp=False,
        mie=0x20)
    # S body: one vset to arm the smoke's VS-Dirty check; enable STIE in sie
    # and SIE in sstatus, then take the delegated timer interrupt
    emit(addi(t0, x0, 4)); emit(vsetvli(x0, t0, vt(2, 0)))
    li(p, t0, 0x20); emit(csrw(SIE, t0))
    li(p, t0, 0x2); emit(csrs(SSTATUS, t0))
    for _ in range(4):
        emit(addi(x0, x0, 0))
    li(p, a2, 0x2010)
    li(p, t3, 0x7ac0); emit(sw(t3, a2, 0))
    li(p, t3, 0x55); emit(sw(t3, a2, 4))
    emit(jal(x0, 0))
    _m6_s_handler(p, stvec_slot, word3="cause_msb_sstatus",
                  clear_timer=True)
    _m6_patch_abs_li(p, mepc_slot, entry_idx * 4, t0)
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
elif mode == "m6alignld":
    words = m6alignld()
elif mode == "m6alignst":
    words = m6alignst()
elif mode == "m6misalign":
    words = m6misalign()
elif mode == "m6misst":
    words = m6misst()
elif mode == "m6dchit":
    words = m6dchit()
elif mode == "m6dcfwd":
    words = m6dcfwd()
elif mode == "m6dcevict":
    words = m6dcevict()
elif mode == "m6dccross":
    words = m6dccross()
elif mode == "m6sv39s":
    words = m6sv39s()
elif mode == "m6sv39u":
    words = m6sv39u()
elif mode == "m6dccmo":
    words = m6dccmo()
elif mode == "m6dcfence":
    words = m6dcfence()
elif mode == "m6foftrig":
    words = m6foftrig()
elif mode == "m6foftrig0":
    words = m6foftrig(first=True)
elif mode == "m6axild":
    words = m6axild()
elif mode == "m6axist":
    words = m6axist()
elif mode == "m6axivld":
    words = m6axivld()
elif mode == "m6axivst":
    words = m6axivst()
elif mode == "m6irqmid":
    words = m6irqmid()
elif mode == "m6irqmask":
    words = m6irqmask()
elif mode == "m6irqidx":
    words = m6irqidx()
elif mode == "m6irqseg":
    words = m6irqseg()
elif mode == "m6irqfo":
    words = m6irqfo()
elif mode == "m6irqstore":
    words = m6irqstore()
elif mode == "m6sspfload":
    words = m6sspfload()
elif mode == "m6ssv39u":
    words = m6ssv39u()
elif mode == "m6sstore":
    words = m6sstore()
elif mode == "m6snonid":
    words = m6snonid()
elif mode == "m6sa0":
    words = m6sa0()
elif mode == "m6sd0":
    words = m6sd0()
elif mode == "m6sro":
    words = m6sro()
elif mode == "m6sasid":
    words = m6sasid()
elif mode == "m6stimer":
    words = m6stimer()
elif mode == "m6ssum":
    words = m6ssum()
elif mode == "m6ctx":
    words = m6ctx()
elif mode == "m6ctx_ab":
    words = m6ctx_ab()
elif mode == "m6whole":
    words = m6whole()
elif mode == "m6vsetx0":
    words = m6vsetx0()
elif mode == "m6csr":
    words = m6csr()
elif mode == "m6vsoff":
    words = m6vsoff()
elif mode == "m6vsoffcsr":
    words = m6vsoffcsr()
elif mode == "m6rocsr":
    words = m6rocsr()
elif mode == "m6holdcsr":
    words = m6holdcsr()
elif mode == "m6csrrace":
    words = m6csrrace()
elif mode == "m6vsetvl":
    words = m6vsetvl()
elif mode == "m6vill":
    words = m6vill()
elif mode == "segld":
    words = segld()
elif mode == "segst":
    words = segst()
elif mode == "seg64":
    words = seg64()
elif mode == "segfrac":
    words = segfrac()
elif mode == "seg64st":
    words = seg64st()
elif mode == "segfracst":
    words = segfracst()
elif mode == "segstr":
    words = segstr()
elif mode == "segstrvst":
    words = segstrvst()
elif mode == "segidx":
    words = segidx()
elif mode == "segidxo":
    words = segidx(ordered=True)
elif mode == "segidx64":
    words = segidx64()
elif mode == "segfracidx":
    words = segfracidx()
elif mode == "segidxst":
    words = segidxst()
elif mode == "segmask":
    words = segmask()
elif mode == "segmaskst":
    words = segmaskst()
elif mode == "segvstart":
    words = segvstart()
elif mode == "seg8f":
    words = seg8f()
elif mode == "seg8fst":
    words = seg8fst()
elif mode == "segfault":
    words = segfault()
elif mode == "segfaultst":
    words = segfaultst()
elif mode == "segrestart":
    words = segrestart()
elif mode == "segff":
    words = segff()
elif mode == "segfftrim":
    words = segff(trim=True)
elif mode == "segfftrap":
    words = segff(first=True)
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
# Optional 3rd argument "dcon" prepends an MHCR.DE=1 enable so the same
# non-trapping row can be run with the D-cache ON (distinct from the
# rvv_mem_via_lsu RTL switch).  Trap-address rows are not run in this mode
# because prepending words shifts their absolute EPC pins.
if len(sys.argv) > 3 and sys.argv[3] == "dcon":
    words = [addi(t0, x0, 2), csrw(MHCR, t0)] + words
out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n")
print("wrote %s: %d words mode=%s" % (out, len(words), mode))
