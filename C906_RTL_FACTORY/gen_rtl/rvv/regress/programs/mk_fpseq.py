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

The A3 family (Step 2e12) runs mixed-width arithmetic and writes a 16-byte
hash/status signature at 0x3000; regress/qemu/run_a3_qemu.py executes the same
instruction stream under qemu-riscv64 as an independent reference:

  a3vwadd/a3vwaddw/a3vwaddx/a3vwaddwx  vwadd[u]/vwsub[u] .vv/.vx/.wv/.wx
                                       across 2->4-register groups (e32/m2)
  a3vwsll    vwsll.vv/.vx/.vi e16/m2 plus e32/m1 shifts 32/63
  a3ext      vzext/vsext vf2 (e16/m1) and vf4 (e32/m1)
  a3ext8     vf4 at e32/m8 (LMUL=8 dest, legal highest-part overlap), vf8
  a3narrow/a3narrowx/a3narrowni  vnsrl/vnsra/vnclip[u] .wv/.wx/.wi incl.
             legal lowest-part narrowing overlap and shifts >= SEW
  a3frac     e16/mf2 widening, e8/mf2 narrowing, legal overlap at e16/m1
  a3maxgrp   max legal EMUL=8 widening add/MUL and narrowing
  a3lmul8    e8/m8 vl128 vsmul over the full 8-register groups
  a3vsmul    vsmul.vv e8 all four vxrm modes with vcsr/vxsat readback
  a3vsmulx   vsmul.vx e8/e16 vxsat set/write/clear sticky and rounding
  a3vsmul64  e64/e32 vsmul vv/vx saturation and rounding
  a3wmul/a3wmulx/a3wmacc/a3wmaccx  widening multiply/MAC signed roles
  a3interleave  scalar MUL/MULH, scalar FP add/mul and RVV widening
                multiply/MAC/vsmul interleaved
  a3ctx      save/restore v8..v10 and vtype/vl/vstart/vcsr around A3 ops
  a3irq      +RVV_IRQ_ARITH injection while the math engine is busy; slot3
             expected status 0x80000b00 (MEIP=11, vstart=0)
  a3flush    younger illegal instruction -> trap flush while the older
             vsmul result must survive; slot3 expected 0x00020000
  a3masklog  vmandn/vmand/vmor/vmxor/vmorn/vmnand/vmnor/vmxnor.mm on raw
             mask bits (VLEN=128, vl=80/vstart=6, plus vd=0 vmxnor shadow)
  a3merge    vmerge.vvm/.vxm/.vim at e8 (vl10/vstart2) and e32 (vl3/vstart1),
             old-vd tails and vl=0 / vstart==vl no-ops
  a3move     vmv.v.v/.v.x/.v.i at e8/e32, vd=0 move and vl=0 no-op
  a3fpmove   vfmv.v.f / vfmerge.vfm at e16/e32/e64 with NaN-boxed and
             misboxed scalars, masked merge, old-vd tails and vl=0 no-op
  a3carry    vadc/vsbc/vmadc/vmsbc .vvm/.vxm/.vim and unmasked vmadc/vmsbc
             at e8/m2 and e16/e32/e64, carry v0 bits, vstart tails, mask dest
  a3zvbb     vandn.vv/vx and vbrev8/vrev8/vbrev/vclz/vctz/vcpop.v across
             SEWs with masked forms and vstart tails
  a3vmvnr    vmv1r/2r/4r/8r.v with SEW-scaled vstart, vl ignored, group
             boundary offset and v0 destination shadow
  a3scalarmove  vmv.s.x/vmv.x.s/vfmv.s.f/vfmv.f.s at all SEWs, NaN-boxing,
             misboxed scalar, vl=0/vstart==vl no-ops and dependent consumes
  a3maskcnt  vcpop.m/vfirst.m across vl 0/1/63/64/65/80/127/128, masked by v0

usage: mk_fpseq.py <out.pat> <mode>
"""
import io
import os
import sys

def enc_i(op, rd, f3, rs1, imm):  return ((imm & 0xfff) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op
def andi(rd, rs1, imm):          return enc_i(0x13, rd, 7, rs1, imm)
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


def _m4_handler_cont(p, mtvec_slot, cont):
    """Trap handler variant that resumes at a fixed continuation byte
    address instead of mepc+skip.  Required for imprecise (asynchronous)
    traps: mepc is the next-pc of whatever instruction retires when the
    error is accepted, so resuming relative to it can land mid-sequence."""
    emit = p.append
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
    """2e6/2e34: AXI response-error path via the AHB err_gen window.  A
    scalar load/store to 0x1f020000 reaches axi2ahb -> hsel_s3 err_gen,
    which returns an AXI SLVERR.  The load takes an access fault (cause 5,
    mtval 0x1f020000) delivered asynchronously by the LFB/DA path, so mepc
    is the next instruction (0x60) and the handler's skip=0 resumes it.
    The store's B-channel SLVERR is now consumed by aq_biu_write_channel
    (2e34): it is delivered through the same asynchronous mailbox as an
    imprecise store/AMO access fault (cause 7, mtval = write AW address);
    mepc is the next-pc of whatever retires when the trap is taken, so the
    handler resumes at a fixed continuation rather than mepc+skip.  The
    handler records cause/mepc/mtval/vstart at 0x3000.  Sig 0x3000 =
    cause/mepc/mtval/vstart; dst2010 marker."""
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
    cont = len(p) * 4
    _m4_marker(p, 0x2010)
    emit(jal(x0, 0))
    if store:
        _m4_handler_cont(p, mtvec_slot, cont)
    else:
        _m4_handler(p, mtvec_slot, skip=0)
    return p


def m6axild():
    return _m6_axi_err_row(False)


def m6axist():
    return _m6_axi_err_row(True)


def _m6_axi_vec_row(store):
    """2e6/2e34: vector AXI response-error path.  A vector load/store
    targets 0x1f020000 (axi2ahb -> err_gen SLVERR).  The load traps cause 5
    at mepc=0x90 (the vector load instruction), mtval 0x1f020000, vstart 0;
    the handler records mcause/mepc/mtval/vstart and jumps to a fixed
    continuation after the vector op so an asynchronous LFB error cannot
    loop.  The vector store's B-channel SLVERR is consumed by
    aq_biu_write_channel (2e34) and delivered through the asynchronous
    mailbox as an imprecise store/AMO access fault (cause 7, mtval = write
    AW address); there are no vstart semantics for an asynchronous error.
    Sig 0x3000 = cause/mepc/mtval/vstart; dst2010 marker."""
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


# ============================================================================
# A3 (2e12) full-core mixed-width arithmetic differential rows
#
# Each row runs real A3 instructions in a full core program and writes a
# deterministic signature into 0x3000..0x301f.  The expected signature comes
# from the same .pat program executed under qemu-riscv64 (user mode) with the
# one privileged mstatus enable NOPed; run_a3_qemu.py is the reference bridge.
# Rows keep their chosen data/widths here so a QEMU-only reference does not
# depend on any RTL model.
# ============================================================================

VSTART = 0x008
VXSAT = 0x009
VXRM = 0x00a
VCSR = 0x00f


def vaop(funct3, funct6, vd, vs2, vs1):
    """Vector OP-V arithmetic word (vm=1) with funct3 selecting the form."""
    return (((funct6 & 0x3f) << 26) | (1 << 25) | ((vs2 & 31) << 20) |
            ((vs1 & 31) << 15) | ((funct3 & 7) << 12) |
            ((vd & 31) << 7) | 0x57)


def a3_vaop_vm(funct3, funct6, vm, vd, vs2, vs1):
    """OP-V word with an explicit vm bit (vmerge uses vm=0, moves vm=1)."""
    return (((funct6 & 0x3f) << 26) | ((1 if vm else 0) << 25) |
            ((vs2 & 31) << 20) | ((vs1 & 31) << 15) |
            ((funct3 & 7) << 12) | ((vd & 31) << 7) | 0x57)


def a3_vopvv(funct6, vd, vs2, vs1):    return vaop(0, funct6, vd, vs2, vs1)
def a3_vopvx(funct6, vd, vs2, rs1):    return vaop(4, funct6, vd, vs2, rs1)
def a3_vopvi(funct6, vd, vs2, imm):    return vaop(3, funct6, vd, vs2, imm)
def a3_vopmvv(funct6, vd, vs2, vs1):   return vaop(2, funct6, vd, vs2, vs1)
def a3_vopmvx(funct6, vd, vs2, rs1):   return vaop(6, funct6, vd, vs2, rs1)
def a3_vext(sel, vd, vs2):             return vaop(2, 0x12, vd, vs2, sel)


def _a3_load_reg_e8(p, reg, addr):
    """Load one full 16-byte register at e8/m1/vl=16 from `addr`."""
    p.append(addi(t0, x0, 16))
    p.append(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
    li(p, t1, addr)
    p.append(vle8(reg, t1))
    p.append(FENCE_IORW)


def _a3_store_reg_e8(p, reg, addr):
    """Spill one full 16-byte register at e8/m1/vl=16 to `addr`."""
    p.append(addi(t0, x0, 16))
    p.append(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
    li(p, t1, addr)
    p.append(vse8(reg, t1))
    p.append(FENCE_IORW)

A3_VSMUL = 0x27
A3_VWSLL = 0x35
A3_VNSRL = 0x2c
A3_VNSRA = 0x2d
A3_VNCLIPU = 0x2e
A3_VNCLIP = 0x2f
A3_VWADDU = 0x30
A3_VWADD = 0x31
A3_VWSUBU = 0x32
A3_VWSUB = 0x33
A3_VWADDUW = 0x34
A3_VWADDW = 0x35
A3_VWSUBUW = 0x36
A3_VWSUBW = 0x37
A3_VWMULU = 0x38
A3_VWMULSU = 0x3a
A3_VWMUL = 0x3b
A3_VWMACCU = 0x3c
A3_VWMACC = 0x3d
A3_VWMACCUS = 0x3e
A3_VWMACCSU = 0x3f


def _a3_prologue(p):
    emit = p.append
    li(p, t0, 0x6200)                # FS=3, VS=Initial
    emit(csrw(MSTATUS, t0))
    li(p, a2, 0x3000)                # signature window


def _a3_pat(nwords, seed=0x13579bdf):
    """Deterministic mixed-sign 32-bit words for differential data."""
    out = []
    x = seed & 0xffffffff
    for i in range(nwords):
        x = (1103515245 * x + 12345) & 0xffffffff
        # mix in boundary bytes so signed/unsigned and saturation differ
        if i % 8 == 0:
            x ^= 0x80008000
        elif i % 8 == 3:
            x ^= 0x7fff7fff
        out.append(x)
    return out


def _a3_seed_load(p, regs, words_by_reg, base=0x2400):
    """Write four words per listed register to `base` (16B strides) and load
    each listed vector register with vle8 at e8/m1/vl16."""
    emit = p.append
    li(p, a0, base)
    for idx, reg in enumerate(regs):
        ws = words_by_reg[reg]
        assert len(ws) == 4, (reg, len(ws))
        for k, w in enumerate(ws):
            li(p, t0, w & 0xffffffff)
            emit(sw(t0, a0, 16 * idx + 4 * k))
    emit(FENCE_IORW)
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
    for idx, reg in enumerate(regs):
        li(p, t1, base + 16 * idx)
        emit(vle8(reg, t1))


def _a3_setvl(p, avl, sew_l2, lmul, ta=0, ma=0):
    p.append(addi(t0, x0, avl))
    p.append(vsetvli(x0, t0, vt(sew_l2, lmul, ta=ta, ma=ma)))


def _a3_hash_mem(p, addr, nbytes, slot, extra=None):
    """Order-sensitive 64-bit rotate/xor hash of `nbytes` bytes at `addr`
    (optionally also folding register `extra`), folded to one 32-bit word at
    signature word `slot`."""
    emit = p.append
    li(p, a0, addr)
    li(p, t4, 0)
    for off in range(0, nbytes, 8):
        emit(slli(t3, t4, 7))
        emit(srli(t5, t4, 57))
        emit(or_(t3, t3, t5))
        emit(ld(t5, a0, off))
        emit(xor_(t4, t3, t5))
    if extra is not None:
        emit(slli(t3, t4, 7))
        emit(srli(t5, t4, 57))
        emit(or_(t3, t3, t5))
        emit(xor_(t4, t3, extra))
    emit(srli(t3, t4, 32))
    emit(add(t4, t4, t3))
    emit(sw(t4, a2, 4 * slot))


def _a3_spill_xor(p, reg, nregs, spill=0x2800, slot=0):
    """Spill `nregs` registers as bytes and write one 32-bit hash word to
    signature word `slot` (the full-core signature window is 16 bytes)."""
    emit = p.append
    p.append(addi(t0, x0, 16))
    p.append(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
    for k in range(nregs):
        li(p, t1, spill + 16 * k)
        emit(vse8(reg + k, t1))
    emit(FENCE_IORW)
    _a3_hash_mem(p, spill, 16 * nregs, slot)


def _a3_set_sig(p, slot, w0):
    li(p, t0, w0 & 0xffffffff); p.append(sw(t0, a2, 4 * slot))
def sd(rs2, rs1, imm):
    return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (3 << 12) | ((imm & 0x1f) << 7) | 0x23


def mul_rd(rd, rs1, rs2):
    return (1 << 25) | (rs2 << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x33


def mulh_rd(rd, rs1, rs2):
    return (1 << 25) | (rs2 << 20) | (rs1 << 15) | (1 << 12) | (rd << 7) | 0x33


def fmul_d(rd, rs1, rs2):
    return (0x09 << 25) | (rs2 << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x53


def fmv_x_d(rd, rs1):
    return (0x71 << 25) | (0 << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x53


def _a3_write_words(p, addr, words):
    li(p, a0, addr)
    for k, w in enumerate(words):
        li(p, t0, w & 0xffffffff)
        p.append(sw(t0, a0, 4 * k))


def _a3_reg_words(names, seed, overrides=None):
    """Expand a list of four-word register patterns by named seed."""
    out = {}
    for i, name in enumerate(names):
        if overrides and name in overrides:
            out[name] = overrides[name]
        else:
            out[name] = _a3_pat(4, (seed + 0x101 * (i + 1)) & 0xffffffff)
    return out


def a3_vwadd():
    """e32/m2 vl=8: widening add/sub (all four .vv forms) across a 4-register
    destination group v8..v11 and 2-register sources v12..v15."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 16))
    words = _a3_reg_words(regs, 0x21000001)
    _a3_seed_load(p, regs, words)
    for slot, f6 in enumerate((A3_VWADD, A3_VWADDU, A3_VWSUB, A3_VWSUBU)):
        _a3_setvl(p, 8, 2, 1)            # e32, m2, vl=8
        emit(FENCE_IORW)
        emit(a3_vopmvv(f6, 8, 12, 14))
        _a3_spill_xor(p, 8, 4, slot=slot)
    emit(jal(x0, 0))
    return p


def a3_vwaddw():
    """e32/m2 vl=8: widening .wv add/sub forms; vs2 is a wide m4 group
    v16..v19, vs1 is narrow m2 v12..v13, destination m4 v8..v11."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 20)) + list(range(20, 24))
    regs = sorted(set(regs))
    words = _a3_reg_words(regs, 0x22000001)
    _a3_seed_load(p, regs, words)
    for slot, f6 in enumerate((A3_VWADDW, A3_VWADDUW, A3_VWSUBW, A3_VWSUBUW)):
        _a3_setvl(p, 8, 2, 1)
        emit(FENCE_IORW)
        emit(a3_vopmvv(f6, 8, 16, 12))
        _a3_spill_xor(p, 8, 4, slot=slot)
    emit(jal(x0, 0))
    return p


def a3_vwaddx():
    """e32/m2 vl=8: widening scalar .vx forms."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 16))
    words = _a3_reg_words(regs, 0x23000001)
    _a3_seed_load(p, regs, words)
    li(p, a5, 0x80000001)                # sign-relevant scalar
    for slot, f6 in enumerate((A3_VWADD, A3_VWADDU, A3_VWSUB, A3_VWSUBU)):
        _a3_setvl(p, 8, 2, 1)
        emit(FENCE_IORW)
        emit(a3_vopmvx(f6, 8, 12, a5))
        _a3_spill_xor(p, 8, 4, slot=slot)
    emit(jal(x0, 0))
    return p


def a3_vwaddwx():
    """e32/m2 vl=8: widening scalar .wx forms (wide vs2 m4 v16..v19)."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 12)) + list(range(16, 20))
    words = _a3_reg_words(regs, 0x24000001)
    _a3_seed_load(p, regs, words)
    li(p, a5, 0x80008001)            # negative e32 -> sign vs zero differ
    for slot, f6 in enumerate((A3_VWADDW, A3_VWADDUW, A3_VWSUBW, A3_VWSUBUW)):
        _a3_setvl(p, 8, 2, 1)
        emit(FENCE_IORW)
        emit(a3_vopmvx(f6, 8, 16, a5))
        _a3_spill_xor(p, 8, 4, slot=slot)
    emit(jal(x0, 0))
    return p


def a3_vwsll():
    """e16/m2 vl=16: vwsll.vv/.vx/.vi (dest e32 m4 v8..v11).  The vector
    shift operand includes 0, 15, 16 and 31; the immediate is 31."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 16))
    words = _a3_reg_words(regs, 0x25000001)
    # vs2 v12/v13 are data; vs1 v14/v15 are shift amounts e16 lanes: use
    # words that make each 16-bit lane controlled (0x001f0010 etc).
    words[14] = [0x001f0010, 0x00010000, 0x001f000f, 0x00020010]
    words[15] = [0x0000003f, 0x00000020, 0x00000021, 0x00000001]
    _a3_seed_load(p, regs, words)
    li(p, a5, 17)
    _a3_setvl(p, 16, 1, 1)
    emit(FENCE_IORW)
    emit(a3_vopvv(A3_VWSLL, 8, 12, 14))
    _a3_spill_xor(p, 8, 4, slot=0)
    _a3_setvl(p, 16, 1, 1)
    emit(FENCE_IORW)
    emit(a3_vopvx(A3_VWSLL, 8, 12, a5))
    _a3_spill_xor(p, 8, 4, slot=1)
    _a3_setvl(p, 16, 1, 1)
    emit(FENCE_IORW)
    emit(a3_vopvi(A3_VWSLL, 8, 12, 31))
    _a3_spill_xor(p, 8, 4, slot=2)
    # e32/m1 vl4: shift amounts include 32 and 63 (6-bit mask) and the
    # destination is 2-register e64/m2 v10..v11
    _a3_setvl(p, 4, 2, 0)
    emit(FENCE_IORW)
    emit(a3_vopvv(A3_VWSLL, 10, 12, 15))
    _a3_spill_xor(p, 10, 2, spill=0x2820, slot=3)
    emit(jal(x0, 0))
    return p


def a3_ext():
    """vzext/vsext vf2 (e16/m1, source e8/mf2) and vf4 (e32/m1, source
    e8/mf4), zero and sign extension, low-half only from fractional sources."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 13))
    words = _a3_reg_words(regs, 0x26000001)
    words[9] = [0x80fe7f01, 0x827f00ff, 0x7f8002fe, 0xff0081fe]
    words[10] = [0x807f80ff, 0x7f00ff80, 0x01fe7f81, 0xff7f00fe]
    words[11] = [0x807f8001, 0x7fff00ff, 0x80fe7f02, 0x00ff80fe]
    _a3_seed_load(p, regs, words)
    # vzext/vsext vf2: SEW=16, dest v8, source v9 (e8/mf2)
    for slot, (sel, f6) in enumerate(((6, 0x12), (7, 0x12))):
        _a3_setvl(p, 8, 1, 0)            # e16/m1 vl=8 -> 16 bytes
        emit(FENCE_IORW)
        emit(a3_vext(sel, 8, 9))
        _a3_spill_xor(p, 8, 1, spill=0x2800, slot=slot)
    # vzext/vsext vf4: SEW=32, dest v10, source v11 (e8/mf4)
    for slot, sel in ((2, 4), (3, 5)):
        _a3_setvl(p, 4, 2, 0)            # e32/m1 vl=4 -> 16 bytes
        emit(FENCE_IORW)
        emit(a3_vext(sel, 10, 11))
        _a3_spill_xor(p, 10, 1, spill=0x2810, slot=slot)
    emit(jal(x0, 0))
    return p


def a3_ext8():
    """LMUL=8 extension boundary and legal differing-EEW overlap:
    vzext/vsext.vf4 e32/m8 (dest v8..v15, source v12..v13 overlapping the
    high part), plus vf8 e64/m1 fractional-source extension."""
    p = []; emit = p.append; _a3_prologue(p)
    # seed dest v8..v15 and sources v12..v13/v16..v17/v24..v25 too; all regs
    # are loaded from memory so tails are deterministic.
    regs = list(range(8, 26))
    words = _a3_reg_words(regs, 0x27000001)
    # fill only 16 words? use all regs via helper
    _a3_seed_load(p, regs, words)
    _a3_setvl(p, 32, 2, 3)              # e32/m8 vl=32
    emit(FENCE_IORW)
    emit(a3_vext(4, 8, 14))             # vzext.vf4 v8, v14 (highest-part overlap)
    _a3_spill_xor(p, 8, 8, spill=0x2800, slot=0)
    # vsext.vf4 with a fresh dest v16..v23, source v24..v25 (no overlap)
    _a3_setvl(p, 32, 2, 3)
    emit(FENCE_IORW)
    emit(a3_vext(5, 16, 24))
    _a3_spill_xor(p, 16, 8, spill=0x2800, slot=1)
    # vzext/vsext vf8: e64/m1, source v9 low two bytes (e8/mf8)
    for slot, sel, dst, src in ((2, 2, 8, 9), (3, 3, 10, 11)):
        _a3_setvl(p, 2, 3, 0)            # e64/m1 vl=2
        emit(FENCE_IORW)
        emit(a3_vext(sel, dst, src))
        _a3_spill_xor(p, dst, 1, spill=0x2820, slot=slot)
    emit(jal(x0, 0))
    return p


def a3_narrow():
    """e16/m1 vl=8: narrowing .wv forms (source e32 m2 v8..v9, vector shift
    amount v11) with all four shift/clip operations."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 13))
    words = _a3_reg_words(regs, 0x28000001)
    # make source values exercise high bits and clipping
    words[8] = [0x7fff8000, 0x8000ffff, 0x12345678, 0x9abcdef0]
    words[9] = [0x01020304, 0xfefdfe7f, 0x7f80ff00, 0x80ff017f]
    words[11] = [0x00140003, 0x0018000f, 0x00110000, 0x001f0008]
    _a3_seed_load(p, regs, words)
    for slot, f6 in enumerate((A3_VNSRL, A3_VNSRA, A3_VNCLIPU, A3_VNCLIP)):
        _a3_setvl(p, 8, 1, 0)            # e16/m1 vl=8
        emit(FENCE_IORW)
        emit(a3_vopvv(f6, 10, 8, 11))    # dest v10, source v8/v9, shifts v11
        _a3_spill_xor(p, 10, 1, spill=0x2800, slot=slot)
    emit(jal(x0, 0))
    return p


def a3_narrowx():
    """e16/m1 vl=8: narrowing .wx and .wi shift/clip forms, and legal
    narrowing overlap dest v8 inside source group v8/v9."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 12))
    words = _a3_reg_words(regs, 0x29000001)
    words[8] = [0x7fff8000, 0x8000ffff, 0x12345678, 0x9abcdef0]
    words[9] = [0x01020304, 0xfefdfe7f, 0x7f80ff00, 0x80ff017f]
    words[10] = [0x00000004, 0xffffffff, 0x0000000f, 0x80000003]
    words[11] = [0x00000002, 0xfffffff8, 0x00000001, 0x00000000]
    _a3_seed_load(p, regs, words)
    li(p, a5, 19)
    # vnsrl.wx/sra.wx/clip.wx using scalar shift 19
    for slot, f6 in enumerate((A3_VNSRL, A3_VNSRA, A3_VNCLIPU, A3_VNCLIP)):
        _a3_setvl(p, 8, 1, 0)
        emit(FENCE_IORW)
        emit(a3_vopvx(f6, 10, 8, a5))    # dest v10, source v8/v9
        _a3_spill_xor(p, 10, 1, spill=0x2800, slot=slot)
    emit(jal(x0, 0))
    return p


def a3_narrowni():
    """e16/m1 vl=8: narrowing .wi forms (all four) with legal dest-source
    overlap vnsrl.wi v8, v8, 3 (lowest-numbered part of source group)."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 12))
    words = _a3_reg_words(regs, 0x2a000001)
    words[8] = [0x7fff8000, 0x8000ffff, 0x12345678, 0x9abcdef0]
    words[9] = [0x01020304, 0xfefdfe7f, 0x7f80ff00, 0x80ff017f]
    _a3_seed_load(p, regs, words)
    # non-overlap forms first, into v10, then the overlapping vnsrl into v8
    for slot, f6 in enumerate((A3_VNSRA, A3_VNCLIPU, A3_VNCLIP)):
        _a3_setvl(p, 8, 1, 0)
        emit(FENCE_IORW)
        emit(a3_vopvi(f6, 10, 8, 19))
        _a3_spill_xor(p, 10, 1, spill=0x2800, slot=slot)
    _a3_setvl(p, 8, 1, 0)
    emit(FENCE_IORW)
    emit(a3_vopvi(A3_VNSRL, 8, 8, 19))
    _a3_spill_xor(p, 8, 1, spill=0x2810, slot=3)
    emit(jal(x0, 0))
    return p


def a3_frac():
    """Fractional-LMUL widening/narrowing plus legal differing-EEW widening
    overlap: e16/mf2 vwadd.vv, e8/mf2 vnsrl.wi, narrowing overlap and
    widening high-part overlap at e32/m2."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 16))
    words = _a3_reg_words(regs, 0x2b000001)
    _a3_seed_load(p, regs, words)
    # 1) e16/mf2 vwadd.vv: dest e32/m1 v8, sources e16/mf2 v9/v10
    _a3_setvl(p, 4, 1, 7)                # e16/mf2 vl=4
    emit(FENCE_IORW)
    emit(a3_vopmvv(A3_VWADD, 8, 9, 10))
    _a3_spill_xor(p, 8, 1, spill=0x2800, slot=0)
    # 2) e8/mf2 vnsrl.wi: dest e8/mf2 v11, source e16/m1 v12
    _a3_setvl(p, 8, 0, 7)                # e8/mf2 vl=8
    emit(FENCE_IORW)
    emit(a3_vopvi(A3_VNSRL, 11, 12, 12))
    _a3_spill_xor(p, 11, 1, spill=0x2810, slot=1)
    # 3) legal narrowing overlap: vnsrl.wi v8, v8/v9 (e16/m1, low overlap)
    _a3_setvl(p, 8, 1, 0)
    emit(FENCE_IORW)
    emit(a3_vopvi(A3_VNSRL, 8, 8, 19))
    _a3_spill_xor(p, 8, 1, spill=0x2820, slot=2)
    # 4) legal widening high-part overlap: vwadd.vv v8..v11, vs2 v10/v11,
    #    vs1 v12/v13 (e32/m2, source EMUL>=1, overlap in high dest part)
    _a3_setvl(p, 8, 2, 1)
    emit(FENCE_IORW)
    emit(a3_vopmvv(A3_VWADD, 8, 10, 12))
    _a3_spill_xor(p, 8, 4, spill=0x2830, slot=3)
    emit(jal(x0, 0))
    return p


def a3_vsmul():
    """vsmul.vv e8/m1 vl=16 under all four vxrm modes, with vxsat/vcsr
    readback.  Each mode writes one checksum word and one vcsr word."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 12))
    words = _a3_reg_words(regs, 0x2c000001)
    # e8 operand pairs chosen so all four vxrm modes differ:
    # (8,8)=64 -> product low byte 0x40; (6,11)=66 -> 0x42;
    # (4,8)=32 -> 0x20; plus saturation (0x80,0x80) and mixed signs.
    vs2_b = bytes([8, 8, 6, 4, 0x80, 0x7f, 0xff, 0x01,
                   3, 5, 7, 9, 10, 11, 12, 13])
    vs1_b = bytes([8, 8, 11, 8, 0x80, 0x7f, 0x80, 0x7f,
                   5, 7, 9, 11, 13, 15, 17, 19])
    words[9] = [int.from_bytes(vs2_b[4*i:4*i+4], "little") for i in range(4)]
    words[10] = [int.from_bytes(vs1_b[4*i:4*i+4], "little") for i in range(4)]
    _a3_seed_load(p, regs, words)
    for mode in range(4):
        li(p, t1, mode); emit(csrw(VXRM, t1))
        emit(csrw(VXSAT, x0))            # clear sticky saturation
        _a3_setvl(p, 16, 0, 0)           # e8/m1 vl=16 (16 bytes)
        emit(FENCE_IORW)
        emit(a3_vopvv(A3_VSMUL, 8, 9, 10))
        emit(FENCE_IORW)
        # read vcsr before the spill vsetvli clobbers t0 only; keep in a5
        emit(csrr(a5, VCSR))
        p.append(addi(t0, x0, 16))
        p.append(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
        li(p, t1, 0x2800)
        emit(vse8(8, t1))
        emit(FENCE_IORW)
        _a3_hash_mem(p, 0x2800, 16, mode, extra=a5)
    emit(jal(x0, 0))
    return p


def a3_vsmulx():
    """vsmul.vx e8/m1 vl=16 with scalar saturation tests and vxsat
    write/clear/sticky semantics."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 11))
    words = _a3_reg_words(regs, 0x2d000001)
    # e8 lanes: -128, 127, 1, -1, 64, ... to test saturation and rounding
    vs2_b = bytes([0x80, 0x7f, 0x01, 0xff, 0x40, 0xc0, 0x02, 0xfe,
                   0x10, 0x20, 0x30, 0x8f, 0x7e, 0x81, 0x7b, 0x85])
    words[9] = [int.from_bytes(vs2_b[4*i:4*i+4], "little") for i in range(4)]
    _a3_seed_load(p, regs, words)
    # op1: clear vxsat, scalar -128 -> saturation, read vcsr
    li(p, t1, 0); emit(csrw(VXRM, t1)); emit(csrw(VXSAT, x0))
    li(p, a5, 0x80)
    _a3_setvl(p, 16, 0, 0); emit(FENCE_IORW)
    emit(a3_vopvx(A3_VSMUL, 8, 9, a5)); emit(FENCE_IORW)
    emit(csrr(a4, VCSR))
    p.append(addi(t0, x0, 16)); p.append(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
    li(p, t1, 0x2800); emit(vse8(8, t1)); emit(FENCE_IORW)
    _a3_hash_mem(p, 0x2800, 16, 0, extra=a4)
    # op2: write vxsat=1, scalar 0x40 non-sat -> sticky stays 1
    li(p, t1, 1); emit(csrw(VXSAT, t1))
    li(p, a5, 0x40)
    _a3_setvl(p, 16, 0, 0); emit(FENCE_IORW)
    emit(a3_vopvx(A3_VSMUL, 10, 9, a5)); emit(FENCE_IORW)
    emit(csrr(a4, VCSR))
    p.append(addi(t0, x0, 16)); p.append(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
    li(p, t1, 0x2810); emit(vse8(10, t1)); emit(FENCE_IORW)
    _a3_hash_mem(p, 0x2810, 16, 1, extra=a4)
    # op3: clear vxsat, scalar 0x40 non-sat -> vcsr = 0
    emit(csrw(VXSAT, x0))
    _a3_setvl(p, 16, 0, 0); emit(FENCE_IORW)
    emit(a3_vopvx(A3_VSMUL, 8, 9, a5)); emit(FENCE_IORW)
    emit(csrr(a4, VCSR))
    p.append(addi(t0, x0, 16)); p.append(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
    li(p, t1, 0x2820); emit(vse8(8, t1)); emit(FENCE_IORW)
    _a3_hash_mem(p, 0x2820, 16, 2, extra=a4)
    # op4: e16/m1 vx scalar 0x4000, vxrm=rne
    li(p, t1, 1); emit(csrw(VXRM, t1)); emit(csrw(VXSAT, x0))
    li(p, a5, 0x4000)
    _a3_setvl(p, 8, 1, 0); emit(FENCE_IORW)
    emit(a3_vopvx(A3_VSMUL, 8, 9, a5)); emit(FENCE_IORW)
    emit(csrr(a4, VCSR))
    p.append(addi(t0, x0, 16)); p.append(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
    li(p, t1, 0x2830); emit(vse8(8, t1)); emit(FENCE_IORW)
    _a3_hash_mem(p, 0x2830, 16, 3, extra=a4)
    emit(jal(x0, 0))
    return p


def _a3_wmul_mode(scalar=False):
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 13))
    words = _a3_reg_words(regs, 0x2e000001 if not scalar else 0x2f000001)
    words[10] = [0x80017fff, 0xfffe8000, 0x807f7f01, 0x017f8001]
    words[11] = [0x7f80807f, 0x80ff7f80, 0x7f7f8080, 0xff01fe02]
    _a3_seed_load(p, regs, words)
    if scalar:
        li(p, a5, 0x8181)            # low e8 byte 0x81 is negative
        ops = ((A3_VWMULU, 8, 12, a5, True), (A3_VWMULSU, 8, 12, a5, True),
               (A3_VWMUL, 8, 12, a5, True))
    else:
        ops = ((A3_VWMULU, 8, 12, 10, False), (A3_VWMULSU, 8, 12, 10, False),
               (A3_VWMUL, 8, 12, 10, False))
    for slot, (f6, vd, vs2, src, is_x) in enumerate(ops):
        _a3_setvl(p, 16, 0, 0)           # e8/m1 vl=16 -> dest e16/m2 v8..v9
        emit(FENCE_IORW)
        if is_x: emit(a3_vopmvx(f6, vd, vs2, src))
        else:    emit(a3_vopmvv(f6, vd, vs2, src))
        _a3_spill_xor(p, vd, 2, spill=0x2800, slot=slot)
    _a3_set_sig(p, 3, 0x7ac0)
    emit(jal(x0, 0))
    return p


def a3_wmul():     return _a3_wmul_mode(False)
def a3_wmulx():    return _a3_wmul_mode(True)


def a3_wmacc():
    """Widening multiply-add .vv forms: vwmaccu.vv, vwmacc.vv,
    vwmaccsu.vv, with accumulator in v8..v9 and sources v12/v10."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 13))
    words = _a3_reg_words(regs, 0x30000001)
    words[8] = [0x12345678, 0x9abcdef0, 0x0fedcba9, 0x87654321]
    words[9] = [0x7f80ff00, 0x80ff017f, 0x11223344, 0x55667788]
    words[10] = [0x80017fff, 0xfffe8000, 0x807f7f01, 0x017f8001]
    words[11] = [0x7f80807f, 0x80ff7f80, 0x7f7f8080, 0xff01fe02]
    words[12] = [0x80017fff, 0xfffe8000, 0x807f7f01, 0x017f8001]
    _a3_seed_load(p, regs, words)
    # vwmaccu.vv vd=v8, vs2 unsigned v12, vs1 unsigned v11
    for slot, (f6, vs2, vs1) in enumerate(((A3_VWMACCU, 12, 11),
                                           (A3_VWMACC, 12, 11),
                                           (A3_VWMACCSU, 12, 11))):
        # vwmaccsu.vv: assembler syntax vd, vs1(signed), vs2(unsigned)
        # Conventional operand order for the RTL encoder is (vs2, vs1) from
        # the assembler fields: signed source is vs1, unsigned is vs2.
        _a3_setvl(p, 16, 0, 0)
        emit(FENCE_IORW)
        emit(a3_vopmvv(f6, 8, vs2, vs1))
        _a3_spill_xor(p, 8, 2, spill=0x2800, slot=slot)
    _a3_set_sig(p, 3, 0x7ac0)
    emit(jal(x0, 0))
    return p


def a3_wmaccx():
    """Scalar widening multiply-add rows: vwmaccu.vx, vwmacc.vx,
    vwmaccsu.vx and vwmaccus.vx."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 13))
    words = _a3_reg_words(regs, 0x31000001)
    words[8] = [0x12345678, 0x9abcdef0, 0x0fedcba9, 0x87654321]
    words[9] = [0x7f80ff00, 0x80ff017f, 0x11223344, 0x55667788]
    words[12] = [0x80017fff, 0xfffe8000, 0x807f7f01, 0x017f8001]
    words[11] = [0x7f80807f, 0x80ff7f80, 0x7f7f8080, 0xff01fe02]
    _a3_seed_load(p, regs, words)
    li(p, a5, 0x8181)
    for slot, (f6, vs2, vs1, scalar) in enumerate((
            (A3_VWMACCU, 12, 11, True), (A3_VWMACC, 12, 11, True),
            (A3_VWMACCSU, 12, 11, True), (A3_VWMACCUS, 12, 11, True))):
        _a3_setvl(p, 16, 0, 0)
        emit(FENCE_IORW)
        if scalar:
            if f6 == A3_VWMACCUS:
                # vwmaccus.vx vd, rs1, vs2 : scalar is signed? The encoder
                # field forms still put the scalar in rs1.
                emit(a3_vopmvx(f6, 8, vs2, a5))
            else:
                emit(a3_vopmvx(f6, 8, vs2, a5))
        else:
            emit(a3_vopmvv(f6, 8, vs2, vs1))
        _a3_spill_xor(p, 8, 2, spill=0x2800, slot=slot)
    emit(jal(x0, 0))
    return p



def a3_ctx():
    """Vector context save/restore around A3 arithmetic.  Save A's v8..v10
    bytes and vtype/vl/vstart/vcsr, run B's A3 vsmul on different data and
    config, restore A, then run A's vsmul with the restored state.  Slots:
    hash(A result + vcsr), restored CSR readback hash, hash(B result), and
    hash of restored source bytes."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = [8, 9, 10]
    aw = _a3_reg_words(regs, 0x32000001)
    a_b = bytes([8, 8, 6, 4, 0x80, 0x7f, 0xff, 0x01,
                 3, 5, 7, 9, 10, 11, 12, 13])
    a_c = bytes([8, 8, 11, 8, 0x80, 0x7f, 0x80, 0x7f,
                 5, 7, 9, 11, 13, 15, 17, 19])
    aw[9] = [int.from_bytes(a_b[4*i:4*i+4], "little") for i in range(4)]
    aw[10] = [int.from_bytes(a_c[4*i:4*i+4], "little") for i in range(4)]
    _a3_seed_load(p, regs, aw)
    # A context: e8/m1 vl16, vxrm=1, vxsat=0
    li(p, t1, 1); emit(csrw(VXRM, t1)); emit(csrw(VXSAT, x0))
    _a3_setvl(p, 16, 0, 0); emit(FENCE_IORW)
    # save A vector bytes to 0x2600
    for k in range(3):
        li(p, t1, 0x2600 + 16 * k)
        emit(vse8(8 + k, t1))
    emit(FENCE_IORW)
    # save CSRs to 0x2630
    li(p, a0, 0x2630)
    emit(csrr(t1, 0xc21)); emit(sw(t1, a0, 0))     # vtype
    emit(csrr(t1, 0xc20)); emit(sw(t1, a0, 4))     # vl
    emit(csrr(t1, VSTART)); emit(sw(t1, a0, 8))
    emit(csrr(t1, VCSR)); emit(sw(t1, a0, 12))
    # B context: different vectors at 0x2500 (48 bytes)
    bw = []
    for i in range(12):
        bw.append((0x91e10da5 * (i + 1) + 0x13572468) & 0xffffffff)
    _a3_write_words(p, 0x2500, bw)
    _a3_setvl(p, 16, 0, 0); emit(FENCE_IORW)
    for k in range(3):
        li(p, t1, 0x2500 + 16 * k); emit(vle8(8 + k, t1))
    li(p, t1, 2); emit(csrw(VXRM, t1)); li(p, t1, 1); emit(csrw(VXSAT, t1))
    _a3_setvl(p, 8, 1, 0); emit(FENCE_IORW)       # e16/m1 vl8
    emit(a3_vopvv(A3_VSMUL, 8, 9, 10)); emit(FENCE_IORW)
    # verify B is live: hash v8 into slot2 (later code writes slot2)
    p.append(addi(t0, x0, 16)); p.append(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
    li(p, t1, 0x2820); emit(vse8(8, t1)); emit(FENCE_IORW)
    _a3_hash_mem(p, 0x2820, 16, 2)
    # restore A register bytes
    _a3_setvl(p, 16, 0, 0); emit(FENCE_IORW)
    for k in range(3):
        li(p, t1, 0x2600 + 16 * k); emit(vle8(8 + k, t1))
    # restore A CSR state (vsetvl with saved vtype/vl, then vstart/vcsr)
    li(p, a0, 0x2630)
    emit(lw(t1, a0, 0)); emit(lw(t2, a0, 4))
    emit(vsetvl(x0, t2, t1))
    emit(lw(t1, a0, 8)); emit(csrw(VSTART, t1))
    emit(lw(t1, a0, 12)); emit(csrw(VCSR, t1))
    emit(FENCE_IORW)
    # A arithmetic continues under restored context
    emit(a3_vopvv(A3_VSMUL, 8, 9, 10)); emit(FENCE_IORW)
    emit(csrr(a5, VCSR))
    p.append(addi(t0, x0, 16)); p.append(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
    li(p, t1, 0x2800); emit(vse8(8, t1)); emit(FENCE_IORW)
    _a3_hash_mem(p, 0x2800, 16, 0, extra=a5)
    # read back restored CSRs into memory and hash
    li(p, a0, 0x2640)
    emit(csrr(t1, 0xc21)); emit(sw(t1, a0, 0))
    emit(csrr(t1, 0xc20)); emit(sw(t1, a0, 4))
    emit(csrr(t1, VSTART)); emit(sw(t1, a0, 8))
    emit(csrr(t1, VCSR)); emit(sw(t1, a0, 12))
    _a3_hash_mem(p, 0x2640, 16, 1)
    # hash restored source bytes v9/v10 to prove register state returned
    _a3_spill_xor(p, 9, 2, spill=0x2810, slot=3)
    emit(jal(x0, 0))
    return p


def a3_interleave():
    """Scalar integer MUL, scalar FP add/mul, and RVV A3 widening multiply /
    vsmul interleaved.  Four slots hash v8 (widening mul/mac), v14 (vsmul),
    scalar MUL results and FP results."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 15))
    words = _a3_reg_words(regs, 0x33000001)
    words[12] = [0x80017fff, 0xfffe8000, 0x807f7f01, 0x017f8001]
    words[10] = [0x7f80807f, 0x80ff7f80, 0x7f7f8080, 0xff01fe02]
    _a3_seed_load(p, regs, words)
    emit(csrw(VXRM, x0))
    # scalar inputs and FP constants
    li(p, a4, 0x12345)
    li(p, a5, 0x6789)
    li64(p, a3, 0x3ff8000000000000, t4)   # 1.5
    li64(p, s1, 0x4002000000000000, t4)   # 2.25
    emit(fmv_d_x(1, a3)); emit(fmv_d_x(2, s1))
    # 1: widening mul (MDU)
    _a3_setvl(p, 16, 0, 0); emit(FENCE_IORW)
    emit(a3_vopmvv(A3_VWMULU, 8, 12, 10))
    # 2: scalar MUL
    emit(mul_rd(t1, a4, a5))
    # 3: scalar FP chain
    emit(fadd_d(3, 1, 2))
    emit(fmul_d(4, 3, 1))
    emit(fmv_x_d(s0, 4))
    # 4: widening MAC depending on v8
    _a3_setvl(p, 16, 0, 0); emit(FENCE_IORW)
    emit(a3_vopmvv(A3_VWMACCU, 8, 12, 10))
    # 5: scalar MULH depending on scalar MUL
    emit(mulh_rd(t2, t1, a4))
    # 6: A3 vsmul into v14 (MDU low+high)
    _a3_setvl(p, 16, 0, 0); emit(FENCE_IORW)
    emit(a3_vopvv(A3_VSMUL, 14, 12, 10))
    # 7: scalar MUL after vector
    emit(mul_rd(t3, t2, a5))
    # 8: FP add after scalar mul
    emit(fadd_d(5, 3, 2))
    emit(fmv_x_d(s2, 5))
    # spill/hash vector results first
    _a3_spill_xor(p, 8, 2, spill=0x2800, slot=0)
    _a3_spill_xor(p, 14, 1, spill=0x2820, slot=1)
    # store scalar and FP results and hash them
    li(p, a0, 0x2840)
    emit(sd(t1, a0, 0)); emit(sd(t2, a0, 8)); emit(sd(t3, a0, 16))
    li(p, a0, 0x2860)
    emit(sd(s0, a0, 0)); emit(sd(s2, a0, 8))
    _a3_hash_mem(p, 0x2840, 24, 2)
    _a3_hash_mem(p, 0x2860, 16, 3)
    emit(jal(x0, 0))
    return p


def a3_maxgrp():
    """Maximum legal contact points: vwadd e32/m4 -> e64 EMUL8 (v8..v15),
    vwmulu e8/m4 -> e16 EMUL8 (v8..v15), and narrowing e16/m4 with source
    e32 EMUL8 (v16..v23)."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 24))
    words = _a3_reg_words(regs, 0x34000001)
    _a3_seed_load(p, regs, words)
    # vwadd.vv e32/m4 vl16: dest v8..v15, sources v16..v19 / v20..v23
    _a3_setvl(p, 16, 2, 2)
    emit(FENCE_IORW)
    emit(a3_vopmvv(A3_VWADD, 8, 16, 20))
    _a3_spill_xor(p, 8, 8, spill=0x2800, slot=0)
    # vwmulu.vv e8/m4 vl64: dest e16 EMUL8 v8..v15, sources v16..v19 / v20..v23
    _a3_setvl(p, 64, 0, 2)
    emit(FENCE_IORW)
    emit(a3_vopmvv(A3_VWMULU, 8, 16, 20))
    _a3_spill_xor(p, 8, 8, spill=0x2800, slot=1)
    # vnsrl.wi e16/m4 vl32: source e32 EMUL8 v16..v23, dest e16 m4 v8..v11
    _a3_setvl(p, 32, 1, 2)
    emit(FENCE_IORW)
    emit(a3_vopvi(A3_VNSRL, 8, 16, 19))
    _a3_spill_xor(p, 8, 4, spill=0x2800, slot=2)
    _a3_set_sig(p, 3, 0x7ac0)
    emit(jal(x0, 0))
    return p


def a3_lmul8():
    """LMUL=8 same-width A3 boundary: vsmul.vv e8/m8 vl128 over v8..v15
    (dest), v16..v23 (vs2) and v24..v31 (vs1)."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = list(range(8, 32))
    words = _a3_reg_words(regs, 0x35000001)
    # add saturating negative products at a few lanes
    words[16] = [0x807f8001, 0x7f80fffe, 0x80807f7f, 0x01ff0203]
    words[24] = [0x807f7f80, 0x807f8080, 0x7f7f8080, 0xff01fe02]
    _a3_seed_load(p, regs, words)
    emit(csrw(VXRM, x0)); emit(csrw(VXSAT, x0))
    _a3_setvl(p, 128, 0, 3)           # e8/m8 vl128
    emit(FENCE_IORW)
    emit(a3_vopvv(A3_VSMUL, 8, 16, 24))
    _a3_spill_xor(p, 8, 8, spill=0x2800, slot=0)
    # read vcsr and hash v8+csr; also spill second half hash for second word
    emit(csrr(a5, VCSR))
    _a3_hash_mem(p, 0x2800, 128, 1, extra=a5)
    _a3_set_sig(p, 2, 0x7ac0)
    _a3_set_sig(p, 3, 0)
    emit(jal(x0, 0))
    return p


def a3_vsmul64():
    """vsmul e64/m1 and e32/m1 vv/vx, including saturation and rounding."""
    p = []; emit = p.append; _a3_prologue(p)
    regs = [8, 9, 10, 11, 12]
    words = _a3_reg_words(regs, 0x36000001)
    # e64 lanes: -2^63 * -2^63 (sat), 2^63-1 * 2^63-1
    words[9] = [0x00000000, 0x80000000, 0xffffffff, 0x7fffffff]
    words[10] = [0x00000000, 0x80000000, 0xffffffff, 0x7fffffff]
    # e32 lanes for second pair
    b9 = bytes([0x00,0x00,0x00,0x80, 0xff,0xff,0xff,0x7f,
                0x01,0x00,0x00,0x80, 0x02,0x00,0x00,0x7f])
    b10 = bytes([0x00,0x00,0x00,0x80, 0xff,0xff,0xff,0x7f,
                 0x00,0x00,0x00,0x80, 0x03,0x00,0x00,0x7f])
    words[11] = [int.from_bytes(b9[4*i:4*i+4], "little") for i in range(4)]
    words[12] = [int.from_bytes(b10[4*i:4*i+4], "little") for i in range(4)]
    _a3_seed_load(p, regs, words)
    # e64 vsmul.vv rnu
    _a3_setvl(p, 2, 3, 0); emit(FENCE_IORW)
    emit(a3_vopvv(A3_VSMUL, 8, 9, 10)); emit(FENCE_IORW)
    emit(csrr(a5, VCSR))
    p.append(addi(t0, x0, 16)); p.append(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
    li(p, t1, 0x2800); emit(vse8(8, t1)); emit(FENCE_IORW)
    _a3_hash_mem(p, 0x2800, 16, 0, extra=a5)
    # e64 vsmul.vx rne with scalar min-int
    li(p, t1, 1); emit(csrw(VXRM, t1)); emit(csrw(VXSAT, x0))
    li64(p, a3, 0x8000000000000000, t4)
    _a3_setvl(p, 2, 3, 0); emit(FENCE_IORW)
    emit(a3_vopvx(A3_VSMUL, 8, 9, a3)); emit(FENCE_IORW)
    emit(csrr(a5, VCSR))
    p.append(addi(t0, x0, 16)); p.append(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
    li(p, t1, 0x2810); emit(vse8(8, t1)); emit(FENCE_IORW)
    _a3_hash_mem(p, 0x2810, 16, 1, extra=a5)
    # e32 vsmul.vv rdn
    li(p, t1, 2); emit(csrw(VXRM, t1)); emit(csrw(VXSAT, x0))
    _a3_setvl(p, 4, 2, 0); emit(FENCE_IORW)
    emit(a3_vopvv(A3_VSMUL, 8, 11, 12)); emit(FENCE_IORW)
    emit(csrr(a5, VCSR))
    p.append(addi(t0, x0, 16)); p.append(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
    li(p, t1, 0x2820); emit(vse8(8, t1)); emit(FENCE_IORW)
    _a3_hash_mem(p, 0x2820, 16, 2, extra=a5)
    # e32 vsmul.vx rod scalar 0x80000000
    li(p, t1, 3); emit(csrw(VXRM, t1)); emit(csrw(VXSAT, x0))
    emit(addi(a4, x0, 1)); emit(slli(a4, a4, 31))
    _a3_setvl(p, 4, 2, 0); emit(FENCE_IORW)
    emit(a3_vopvx(A3_VSMUL, 8, 11, a4)); emit(FENCE_IORW)
    emit(csrr(a5, VCSR))
    p.append(addi(t0, x0, 16)); p.append(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
    li(p, t1, 0x2830); emit(vse8(8, t1)); emit(FENCE_IORW)
    _a3_hash_mem(p, 0x2830, 16, 3, extra=a5)
    emit(jal(x0, 0))
    return p


def _a3_bytes_regs(bs, nregs):
    """Split little-endian byte stream into four-word register chunks."""
    assert len(bs) == 16 * nregs
    return [[int.from_bytes(bs[16*r + 4*k:16*r + 4*k + 4], "little")
             for k in range(4)] for r in range(nregs)]


def csrrwi(rd, csr, uimm):         return enc_i(0x73, rd, 5, uimm & 0x1f, csr)
def csrrsi(rd, csr, uimm):         return enc_i(0x73, rd, 6, uimm & 0x1f, csr)
def csrrci(rd, csr, uimm):         return enc_i(0x73, rd, 7, uimm & 0x1f, csr)
C_NOP = 0x0001
def c_addi(rd, imm):
    assert rd != 0 and -32 <= imm < 32
    i = imm & 0x3f
    return (((i >> 5) & 1) << 12) | ((rd & 0x1f) << 7) | ((i & 0x1f) << 2) | 1
def c_bnez(rs1, offset):
    """CB-format C.BEQZ/C.BNEZ (funct3=111) with a byte offset."""
    assert 8 <= rs1 <= 15 and offset % 2 == 0 and -256 <= offset <= 254
    v = (offset >> 1) & 0xff
    return ((0x7 << 13) | (((v >> 7) & 1) << 12) |
            (((v >> 2) & 3) << 10) | (((rs1 - 8) & 7) << 7) |
            (((v >> 5) & 3) << 5) | ((v & 3) << 3) |
            (((v >> 4) & 1) << 2) | 1)
assert c_addi(9, -1) == 0x14fd
assert c_bnez(9, -2) == 0xfcfd and c_bnez(9, -6) == 0xfced


class _ByteProg:
    """Byte-accurate program image for RVC tests; append() accepts words."""
    def __init__(self):
        self.buf = bytearray()
    def append(self, word):
        assert 0 <= word <= 0xffffffff
        self.buf.extend(word.to_bytes(4, "little"))
    def extend(self, words):
        for w in words:
            self.append(w)
    def half(self, half):
        assert 0 <= half <= 0xffff
        self.buf.extend(half.to_bytes(2, "little"))
    def pc(self):
        return len(self.buf)
    def align4(self):
        if len(self.buf) % 4:
            self.half(C_NOP)
    def patch_w(self, off, word):
        assert off % 4 == 0
        self.buf[off:off + 4] = word.to_bytes(4, "little")
    def words(self):
        assert len(self.buf) % 4 == 0
        return [int.from_bytes(self.buf[i:i + 4], "little")
                for i in range(0, len(self.buf), 4)]


def _a3_retire_handler(p, emit, advance=False):
    li(p, t3, 0x2a00)
    emit(csrr(t0, MCAUSE)); emit(sw(t0, t3, 0))
    emit(srli(t1, t0, 32)); emit(sw(t1, t3, 4))
    emit(csrr(t0, MEPC));   emit(sw(t0, t3, 8))
    emit(csrr(t0, VSTART)); emit(sw(t0, t3, 12))
    emit(lw(t0, t3, 16)); emit(addi(t0, t0, 1)); emit(sw(t0, t3, 16))
    if advance:
        emit(csrr(t0, MEPC)); emit(addi(t0, t0, 4)); emit(csrw(MEPC, t0))
    emit(MRET)
    emit(jal(x0, 0))


CAP_VECTOR_CSRS = (0x008, 0x009, 0x00A, 0x00F, 0xC20, 0xC21, 0xC22)

def capgate():
    """Capability gating: with misa.V=0 all seven vector CSRs must trap for
    every CSR access form (register/immediate read/write/set/clear), and the
    vset/vector opcode families must trap too.  The handler counts traps and
    sums mcause; slots 0..3 are misa low32, mstatus, trap count (63 expected),
    and mcause sum (126 expected).  Run with +RVV_CAP_PROBE on the OFF model."""
    p = []; emit = p.append
    _a3_prologue(p)
    li(p, t0, 0x6600); emit(csrw(MSTATUS, t0))   # FS=3 + attempted VS=3
    emit(csrr(t0, 0x301)); emit(sw(t0, a2, 0))   # misa low32
    emit(csrr(t0, MSTATUS)); emit(sw(t0, a2, 4))
    emit(addi(s0, x0, 0))                         # trap count
    emit(addi(s1, x0, 0))                         # sum of mcause
    mtvec_slot = len(p); p.extend([0, 0, 0])
    for csr in CAP_VECTOR_CSRS:
        emit(csrrw(t1, csr, t0))
        emit(csrrs(t1, csr, t0))
        emit(csrrc(t1, csr, t0))
        emit(csrrwi(t1, csr, 1))
        emit(csrrsi(t1, csr, 1))
        emit(csrrci(t1, csr, 1))
        emit(csrrs(t1, csr, x0))                  # csrr read form
        emit(csrrw(x0, csr, t0))                  # csrw write-only form
    # vset/vector opcode gates (7 more expected traps)
    emit(addi(t0, x0, 4))
    emit(vsetvli(t1, t0, vt(0, 0)))
    emit(vsetvl(t1, t0, t0))
    emit(vsetivli(t1, 4, vt(0, 0)))
    emit(a3_vopvv(0x00, 1, 2, 3))                 # vadd.vv
    emit(a3_vaop_vm(3, 0x17, 1, 4, 0, 1))         # vmv.v.i v4,1
    li(p, a0, 0x2400)
    emit(vle8(8, a0))
    emit(vse8(8, a0))
    emit(sw(s0, a2, 8))
    emit(sw(s1, a2, 12))
    emit(jal(x0, 0))
    handler = len(p)
    emit(csrr(t0, MCAUSE))
    emit(addi(s0, s0, 1))
    emit(add(s1, s1, t0))
    emit(csrr(t0, MEPC)); emit(addi(t0, t0, 4)); emit(csrw(MEPC, t0))
    emit(MRET); emit(jal(x0, 0))
    assert handler * 4 < 2048, handler
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def a3_retire(stage=1):
    """Permanent retirement-freeze probe: a 50-iteration vadd.vi loop with
    scalar/vset instructions between vector ops and one asynchronous MEIP
    injection.  MSCRATCH selects the injection stage: 1=engine busy (the
    original temporary probe), 2=engine start, 3=RF writeback, 4=last beat,
    5=completion pulse.  Slots 0..2 are QEMU-differential (v1[0], iterations,
    v1[1]); slot3 records trap status (expected 0x0110b004)."""
    return _a3_retire_build_uncompressed(stage)


def _a3_retire_build_uncompressed(stage):
    p = []; emit = p.append
    _a3_prologue(p)
    li(p, t0, 0x800); emit(csrw(MIE, t0))
    mtvec_slot = len(p); p.extend([0, 0, 0])
    li(p, t0, 0x6208); emit(csrw(MSTATUS, t0))
    emit(vsetivli(x0, 4, vt(2, 0, 1, 1)))
    emit(a3_vaop_vm(3, 0x17, 1, 1, 0, 0))
    li(p, t0, stage); emit(csrw(MSCRATCH, t0))
    emit(addi(s0, x0, 0))
    li(p, s1, 50)
    loop = len(p)
    emit(a3_vopvi(0x00, 1, 1, 1))
    emit(addi(s0, s0, 1))
    emit(vsetivli(x0, 4, vt(2, 0, 1, 1)))
    emit(addi(s1, s1, -1))
    br = len(p); p.append(0)
    p[br] = bne(s1, x0, (loop - br) * 4)
    # tail: spill v1, write slot1, then status/handler
    li(p, a0, 0x2900)
    emit(vse32_m(1, a0)); emit(FENCE_IORW)
    emit(lw(t0, a0, 0)); emit(sw(t0, a2, 0))
    emit(sw(s0, a2, 4))
    emit(lw(t0, a0, 4)); emit(sw(t0, a2, 8))
    # status and handler (same status body but without spilling again)
    li(p, a0, 0x2a00)
    emit(lw(t0, a0, 0)); emit(lw(t1, a0, 4)); emit(lw(t2, a0, 8))
    emit(lw(t3, a0, 12)); emit(lw(t4, a0, 16))
    emit(srli(t1, t1, 63))
    li(p, t5, loop * 4); emit(sub(t2, t2, t5)); emit(andi(t2, t2, 0xfff))
    emit(andi(t0, t0, 0xf)); emit(slli(t0, t0, 12))
    emit(andi(t3, t3, 0xf)); emit(slli(t3, t3, 16))
    emit(andi(t4, t4, 0xf)); emit(slli(t4, t4, 20))
    emit(slli(t1, t1, 24))
    emit(or_(t0, t0, t1)); emit(or_(t0, t0, t3))
    emit(or_(t0, t0, t4)); emit(or_(t0, t0, t2))
    emit(sw(t0, a2, 12))
    emit(jal(x0, 0))
    handler = len(p)
    _a3_retire_handler(p, emit)
    assert handler * 4 < 2048, handler
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def a3_vtrap():
    """Precise p2g vector trap with a younger scalar in EX1: vfwadd.vv at
    SEW=64 (widening FP add/sub requires SEW=16/32) is an illegal vector-FP
    encoding, so it must trap (cause 2, EPC = its own PC) and the following
    addi must not commit first.  Slots 0/1/2 are QEMU-differential (post-trap
    v1 value 10, s0=0x2a, marker); slot3 records cause/count/vstart/mepc-
    offset -> expected 0x00102000."""
    p = []; emit = p.append
    _a3_prologue(p)
    mtvec_slot = len(p); p.extend([0, 0, 0])
    # Widening add/sub is legal only at SEW=16/32; e64 keeps the same
    # vfwadd.vv encoding illegal in the p2g decision stage (trap EPC=trap_pc,
    # cause 2, no younger commit).
    emit(vsetivli(x0, 4, vt(3, 0, 1, 1)))
    emit(a3_vaop_vm(3, 0x17, 1, 1, 0, 0))          # vmv.v.i v1,0
    trap_pc = len(p)
    emit(a3_vaop_vm(1, 0x30, 1, 1, 4, 5))          # vfwadd.vv v1,v4,v5 @e64 illegal
    emit(addi(s0, x0, 0x2a))                       # younger scalar
    emit(vsetivli(x0, 4, vt(2, 0, 1, 1)))
    emit(a3_vaop_vm(3, 0x17, 1, 1, 0, 0x0a))       # vmv.v.i v1,10
    li(p, a0, 0x2900)
    emit(vse32_m(1, a0)); emit(FENCE_IORW)
    emit(lw(t0, a0, 0)); emit(sw(t0, a2, 0))
    emit(sw(s0, a2, 4))
    li(p, t0, 0x7ac0); emit(sw(t0, a2, 8))
    li(p, a0, 0x2a00)
    emit(lw(t0, a0, 0)); emit(lw(t1, a0, 4)); emit(lw(t2, a0, 8))
    emit(lw(t3, a0, 12)); emit(lw(t4, a0, 16))
    emit(srli(t1, t1, 63))
    li(p, t5, trap_pc * 4); emit(sub(t2, t2, t5)); emit(andi(t2, t2, 0xfff))
    emit(andi(t0, t0, 0xf)); emit(slli(t0, t0, 12))
    emit(andi(t3, t3, 0xf)); emit(slli(t3, t3, 16))
    emit(andi(t4, t4, 0xf)); emit(slli(t4, t4, 20))
    emit(slli(t1, t1, 24))
    emit(or_(t0, t0, t1)); emit(or_(t0, t0, t3))
    emit(or_(t0, t0, t4)); emit(or_(t0, t0, t2))
    emit(sw(t0, a2, 12))
    emit(jal(x0, 0))
    handler = len(p)
    _a3_retire_handler(p, emit, advance=True)
    assert handler * 4 < 2048, handler
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def a3_retire_compressed(stage=1):
    """Compressed counterpart of the retirement probe: an 8-iteration loop
    of 32-bit vadd.vi, 16-bit c.addi and 16-bit c.bnez (8 bytes/iteration)
    with the same injection and status encoding as a3_retire.  QEMU
    differential slots: v1[0]=8, final c.addi counter=0, v1[1]=8."""
    p = _ByteProg(); emit = p.append
    _a3_prologue(p)
    li(p, t0, 0x800); emit(csrw(MIE, t0))
    mtvec_off = p.pc(); p.extend([0, 0, 0])
    li(p, t0, 0x6208); emit(csrw(MSTATUS, t0))
    emit(vsetivli(x0, 4, vt(2, 0, 1, 1)))
    emit(a3_vaop_vm(3, 0x17, 1, 1, 0, 0))
    li(p, t0, stage); emit(csrw(MSCRATCH, t0))
    li(p, s1, 8)
    p.align4()
    loop_off = p.pc()
    emit(a3_vopvi(0x00, 1, 1, 1))                  # 4 bytes
    p.half(c_addi(s1, -1))                         # 2 bytes
    br_off = p.pc()
    p.half(c_bnez(s1, loop_off - br_off))          # 2 bytes
    assert p.pc() - loop_off == 8 and p.pc() % 4 == 0
    li(p, a0, 0x2900)
    emit(vse32_m(1, a0)); emit(FENCE_IORW)
    emit(lw(t0, a0, 0)); emit(sw(t0, a2, 0))
    emit(sw(s1, a2, 4))
    emit(lw(t0, a0, 4)); emit(sw(t0, a2, 8))
    li(p, a0, 0x2a00)
    emit(lw(t0, a0, 0)); emit(lw(t1, a0, 4)); emit(lw(t2, a0, 8))
    emit(lw(t3, a0, 12)); emit(lw(t4, a0, 16))
    emit(srli(t1, t1, 63))
    li(p, t5, loop_off); emit(sub(t2, t2, t5)); emit(andi(t2, t2, 0xfff))
    emit(andi(t0, t0, 0xf)); emit(slli(t0, t0, 12))
    emit(andi(t3, t3, 0xf)); emit(slli(t3, t3, 16))
    emit(andi(t4, t4, 0xf)); emit(slli(t4, t4, 20))
    emit(slli(t1, t1, 24))
    emit(or_(t0, t0, t1)); emit(or_(t0, t0, t3))
    emit(or_(t0, t0, t4)); emit(or_(t0, t0, t2))
    emit(sw(t0, a2, 12))
    emit(jal(x0, 0))
    p.align4()
    handler_off = p.pc()
    _a3_retire_handler(p, emit)
    assert handler_off % 4 == 0 and handler_off < 2048, handler_off
    p.patch_w(mtvec_off, lui(t3, 0))
    p.patch_w(mtvec_off + 4, addi(t3, x0, handler_off))
    p.patch_w(mtvec_off + 8, csrw(MTVEC, t3))
    return p.words()


def _a3_fpw_loop(p, trap_reg=None):
    """Loop B of test_fpreempt shared by a3fpwloop/a3fpwirq/a3fpwctx:
    e32/m1 vl=2 widening FP add and f32->f64 conversion feeding two m2 vse64
    stores, with the scalar fld/fadd chain accumulating into a2 (64
    iterations), then the deterministic signature at 0x3000."""
    emit = p.append
    # input tables: fa={1.0,2.0}, fb={0.5,0.25}, fc={0.125,0.0625}
    _a3_write_words(p, 0x2400, [0x3f800000, 0x40000000, 0, 0])
    _a3_write_words(p, 0x2410, [0x3f000000, 0x3e800000, 0, 0])
    _a3_write_words(p, 0x2420, [0x3e000000, 0x3d800000, 0, 0])
    emit(FENCE_IORW)
    li(p, 2, 0x2c00)                 # sp = t0 buffer; t1 at sp+16
    emit(addi(a1, 2, 0))
    emit(addi(a3, 2, 16))
    emit(vsetivli(x0, 2, vt(2, 0, ta=1, ma=1)))
    li(p, t1, 0x2400); emit(vle32_m(7, t1))
    li(p, t1, 0x2410); emit(vle32_m(6, t1))
    li(p, t1, 0x2420); emit(vle32_m(1, t1))
    emit(FENCE_IORW)
    li(p, a2, 0)                     # acc bits (a2)
    li(p, a4, 0)                     # iters
    li(p, a0, 64)
    loop = len(p)
    emit(vfp_vv(0x30, 4, 7, 6))              # vfwadd.vv v4,v7,v6
    emit(vfp_unary0(0x0c, 2, 1))             # vfwcvt.f.f.v v2,v1
    emit(vsetivli(x0, 2, vt(2, 0, ta=1, ma=1)))
    emit(vse64(4, a1))                       # t0
    emit(addi(a4, a4, 1))
    emit(fld(14, 2, 8))                      # fa4 = t0[1]
    emit(fld(15, 2, 0))                      # fa5 = t0[0]
    emit(vse64(2, a3))                       # t1
    emit(fadd_d(15, 15, 14))
    emit(fld(13, 2, 16))                     # fa3 = t1[0]
    emit(fld(14, 2, 24))                     # fa4 = t1[1]
    emit(fadd_d(15, 15, 13))
    emit(fadd_d(15, 15, 14))
    emit(fmv_d_x(14, a2))
    emit(fadd_d(15, 14, 15))
    emit(fmv_x_d(a2, 15))
    end = len(p)
    emit(bne(a4, a0, (loop - end) * 4))
    li(p, a0, 0x3000)
    emit(ld(t1, 2, 8)); emit(srli(t1, t1, 32)); emit(sw(t1, a0, 0))
    emit(ld(t1, 2, 24)); emit(srli(t1, t1, 32)); emit(sw(t1, a0, 4))
    emit(sw(a4, a0, 8))
    emit(srli(t1, a2, 32))
    if trap_reg is None:
        emit(sw(t1, a0, 12))
    else:
        # slot3: the correct accumulator high word only if the handler ran;
        # a missing injection lands the 0xdeadbeef poison instead (pinned
        # through ARCH_SLOT3 in run_a3_qemu.py).
        li(p, t3, 0xdeadbeef)
        br = len(p); p.append(0)
        emit(sw(t3, a0, 12))
        jr = len(p); p.append(0)
        good = len(p)
        emit(sw(t1, a0, 12))
        p[br] = bne(trap_reg, x0, (good - (br + 1)) * 4)
        p[jr] = jal(x0, (len(p) - (jr + 1)) * 4)
    emit(jal(x0, 0))


def a3_fpwloop():
    """Isolated test_fpreempt loop B: e32/m1 vl=2 widening FP add and
    f32->f64 conversion feeding two m2 vse64 stores, with the scalar
    fld/fadd chain accumulating into a2.  Deterministic, no interrupts.
    Signature: t0[0], t0[1] low words and the 64-bit accumulator."""
    p = []; _a3_prologue(p)
    _a3_fpw_loop(p)
    return p


def _a3_fpw_irq(ctx):
    """a3fpwloop plus one asynchronous MEIP injection while the widening FP
    engine op is busy (+RVV_IRQ_ARITH).  ctx=False: the handler only counts
    and MRETs (interrupt/restart isolation).  ctx=True: the handler runs the
    Linux __switch_to_vector save/restore sequence -- save vstart/vtype/vl/
    vcsr/vlenb, e8/m8 vse8 of v0/v8/v16/v24, e8/m8 vle8 back, vsetvl +
    csrw vstart/vcsr, VS clean -- to reproduce timer-preemption context
    switches in bare metal.  Both modes must still produce the a3fpwloop
    signature (all four slots) on RTL."""
    p = []; emit = p.append; _a3_prologue(p)
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))      # VS Dirty enable
    mtvec_slot = len(p); p.extend([0, 0, 0])
    li(p, t0, 0x800); emit(csrw(MIE, t0))          # MEIE
    li(p, t0, 0x6208); emit(csrw(MSTATUS, t0))     # FS=3, VS=Initial, MIE
    li(p, t0, 1); emit(csrw(MSCRATCH, t0))         # arm one-shot hook
    li(p, s6, 0)                                   # handler-run counter
    _a3_fpw_loop(p, trap_reg=s6)
    handler = len(p)
    if not ctx:
        emit(addi(s6, s6, 1))
        emit(MRET)
        emit(jal(x0, 0))
    else:
        # --- Linux __riscv_v_vstate_save + restore around a context switch
        emit(csrr(s0, VSTART))
        emit(csrr(s1, VTYPE))
        emit(csrr(s2, VLADDR))
        emit(csrr(s3, VCSR))
        emit(csrr(s4, VLENB))
        li(p, s5, 0x600); emit(csrs(SSTATUS, s5))  # riscv_v_enable
        emit(vsetvli(t0, x0, vt(0, 3, ta=1, ma=1)))   # e8, m8, ta, ma
        li(p, t1, 0x2e00)
        for v in (0, 8, 16, 24):
            emit(vse8(v, t1))
            if v != 24:
                emit(add(t1, t1, t0))
        # restore (Linux __riscv_v_vstate_restore: load, then CSRs)
        emit(vsetvli(t0, x0, vt(0, 3, ta=1, ma=1)))
        li(p, t1, 0x2e00)
        for v in (0, 8, 16, 24):
            emit(vle8(v, t1))
            if v != 24:
                emit(add(t1, t1, t0))
        emit(vsetvl(x0, s2, s1))                   # saved vl, saved vtype
        emit(csrw(VSTART, s0))
        emit(csrw(VCSR, s3))
        li(p, s5, 0x600); emit(csrc(SSTATUS, s5))  # riscv_v_disable
        li(p, s5, 0x400); emit(csrs(SSTATUS, s5))  # pt_regs VS = Clean
        emit(addi(s6, s6, 1))
        emit(MRET)
        emit(jal(x0, 0))
    assert handler * 4 < 4096, handler
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def a3fpwirq():
    return _a3_fpw_irq(False)


def a3fpwctx():
    return _a3_fpw_irq(True)


def a3_irq():
    """Asynchronous machine external interrupt injected while the A3
    vsmul.vv engine is busy (tb hook +RVV_IRQ_ARITH waits for eng.busy while
    MSCRATCH is armed).  Slots 0..2 are QEMU-differential arithmetic/source
    hashes; slot3 records mcause[63], mcause low nibble and vstart, whose
    architectural value is 0x80000b00 (MEIP=11, vstart=0 after the completed
    instruction)."""
    p = []; emit = p.append; _a3_prologue(p)
    # interrupt setup copied from the m6 IRQ preamble, but arm MSCRATCH early;
    # the arith hook waits on the math engine busy, not on a memory walk.
    li(p, t0, 0x600); emit(csrs(SSTATUS, t0))
    mtvec_slot = len(p); p.extend([0, 0, 0])
    li(p, t0, 0x800); emit(csrw(MIE, t0))
    li(p, t0, 0x6208); emit(csrw(MSTATUS, t0))
    li(p, t0, 1); emit(csrw(MSCRATCH, t0))    # arm hook (waits eng.busy)
    # seed e8/m2 operands v10..v13 (dest v8..v9); also v14/v15 spare
    regs = list(range(8, 16))
    words = _a3_reg_words(regs, 0x37000001)
    vs2 = bytes([8, 8, 6, 4, 0x80, 0x7f, 0xff, 0x01,
                 3, 5, 7, 9, 10, 11, 12, 13,
                 0x80, 0x40, 0x20, 0x10, 0x01, 0x02, 0x04, 0x08,
                 0xff, 0xfe, 0x80, 0x7f, 0x55, 0xaa, 0x11, 0x22])
    vs1 = bytes([8, 8, 11, 8, 0x80, 0x7f, 0x80, 0x7f,
                 5, 7, 9, 11, 13, 15, 17, 19,
                 0x7f, 0x7e, 0x01, 0x80, 0x10, 0x20, 0x40, 0x80,
                 0x7f, 0xff, 0x00, 0x81, 0xaa, 0x55, 0x22, 0x33])
    for r, ws in enumerate(_a3_bytes_regs(vs2, 2)):
        words[10 + r] = ws
    for r, ws in enumerate(_a3_bytes_regs(vs1, 2)):
        words[12 + r] = ws
    _a3_seed_load(p, regs, words)
    # sentinel trap-state words so a missing handler cannot look healthy
    _a3_write_words(p, 0x2640, [0xbad00001, 0xbad00002, 0xbad00003, 0])
    # target arithmetic; hook injects while eng.busy
    _a3_setvl(p, 32, 0, 1)            # e8/m2 vl32
    emit(FENCE_IORW)
    emit(a3_vopvv(A3_VSMUL, 8, 10, 12))
    emit(FENCE_IORW)
    _a3_spill_xor(p, 8, 2, spill=0x2800, slot=0)
    # post-handler A3 op: widening multiply uses MDU again
    _a3_setvl(p, 16, 0, 0)            # e8/m1 vl16
    emit(FENCE_IORW)
    emit(a3_vopmvv(A3_VWMULU, 8, 10, 12))
    _a3_spill_xor(p, 8, 2, spill=0x2810, slot=1)
    _a3_spill_xor(p, 10, 4, spill=0x2820, slot=2)
    # status: mcause high bit at 31, low cause nibble at 11:8, vstart low
    li(p, a0, 0x2640)
    emit(lw(t0, a0, 0))               # mcause low 32
    emit(lw(t1, a0, 4))               # mcause high 32 (bit31 = mcause[63])
    emit(lw(t2, a0, 8))               # vstart
    emit(andi(t3, t0, 0xf)); emit(slli(t3, t3, 8))
    emit(or_(t1, t1, t3)); emit(or_(t1, t1, t2))
    emit(sw(t1, a2, 12))
    emit(jal(x0, 0))
    # handler (M-mode): record mcause/mepc/mtval/vstart in 0x2640.. and mret;
    # interrupt trap EPC is next_pc, so mret resumes at the spill code.
    handler = len(p)
    li(p, s10, 0x2640)
    emit(csrr(s8, MCAUSE)); emit(sw(s8, s10, 0))
    emit(srli(s9, s8, 32)); emit(sw(s9, s10, 4))
    emit(csrr(s8, VSTART)); emit(sw(s8, s10, 8))
    emit(MRET); emit(jal(x0, 0))
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p


def a3_flush():
    """Younger illegal instruction immediately after an in-flight A3 vsmul:
    the trap's pipeline flush must not cancel or corrupt the older arithmetic
    result.  The handler skips the illegal word and returns.  Slots 0..2 are
    QEMU-differential arithmetic/source hashes; slot3 records mcause=2,
    mtval=0, vstart=0 -> 0x00020000."""
    p = []; emit = p.append; _a3_prologue(p)
    mtvec_slot = len(p); p.extend([0, 0, 0])
    regs = list(range(8, 14))
    words = _a3_reg_words(regs, 0x38000001)
    vs2 = bytes([8, 8, 6, 4, 0x80, 0x7f, 0xff, 0x01,
                 3, 5, 7, 9, 10, 11, 12, 13,
                 0x80, 0x40, 0x20, 0x10, 0x01, 0x02, 0x04, 0x08,
                 0xff, 0xfe, 0x80, 0x7f, 0x55, 0xaa, 0x11, 0x22])
    vs1 = bytes([8, 8, 11, 8, 0x80, 0x7f, 0x80, 0x7f,
                 5, 7, 9, 11, 13, 15, 17, 19,
                 0x7f, 0x7e, 0x01, 0x80, 0x10, 0x20, 0x40, 0x80,
                 0x7f, 0xff, 0x00, 0x81, 0xaa, 0x55, 0x22, 0x33])
    for r, ws in enumerate(_a3_bytes_regs(vs2, 2)):
        words[10 + r] = ws
    for r, ws in enumerate(_a3_bytes_regs(vs1, 2)):
        words[12 + r] = ws
    _a3_seed_load(p, regs, words)
    _a3_write_words(p, 0x2640, [0xbad00001, 0xbad00002, 0xbad00003, 0])
    _a3_setvl(p, 32, 0, 1)            # e8/m2 vl32
    emit(FENCE_IORW)
    emit(a3_vopvv(A3_VSMUL, 8, 10, 12))
    emit(0x00000000)                  # younger illegal -> trap + flush
    _a3_spill_xor(p, 8, 2, spill=0x2800, slot=0)
    _a3_setvl(p, 16, 0, 0)
    emit(FENCE_IORW)
    emit(a3_vopmvv(A3_VWMULU, 8, 10, 12))
    _a3_spill_xor(p, 8, 2, spill=0x2810, slot=1)
    _a3_spill_xor(p, 10, 4, spill=0x2820, slot=2)
    li(p, a0, 0x2640)
    emit(lw(t0, a0, 0))               # mcause
    emit(lw(t1, a0, 8))               # mtval
    emit(lw(t2, a0, 12))              # vstart
    emit(andi(t3, t0, 0xf)); emit(slli(t3, t3, 16))
    emit(andi(t4, t2, 0xfff)); emit(or_(t3, t3, t4))
    emit(sw(t3, a2, 12))
    emit(jal(x0, 0))
    handler = len(p)
    li(p, s10, 0x2640)
    emit(csrr(s8, MCAUSE)); emit(sw(s8, s10, 0))
    emit(csrr(s8, MEPC));   emit(sw(s8, s10, 4))
    emit(csrr(s8, MTVAL));  emit(sw(s8, s10, 8))
    emit(csrr(s8, VSTART)); emit(sw(s8, s10, 12))
    emit(csrr(s8, MEPC)); emit(addi(s8, s8, 4)); emit(csrw(MEPC, s8))
    emit(MRET); emit(jal(x0, 0))
    p[mtvec_slot]     = lui(t3, 0)
    p[mtvec_slot + 1] = addi(t3, x0, handler * 4)
    p[mtvec_slot + 2] = csrw(MTVEC, t3)
    return p

# ---------------------------------------------------------------------------
# A4 scalar FP differential modes (fmul.s/d, fmadd-family, static-rm sweep).
# Signatures (16 bytes at 0x3000):
#   word0/1 = first result (word0 only + 0 for single; little-endian pair for
#             double), word2 = rotate/xor result hash, word3 = rotate/xor
#             fflags hash (fflags read-and-cleared with csrrw x0 after each).
# Results are stored via fsw/fsd (single uses 32-bit fsw so the NaN-box upper
# bits are not part of the architectural value) and read back with lwu.
# ---------------------------------------------------------------------------
def lwu(rd, rs1, imm):             return enc_i(0x03, rd, 6, rs1, imm)
def csrrw(rd, csr, rs1):           return enc_i(0x73, rd, 1, rs1, csr)
def csrrs(rd, csr, rs1):           return enc_i(0x73, rd, 2, rs1, csr)
def csrrc(rd, csr, rs1):           return enc_i(0x73, rd, 3, rs1, csr)

FFLAGS = 0x001

A4_F32 = (
    ("p0",      0x00000000, "num"),
    ("n0",      0x80000000, "num"),
    ("one",     0x3f800000, "num"),
    ("none",    0xbf800000, "num"),
    ("two",     0x40000000, "num"),
    ("half",    0x3f000000, "num"),
    ("three",   0x40400000, "num"),
    ("nthree",  0xc0400000, "num"),
    ("onehalf", 0x3fc00000, "num"),
    ("p01",     0x3dcccccd, "num"),
    ("p333",    0x3eaaaaab, "num"),
    ("submin",  0x00000001, "num"),
    ("submax",  0x007fffff, "num"),
    ("minnorm", 0x00800000, "num"),
    ("maxnorm", 0x7f7fffff, "num"),
    ("nmaxnorm", 0xff7fffff, "num"),
    ("inf",     0x7f800000, "num"),
    ("ninf",    0xff800000, "num"),
    ("qnan",    0x7fc00000, "qnan"),
    ("qnan1",   0x7fc00123, "qnan"),
    ("snan",    0x7f800001, "snan"),
    ("snan1",   0x7f800123, "snan"),
    ("pi",      0x40490fdb, "num"),
    ("big",     0x4b800000, "num"),
    ("small",   0x33800000, "num"),
)

A4_F64 = (
    ("p0",      0x0000000000000000, "num"),
    ("n0",      0x8000000000000000, "num"),
    ("one",     0x3ff0000000000000, "num"),
    ("none",    0xbff0000000000000, "num"),
    ("two",     0x4000000000000000, "num"),
    ("half",    0x3fe0000000000000, "num"),
    ("three",   0x4008000000000000, "num"),
    ("nthree",  0xc008000000000000, "num"),
    ("onehalf", 0x3ff8000000000000, "num"),
    ("p01",     0x3fb999999999999a, "num"),
    ("p333",    0x3fd5555555555555, "num"),
    ("submin",  0x0000000000000001, "num"),
    ("submax",  0x000fffffffffffff, "num"),
    ("minnorm", 0x0010000000000000, "num"),
    ("maxnorm", 0x7fefffffffffffff, "num"),
    ("nmaxnorm", 0xffefffffffffffff, "num"),
    ("inf",     0x7ff0000000000000, "num"),
    ("ninf",    0xfff0000000000000, "num"),
    ("qnan",    0x7ff8000000000000, "qnan"),
    ("qnan1",   0x7ff8000000000123, "qnan"),
    ("snan",    0x7ff0000000000001, "snan"),
    ("snan1",   0x7ff0000000000123, "snan"),
    ("pi",      0x400921fb54442d18, "num"),
    ("big",     0x4170000000000000, "num"),
    ("small",   0x3ca0000000000000, "num"),
)


def a4_fmul_insn(fmt, rm, rd, rs1, rs2):
    f7 = 0x09 if fmt else 0x08
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (rm << 12) | (rd << 7) | 0x53


def a4_fma_insn(name, fmt, rm, rd, rs1, rs2, rs3):
    op = {"fmadd": 0x43, "fmsub": 0x47,
          "fnmsub": 0x4b, "fnmadd": 0x4f}[name]
    return ((rs3 << 27) | (fmt << 25) | (rs2 << 20) | (rs1 << 15) |
            (rm << 12) | (rd << 7) | op)


def _a4_table(entries):
    return {n: (b, k) for n, b, k in entries}, [n for n, _, _ in entries]


def _a4_rows(entries, is_fma, nops, seed):
    """Deterministic rows of (a, b, c-or-None).  At most one NaN input per
    row; two explicit sNaN rows, the rest qNaN or numeric."""
    tab, names = _a4_table(entries)
    rand_pool = [n for n, _, k in entries if k in ("num", "qnan")]
    safe_pool = [n for n, _, k in entries if k == "num"]
    state = [seed & 0xffffffff]

    def rnd(m):
        state[0] = (1103515245 * state[0] + 12345) & 0xffffffff
        return (state[0] >> 8) % m

    if is_fma:
        curated = [
            ("onehalf", "two", "nthree"),      # exact cancellation -> 0
            ("three", "p01", "one"),           # inexact normal
            ("maxnorm", "two", "none"),        # overflow -> inf
            ("minnorm", "one", "maxnorm"),     # far-apart tiny + huge
            ("p0", "inf", "one"),              # 0*inf -> NV
            ("qnan", "one", "two"),            # qNaN in a
            ("one", "two", "qnan"),            # qNaN in c
            ("minnorm", "half", "p0"),         # underflow product + 0
        ]
        snans = [
            ("snan", "one", "two"),
            ("one", "snan1", "two"),
        ]
    else:
        curated = [
            ("onehalf", "two", None),          # exact
            ("three", "p01", None),            # inexact normal
            ("maxnorm", "two", None),          # overflow
            ("minnorm", "half", None),         # exact subnormal
            ("submin", "half", None),          # underflow to zero
            ("p0", "inf", None),               # 0*inf -> NV
            ("qnan", "one", None),             # qNaN propagation
            ("minnorm", "maxnorm", None),      # tiny * huge
        ]
        snans = [
            ("snan", "one", None),
            ("two", "snan1", None),
        ]
    rows = list(curated)
    snan_at = {11: 0, 33: 1}
    while len(rows) < nops:
        i = len(rows)
        if i in snan_at:
            rows.append(snans[snan_at[i]])
            continue
        a = rand_pool[rnd(len(rand_pool))]
        b = rand_pool[rnd(len(rand_pool))]
        c = rand_pool[rnd(len(rand_pool))] if is_fma else None
        picks = [a, b] + ([c] if is_fma else [])
        nan_pos = [k for k, n in enumerate(picks) if tab[n][1] != "num"]
        for k in nan_pos[1:]:
            picks[k] = safe_pool[rnd(len(safe_pool))]
        rows.append(tuple(picks))
    return rows


def _a4_write_table(p, base, entries, is_double):
    emit = p.append
    li(p, a0, base)
    for i, (_, bits, _) in enumerate(entries):
        if is_double:
            li64(p, t1, bits, t4)
            emit(sd(t1, a0, 8 * i))
        else:
            li(p, t1, bits & 0xffffffff)
            emit(sw(t1, a0, 4 * i))


def _a4_fold(p, hreg, vreg):
    emit = p.append
    emit(slli(t5, hreg, 5))
    emit(srli(t4, hreg, 27))
    emit(or_(t5, t5, t4))
    emit(xor_(hreg, t5, vreg))


def _a4_body(p, is_double, rows, op_kind, op_names, rm_seq):
    """Emit the full per-row stream plus the 16-byte signature tail.
    rm_seq is either a single rm int or a callable(i) -> rm."""
    emit = p.append
    for i, row in enumerate(rows):
        a_idx, b_idx = row[0], row[1]
        c_idx = row[2] if op_kind == "fma" else None
        rm = rm_seq if isinstance(rm_seq, int) else rm_seq(i)
        op_name = op_names[i % len(op_names)] if op_names else None
        # --- load + execute + store + fflags (emitted inline to interleave
        # hashing with each op) ---
        if is_double:
            bo = 0x80
            emit(fld(0, a0, bo + 8 * a_idx))
            emit(fld(1, a0, bo + 8 * b_idx))
            if op_kind == "fma":
                emit(fld(2, a0, bo + 8 * c_idx))
        else:
            emit(flw(0, a0, 4 * a_idx))
            emit(flw(1, a0, 4 * b_idx))
            if op_kind == "fma":
                emit(flw(2, a0, 4 * c_idx))
        if op_kind == "mul":
            emit(a4_fmul_insn(1 if is_double else 0, rm, 3, 0, 1))
        else:
            emit(a4_fma_insn(op_name, 1 if is_double else 0, rm, 3, 0, 1, 2))
        if is_double:
            emit(fsd(3, a1, 0))
            emit(lwu(t1, a1, 0))
            emit(lwu(t2, a1, 4))
        else:
            emit(fsw(3, a1, 0))
            emit(lwu(t1, a1, 0))
        if i == 0:
            emit(sw(t1, a2, 0))
            if is_double:
                emit(sw(t2, a2, 4))
        _a4_fold(p, s0, t1)
        if is_double:
            _a4_fold(p, s0, t2)
        emit(csrrw(t3, FFLAGS, x0))    # read fflags, clear
        _a4_fold(p, s1, t3)
        if os.environ.get("A4_ROWMARK"):
            li(p, t4, i + 1)
            emit(sw(t4, a2, 8))
    if not os.environ.get("A4_ROWMARK"):
        emit(sw(s0, a2, 8))
    emit(sw(s1, a2, 12))
    emit(jal(x0, 0))


def _a4_init(p):
    emit = p.append
    li(p, a1, 0x2600)                  # result scratch
    emit(addi(s0, x0, 0))              # result hash
    emit(addi(s1, x0, 0))              # fflags hash
    emit(sw(x0, a2, 4))                # single first-result high word = 0


def _name_idx(entries, name):
    for i, (n, _, _) in enumerate(entries):
        if n == name:
            return i
    raise KeyError(name)


def _a4_rms_op(p, is_double, op_kind, op_name, rm, row, first):
    """One op of the rm sweep, same framing as _a4_body's loop."""
    emit = p.append
    a_idx, b_idx, c_idx = row
    if is_double:
        bo = 0x80
        emit(fld(0, a0, bo + 8 * a_idx))
        emit(fld(1, a0, bo + 8 * b_idx))
        if op_kind == "fma":
            emit(fld(2, a0, bo + 8 * c_idx))
    else:
        emit(flw(0, a0, 4 * a_idx))
        emit(flw(1, a0, 4 * b_idx))
        if op_kind == "fma":
            emit(flw(2, a0, 4 * c_idx))
    if op_kind == "mul":
        emit(a4_fmul_insn(1 if is_double else 0, rm, 3, 0, 1))
    else:
        emit(a4_fma_insn(op_name, 1 if is_double else 0, rm, 3, 0, 1, 2))
    if is_double:
        emit(fsd(3, a1, 0))
        emit(lwu(t1, a1, 0))
        emit(lwu(t2, a1, 4))
    else:
        emit(fsw(3, a1, 0))
        emit(lwu(t1, a1, 0))
    if first:
        emit(sw(t1, a2, 0))
        if is_double:
            emit(sw(t2, a2, 4))
    _a4_fold(p, s0, t1)
    if is_double:
        _a4_fold(p, s0, t2)
    emit(csrrw(t3, FFLAGS, x0))
    _a4_fold(p, s1, t3)


def a4_scalar_fp(mode):
    """Top-level A4 program generator for the five modes."""
    p = []
    emit = p.append
    _a3_prologue(p)                    # FS/VS enable + a2 = 0x3000
    # The R2B smoke testbench requires a VS-dirtying vsetvli retirement;
    # the scalar FP rows themselves never touch the vector unit.
    li(p, t0, 16)
    emit(vsetvli(x0, t0, vt(0, 0)))
    li(p, a0, 0x2400)

    if mode in ("a4muls", "a4muld"):
        is_double = mode == "a4muld"
        entries = A4_F64 if is_double else A4_F32
        _a4_write_table(p, 0x2480 if is_double else 0x2400,
                        entries, is_double)
        emit(FENCE_IORW)
        li(p, a0, 0x2400)
        rows = _a4_rows(entries, False, int(os.environ.get("A4_NROWS", "48")),
                        0x4a400001 if not is_double else 0x4a400002)
        fr = os.environ.get("A4_FORCE_ROW")
        if fr:
            rows = [tuple(fr.split(","))] * len(rows)
        rows_i = [(_name_idx(entries, r[0]), _name_idx(entries, r[1]), None)
                  for r in rows]
        _a4_init(p)
        _a4_body(p, is_double, rows_i, "mul", None, 0)
    elif mode in ("a4fmas", "a4fmad"):
        is_double = mode == "a4fmad"
        entries = A4_F64 if is_double else A4_F32
        _a4_write_table(p, 0x2480 if is_double else 0x2400,
                        entries, is_double)
        emit(FENCE_IORW)
        li(p, a0, 0x2400)
        rows = _a4_rows(entries, True, 48,
                        0x4a400003 if not is_double else 0x4a400004)
        rows_i = [(_name_idx(entries, r[0]), _name_idx(entries, r[1]),
                   _name_idx(entries, r[2])) for r in rows]
        opnames = ["fmadd", "fmsub", "fnmadd", "fnmsub"]
        _a4_init(p)
        _a4_body(p, is_double, rows_i, "fma", opnames, 0)
    elif mode == "a4rms":
        _a4_write_table(p, 0x2400, A4_F32, False)
        _a4_write_table(p, 0x2480, A4_F64, True)
        emit(FENCE_IORW)
        li(p, a0, 0x2400)
        cases = [
            (False, "mul", "fmul",  "three",   "p01",  None),
            (False, "mul", "fmul",  "maxnorm", "onehalf", None),
            (False, "mul", "fmul",  "minnorm", "half", None),
            (True,  "mul", "fmul",  "three",   "p01",  None),
            (True,  "mul", "fmul",  "maxnorm", "onehalf", None),
            (True,  "mul", "fmul",  "onehalf", "two",  None),
            (False, "fma", "fmadd", "onehalf", "two",  "nthree"),
            (True,  "fma", "fmadd", "onehalf", "two",  "nthree"),
            (False, "fma", "fmadd", "minnorm", "one",  "maxnorm"),
            (True,  "fma", "fmadd", "minnorm", "one",  "maxnorm"),
        ]
        rms = (0, 1, 2, 3, 4)          # RNE RTZ RDN RUP RMM
        _a4_init(p)
        first = True
        for case in cases:
            is_double, op_kind, op_name, an, bn, cn = case
            entries = A4_F64 if is_double else A4_F32
            row = (_name_idx(entries, an), _name_idx(entries, bn),
                   _name_idx(entries, cn) if cn else None)
            for rm in rms:
                _a4_rms_op(p, is_double, op_kind, op_name, rm, row, first)
                first = False
        emit(sw(s0, a2, 8))
        emit(sw(s1, a2, 12))
        emit(jal(x0, 0))
    elif mode in ("a4chains", "a4chaind"):
        is_double = mode == "a4chaind"
        entries = A4_F64 if is_double else A4_F32
        _a4_write_table(p, 0x2480 if is_double else 0x2400,
                        entries, is_double)
        emit(FENCE_IORW)
        li(p, a0, 0x2400)
        _a4_init(p)
        # serial chain: f3 starts at 1.5 (entry "onehalf"), then each op
        # consumes f3 as its first operand and rewrites it.  Operand b
        # cycles through safe numeric table entries.  fp ops cycle through
        # mul / fmadd / fnmsub so sign flips exercise all paths.
        safe = [n for n, _, k in entries if k == "num" and n not in
                ("p0", "n0", "inf", "ninf")]
        ia = _name_idx(entries, "onehalf")
        if is_double:
            emit(fld(3, a0, 0x80 + 8 * ia))
        else:
            emit(flw(3, a0, 4 * ia))
        ops = (("mul", None), ("fma", "fmadd"), ("fma", "fnmsub"),
               ("mul", None), ("fma", "fmsub"), ("fma", "fnmadd"))
        for i in range(42):
            bn = safe[i % len(safe)]
            cn = safe[(i + 7) % len(safe)]
            bi = _name_idx(entries, bn)
            ci = _name_idx(entries, cn)
            kind, opname = ops[i % len(ops)]
            rm = (0, 1, 0, 2, 0, 3)[i % 6]      # mostly rne + others
            if is_double:
                emit(fld(1, a0, 0x80 + 8 * bi))
                if kind == "fma":
                    emit(fld(2, a0, 0x80 + 8 * ci))
            else:
                emit(flw(1, a0, 4 * bi))
                if kind == "fma":
                    emit(flw(2, a0, 4 * ci))
            if kind == "mul":
                emit(a4_fmul_insn(1 if is_double else 0, rm, 3, 3, 1))
            else:
                emit(a4_fma_insn(opname, 1 if is_double else 0, rm, 3, 3, 1, 2))
            if is_double:
                emit(fsd(3, a1, 0))
                emit(lwu(t1, a1, 0))
                emit(lwu(t2, a1, 4))
            else:
                emit(fsw(3, a1, 0))
                emit(lwu(t1, a1, 0))
            if i == 0:
                emit(sw(t1, a2, 0))
                if is_double:
                    emit(sw(t2, a2, 4))
            _a4_fold(p, s0, t1)
            if is_double:
                _a4_fold(p, s0, t2)
            emit(csrrw(t3, FFLAGS, x0))
            _a4_fold(p, s1, t3)
        emit(sw(s0, a2, 8))
        emit(sw(s1, a2, 12))
        emit(jal(x0, 0))
    else:
        raise SystemExit("unknown A4 mode %s" % mode)
    return p


def _a3_hash_slots(p, slots):
    """Hash each slot's contiguous spill buffers (list of (addr, nbytes))."""
    for slot, (addr, nbytes) in enumerate(slots):
        _a3_hash_mem(p, addr, nbytes, slot)


def a3_masklog():
    """Integer mask-logical .mm group on raw mask bits (SEW/LMUL ignored).
    vsetvli e8/m8 gives VLMAX=128; vl=80 and vstart=6 leave the low 6 and
    high 48 bits undisturbed.  Slots 0..2 each hash two ops; slot 3 hashes
    vmorn, vmxnor and a vd=0 vmxnor (exercising writes to architectural v0)."""
    p = []; emit = p.append; _a3_prologue(p)
    v8 = [0x0F0F0F0F, 0xF0F0F0F0, 0x0F0F0F0F, 0x0F0F0F0F]
    v12 = [0x00FF00FF, 0xFF00FF00, 0x00FF00FF, 0x00FF00FF]
    old4 = [0xAAAAAAAA, 0xAAAAAAAA, 0x11111111, 0x11111111]
    old0 = [0xBBBBBBBB, 0xBBBBBBBB, 0xCCCCCCCC, 0xCCCCCCCC]
    _a3_write_words(p, 0x2400, v8)
    _a3_write_words(p, 0x2410, v12)
    _a3_write_words(p, 0x2420, old4)
    _a3_write_words(p, 0x2430, old0)
    emit(FENCE_IORW)
    _a3_load_reg_e8(p, 8, 0x2400)
    _a3_load_reg_e8(p, 12, 0x2410)

    def run(funct6, vd, spill, reload_addr):
        _a3_load_reg_e8(p, vd, reload_addr)
        _a3_setvl(p, 80, 0, 3)              # e8/m8, vl=80
        li(p, t1, 6); emit(csrw(VSTART, t1))
        emit(FENCE_IORW)
        emit(a3_vopmvv(funct6, vd, 8, 12))  # OPMVV, vm=1
        emit(FENCE_IORW)
        _a3_store_reg_e8(p, vd, spill)

    # slot0: vmand (0x19), vmnand (0x1d)
    run(0x19, 4, 0x2800, 0x2420)
    run(0x1d, 4, 0x2810, 0x2420)
    # slot1: vmandn (0x18), vmxor (0x1b)
    run(0x18, 4, 0x2820, 0x2420)
    run(0x1b, 4, 0x2830, 0x2420)
    # slot2: vmor (0x1a), vmnor (0x1e)
    run(0x1a, 4, 0x2840, 0x2420)
    run(0x1e, 4, 0x2850, 0x2420)
    # slot3: vmorn (0x1c), vmxnor (0x1f), and vd=0 vmxnor
    run(0x1c, 4, 0x2860, 0x2420)
    run(0x1f, 4, 0x2870, 0x2420)
    run(0x1f, 0, 0x2880, 0x2430)
    _a3_hash_slots(p, [(0x2800, 32), (0x2820, 32), (0x2840, 32), (0x2860, 48)])
    emit(jal(x0, 0))
    return p


def _a3_int_setup(p):
    """Common merge/move register file: vs2, vs1, old vd, masks."""
    vs2 = [0x89ABCDEF, 0x01234567, 0x55667788, 0x11223344]
    vs1 = [0x76543210, 0xFEDCBA98, 0xDDEEFF00, 0x99AABBCC]
    old = [0xAAAAAAAA, 0xAAAAAAAA, 0xBBBBBBBB, 0xBBBBBBBB]
    m8 = [0x000003A5, 0, 0, 0]
    m32 = [0x00000002, 0, 0, 0]
    _a3_write_words(p, 0x2400, vs2)
    _a3_write_words(p, 0x2410, vs1)
    _a3_write_words(p, 0x2420, old)
    _a3_write_words(p, 0x2430, m8)
    _a3_write_words(p, 0x2440, m32)
    p.append(FENCE_IORW)


def a3_merge():
    """vmerge.vvm/.vxm/.vim at e8 (vl=10, vstart=2) and e32 (vl=3,
    vstart=1) with old-destination tails, plus vl=0 and vstart=vl no-ops.
    v0 masks: e8 element bits 0..9 = 0x3A5; e32 element bits = 0b010."""
    p = []; emit = p.append; _a3_prologue(p)
    _a3_int_setup(p)
    _a3_load_reg_e8(p, 8, 0x2400)           # vs2
    _a3_load_reg_e8(p, 12, 0x2410)          # vs1

    def run(funct3, vd, vs2, src, eew, vl, vstart, mask_addr, old_addr, spill):
        _a3_load_reg_e8(p, vd, old_addr)
        _a3_load_reg_e8(p, 0, mask_addr)
        if eew == 0:
            _a3_setvl(p, vl, 0, 0)          # e8/m1
        else:
            _a3_setvl(p, vl, 2, 0)          # e32/m1
        li(p, t1, vstart); emit(csrw(VSTART, t1))
        emit(FENCE_IORW)
        emit(a3_vaop_vm(funct3, 0x17, 0, vd, vs2, src))
        emit(FENCE_IORW)
        _a3_store_reg_e8(p, vd, spill)

    li(p, a5, 0x5A)
    run(0, 4, 8, 12, 0, 10, 2, 0x2430, 0x2420, 0x2800)      # e8 vvm
    run(4, 4, 8, a5, 0, 10, 2, 0x2430, 0x2420, 0x2810)      # e8 vxm
    run(3, 4, 8, 16, 0, 10, 2, 0x2430, 0x2420, 0x2820)      # e8 vim -16
    run(0, 4, 8, 12, 2, 3, 1, 0x2440, 0x2420, 0x2830)       # e32 vvm
    li(p, a5, 0xCAFEBABE)
    run(4, 4, 8, a5, 2, 3, 1, 0x2440, 0x2420, 0x2840)       # e32 vxm
    run(3, 4, 8, 29, 2, 3, 1, 0x2440, 0x2420, 0x2850)       # e32 vim -3
    # vstart == vl and vl == 0 leave the destination unchanged
    run(0, 4, 8, 12, 0, 10, 10, 0x2430, 0x2420, 0x2860)
    run(0, 4, 8, 12, 0, 0, 0, 0x2430, 0x2420, 0x2870)
    _a3_hash_slots(p, [(0x2800, 32), (0x2820, 32), (0x2840, 32),
                       (0x2860, 32)])
    emit(jal(x0, 0))
    return p


def a3_move():
    """vmv.v.v/.v.x/.v.i at e8 (vl=10, vstart=2) and e32 (vl=3, vstart=1),
    plus a vd=0 move and a vl=0 no-op.  Move has vs2=0 and vm=1."""
    p = []; emit = p.append; _a3_prologue(p)
    _a3_int_setup(p)
    oldv0 = [0x99999999, 0x99999999, 0x77777777, 0x77777777]
    _a3_write_words(p, 0x2450, oldv0)
    p.append(FENCE_IORW)
    _a3_load_reg_e8(p, 12, 0x2410)          # source vs1

    def run(funct3, vd, src, eew, vl, vstart, old_addr, spill):
        _a3_load_reg_e8(p, vd, old_addr)
        if eew == 0:
            _a3_setvl(p, vl, 0, 0)
        else:
            _a3_setvl(p, vl, 2, 0)
        li(p, t1, vstart); emit(csrw(VSTART, t1))
        emit(FENCE_IORW)
        emit(a3_vaop_vm(funct3, 0x17, 1, vd, 0, src))
        emit(FENCE_IORW)
        _a3_store_reg_e8(p, vd, spill)

    run(0, 4, 12, 0, 10, 2, 0x2420, 0x2800)                  # e8 v.v
    li(p, a5, 0x3C)
    run(4, 4, a5, 0, 10, 2, 0x2420, 0x2810)                  # e8 v.x
    run(3, 4, 15, 0, 10, 2, 0x2420, 0x2820)                  # e8 v.i 15
    run(0, 4, 12, 2, 3, 1, 0x2420, 0x2830)                   # e32 v.v
    li(p, a5, 0xCAFEBABE)
    run(4, 4, a5, 2, 3, 1, 0x2420, 0x2840)                   # e32 v.x
    run(3, 4, 29, 2, 3, 1, 0x2420, 0x2850)                   # e32 v.i -3
    run(0, 0, 12, 0, 10, 2, 0x2450, 0x2860)                  # e8 v.v vd=0
    run(3, 4, 15, 0, 0, 0, 0x2420, 0x2870)                   # vl=0 no-op
    _a3_hash_slots(p, [(0x2800, 32), (0x2820, 32), (0x2840, 32),
                       (0x2860, 32)])
    emit(jal(x0, 0))
    return p


def a3_fpmove():
    """A5 vector-FP scalar move/merge (OPFVF funct6 0x17): vfmv.v.f and
    vfmerge.vfm at e16/e32/e64.  Covers NaN-boxed and misboxed scalars,
    masked merge selecting scalar vs2, vstart/tail preservation, and a vl=0
    merge no-op.  Spills are hashed in four signature words."""
    p = []; emit = p.append; _a3_prologue(p)
    _a3_int_setup(p)
    # additional masks: e16=0xA5, e64=0x01, e32=0x05
    _a3_write_words(p, 0x2450, [0x000000A5, 0, 0, 0])
    _a3_write_words(p, 0x2460, [0x00000001, 0, 0, 0])
    _a3_write_words(p, 0x24A0, [0x00000005, 0, 0, 0])
    # scalar patterns: 2.25f boxed (flw), same raw bits misboxed (fld),
    # 2.0h boxed/misboxed raw 64-bit, and 1.5d raw 64-bit
    _a3_write_words(p, 0x2470, [0x40100000, 0, 0, 0])
    _a3_write_words(p, 0x2478, [0x40100000, 0x00000000])
    _a3_write_words(p, 0x2480, [0xFFFF4000, 0xFFFFFFFF])
    _a3_write_words(p, 0x2488, [0x00004000, 0x00000000])
    _a3_write_words(p, 0x2490, [0x00000000, 0x40020000])
    emit(FENCE_IORW)
    _a3_load_reg_e8(p, 8, 0x2400)           # vs2

    def run(vm, vd, vs2, fsrc, eew, vl, vstart, old_addr, mask_addr,
            scalar_addr, scalar_kind, spill):
        _a3_load_reg_e8(p, vd, old_addr)
        if mask_addr is not None:
            _a3_load_reg_e8(p, 0, mask_addr)
        _a3_setvl(p, vl, eew, 0)
        li(p, t1, vstart); emit(csrw(VSTART, t1))
        li(p, t1, scalar_addr)
        if scalar_kind == "flw":
            emit(flw(1, t1, 0))
        else:
            emit(fld(1, t1, 0))
        emit(FENCE_IORW)
        emit(a3_vaop_vm(5, 0x17, vm, vd, vs2, fsrc))
        emit(FENCE_IORW)
        _a3_store_reg_e8(p, vd, spill)

    # slot 0: vfmv.v.f e32 boxed (vstart=1), e32 misbox, e64 raw (vstart=1)
    run(1, 4, 0, 1, 2, 4, 1, 0x2420, None, 0x2470, "flw", 0x2800)
    run(1, 4, 0, 1, 2, 4, 0, 0x2420, None, 0x2478, "fld", 0x2810)
    run(1, 4, 0, 1, 3, 2, 1, 0x2420, None, 0x2490, "fld", 0x2820)
    # slot 1: vfmv.v.f e16 boxed (vstart=2, vl=6) and misbox
    run(1, 4, 0, 1, 1, 6, 2, 0x2420, None, 0x2480, "fld", 0x2830)
    run(1, 4, 0, 1, 1, 8, 0, 0x2420, None, 0x2488, "fld", 0x2840)
    # slot 2: vfmerge.vfm e32 boxed (vstart=1, mask=0x2) and misbox (mask=0x5)
    run(0, 4, 8, 1, 2, 3, 1, 0x2420, 0x2440, 0x2470, "flw", 0x2850)
    run(0, 4, 8, 1, 2, 4, 0, 0x2420, 0x24A0, 0x2478, "fld", 0x2860)
    # slot 3: vfmerge.vfm e16 boxed/misbox (mask=0xA5), e64 raw (mask=0x1),
    # and an e32 vl=0 no-op
    run(0, 4, 8, 1, 1, 8, 0, 0x2420, 0x2450, 0x2480, "fld", 0x2870)
    run(0, 4, 8, 1, 1, 8, 0, 0x2420, 0x2450, 0x2488, "fld", 0x2880)
    run(0, 4, 8, 1, 3, 2, 0, 0x2420, 0x2460, 0x2490, "fld", 0x2890)
    run(0, 4, 8, 1, 2, 0, 0, 0x2420, 0x2440, 0x2470, "flw", 0x28A0)
    _a3_hash_slots(p, [(0x2800, 48), (0x2830, 32), (0x2850, 32),
                       (0x2870, 64)])
    emit(jal(x0, 0))
    return p


# ============================================================================
# 2e23 A3 modes: carry engine, Zvbb, whole-register copies, scalar moves
# ============================================================================

def a3_carry():
    """Carry-in add/subtract and mask-result carry forms (vadc/vsbc/vmadc/
    vmsbc) at e8/m2 and e16/e32/e64/m1, with v0 carry bits, vstart/vl tails
    and initialized old destinations/masks."""
    p = []; emit = p.append; _a3_prologue(p)
    src_words = _a3_pat(16, 0x23C00001)
    old_words = _a3_pat(16, 0x23C00002)
    mask_words = _a3_pat(16, 0x23C00003)
    _a3_write_words(p, 0x2400, src_words)
    _a3_write_words(p, 0x2480, old_words)
    _a3_write_words(p, 0x24C0, [0xA5C3F00F, 0x12345678, 0xDEADBEEF, 0xCAFEBABE])
    _a3_write_words(p, 0x2580, mask_words)
    for idx, reg in enumerate((12, 13, 16, 17)):
        _a3_load_reg_e8(p, reg, 0x2400 + 16 * idx)

    def seed_old(dst, addr):
        _a3_load_reg_e8(p, dst, addr)

    def run(sew, lm, vd, vs2, vs1, vm, vl, vs, funct3, funct6, scalar=None,
            spill=(0,), spill_addr=0x2800, old_off=0):
        if scalar is not None:
            li(p, a5, scalar & 0xffffffffffffffff)
        for r in (range(2) if lm > 0 else range(1)):
            seed_old(vd + r, 0x2480 + old_off + 16 * r)
        _a3_load_reg_e8(p, 0, 0x24C0)
        _a3_setvl(p, vl, sew, lm)
        if vs:
            li(p, t1, vs); emit(csrw(VSTART, t1))
        emit(FENCE_IORW)
        emit(a3_vaop_vm(funct3, funct6, vm, vd, vs2, vs1))
        emit(FENCE_IORW)
        for idx, r in enumerate(spill):
            _a3_store_reg_e8(p, r, spill_addr + 16 * idx)

    # slot 0: vadc vvm/vxm/vim
    run(0, 1, 8, 12, 16, 0, 20, 3, 0, 0x10, spill=(8, 9),
        spill_addr=0x2800, old_off=0)
    run(1, 0, 8, 12, 15, 0, 5, 1, 4, 0x10, scalar=0x7C001234,
        spill=(8,), spill_addr=0x2820, old_off=16)
    run(0, 0, 8, 12, 15, 0, 7, 2, 3, 0x10,
        spill=(8,), spill_addr=0x2830, old_off=32)
    _a3_hash_mem(p, 0x2800, 64, 0)

    # slot 1: vsbc vvm/vxm at e16 and e64
    run(0, 1, 8, 12, 16, 0, 20, 3, 0, 0x12, spill=(8, 9),
        spill_addr=0x2840, old_off=0)
    run(1, 0, 8, 12, 15, 0, 5, 1, 4, 0x12, scalar=0x00018000,
        spill=(8,), spill_addr=0x2860, old_off=16)
    run(3, 0, 8, 12, 15, 0, 2, 1, 4, 0x12, scalar=0x8001000000000000,
        spill=(8,), spill_addr=0x2870, old_off=32)
    _a3_hash_mem(p, 0x2840, 64, 1)

    # slot 2: vmadc vvm/vv/vx/vi
    def run_mask(sew, lm, vd, vs2, vs1, vm, vl, vs, funct3, funct6,
                 scalar=None, spill_addr=0x2880, old_off=0):
        if scalar is not None:
            li(p, a5, scalar & 0xffffffffffffffff)
        seed_old(vd, 0x2580 + old_off)
        _a3_load_reg_e8(p, 0, 0x24C0)
        _a3_setvl(p, vl, sew, lm)
        if vs:
            li(p, t1, vs); emit(csrw(VSTART, t1))
        emit(FENCE_IORW)
        emit(a3_vaop_vm(funct3, funct6, vm, vd, vs2, vs1))
        emit(FENCE_IORW)
        _a3_store_reg_e8(p, vd, spill_addr)

    run_mask(0, 1, 4, 12, 16, 0, 20, 3, 0, 0x11,
             spill_addr=0x2880, old_off=0)
    run_mask(1, 0, 4, 12, 16, 1, 5, 1, 0, 0x11,
             spill_addr=0x2890, old_off=0x10)
    run_mask(2, 0, 4, 12, 15, 1, 3, 1, 4, 0x11,
             scalar=0x0000000000008001, spill_addr=0x28A0, old_off=0x20)
    run_mask(3, 0, 4, 12, 15, 1, 2, 1, 3, 0x11,
             spill_addr=0x28B0, old_off=0x30)
    _a3_hash_mem(p, 0x2880, 64, 2)

    # slot 3: vmsbc vvm/vv/vx/vxm
    run_mask(0, 1, 4, 12, 16, 0, 20, 3, 0, 0x13,
             spill_addr=0x28C0, old_off=0)
    run_mask(1, 0, 4, 12, 16, 1, 5, 1, 0, 0x13,
             spill_addr=0x28D0, old_off=0x10)
    run_mask(2, 0, 4, 12, 15, 1, 3, 1, 4, 0x13,
             scalar=0x0000000000008001, spill_addr=0x28E0, old_off=0x20)
    run_mask(3, 0, 4, 12, 15, 0, 2, 1, 4, 0x13,
             scalar=0x8001000000000000, spill_addr=0x28F0, old_off=0x30)
    _a3_hash_mem(p, 0x28C0, 64, 3)
    emit(jal(x0, 0))
    return p


def a3_zvbb():
    """vandn.vv/vx and the six Zvbb unary selectors across e8/e16/e32/e64,
    including masked forms, vstart tails and boundary patterns."""
    p = []; emit = p.append; _a3_prologue(p)
    src_words = [0x00000000, 0xFFFFFFFF, 0x80000001, 0x7FFFFFFE,
                 0x01234567, 0x89ABCDEF, 0xF0F00F0F, 0x55AAAA55,
                 0x00000001, 0x80000000, 0x7F807F80, 0xFF00FF00,
                 0x12345678, 0x9ABCDEF0, 0xAAAAAAAA, 0x55555555]
    old_words = _a3_pat(4, 0x23D00001)
    _a3_write_words(p, 0x2400, src_words)
    _a3_write_words(p, 0x2480, old_words)
    _a3_write_words(p, 0x2540, [0xA5C3F00F, 0x12345678, 0xDEADBEEF, 0xCAFEBABE])
    for k, reg in enumerate((12, 13, 14, 15)):
        _a3_load_reg_e8(p, reg, 0x2400 + 16 * k)

    tests = [
        (0, 0, 0x01, 0, 1, 10, 2, False, 0, 0x01),
        (0, 4, 0x01, 0, 1, 10, 2, True, 0x5A, 0x02),
        (2, 0, 0x01, 0, 0, 3, 1, False, 0, 0x01),
        (1, 4, 0x01, 0, 0, 6, 1, True, 0x03A5, 0x01),
        (0, 2, 0x12, 8, 1, 16, 0, False, 0, 0x03),
        (2, 2, 0x12, 8, 1, 3, 1, False, 0, 0x03),
        (1, 2, 0x12, 9, 1, 5, 1, False, 0, 0x04),
        (3, 2, 0x12, 9, 1, 2, 1, False, 0, 0x04),
        (0, 2, 0x12, 10, 1, 10, 2, False, 0, 0x05),
        (3, 2, 0x12, 10, 0, 2, 0, False, 0, 0x06),
        (0, 2, 0x12, 12, 1, 12, 3, False, 0, 0x07),
        (3, 2, 0x12, 12, 1, 2, 0, False, 0, 0x08),
        (1, 2, 0x12, 13, 1, 7, 1, False, 0, 0x09),
        (2, 2, 0x12, 13, 1, 4, 0, False, 0, 0x0A),
        (0, 2, 0x12, 14, 1, 16, 0, False, 0, 0x0B),
        (2, 2, 0x12, 14, 0, 4, 0, False, 0, 0x0C),
    ]
    for i, (sew, f3, f6, sel, vm, vl, vs, is_vx, sc, vs1_sel) in enumerate(tests):
        _a3_load_reg_e8(p, 8, 0x2480)
        if not vm:
            _a3_load_reg_e8(p, 0, 0x2540)
        if is_vx:
            li(p, a5, sc & 0xffffffffffffffff)
        _a3_setvl(p, vl, sew, 0)
        if vs:
            li(p, t1, vs); emit(csrw(VSTART, t1))
        emit(FENCE_IORW)
        if sel != 0:
            emit(a3_vaop_vm(2, 0x12, vm, 8, 12, sel))
        elif is_vx:
            emit(a3_vaop_vm(4, 0x01, vm, 8, 12, 15))
        else:
            emit(a3_vaop_vm(0, 0x01, vm, 8, 12, 13))
        emit(FENCE_IORW)
        _a3_store_reg_e8(p, 8, 0x2800 + 16 * i)
    _a3_hash_slots(p, [(0x2800, 64), (0x2840, 64), (0x2880, 64), (0x28C0, 64)])
    emit(jal(x0, 0))
    return p


def a3_vmvnr():
    """vmv1r/2r/4r/8r.v with nonzero vstart, vl=0 and vtype that differ from
    the copy geometry, plus a copy into v0 (shadow update)."""
    p = []; emit = p.append; _a3_prologue(p)
    src_words = _a3_pat(64, 0x23E00001)
    old_words = _a3_pat(64, 0x23E00002)
    _a3_write_words(p, 0x2400, src_words)
    _a3_write_words(p, 0x2600, old_words)

    def load_group(base_reg, base_addr, nregs):
        for k in range(nregs):
            _a3_load_reg_e8(p, base_reg + k, base_addr + 16 * k)

    def spill_group(base_reg, base_addr, nregs):
        for k in range(nregs):
            _a3_store_reg_e8(p, base_reg + k, base_addr + 16 * k)

    # slot 0: vmv1r v8<-v16, vmv1r v0<-v16 (v0 shadow), vmv2r v8<-v16
    load_group(16, 0x2400, 8)
    load_group(8, 0x2600, 8)
    _a3_load_reg_e8(p, 0, 0x2600)       # deterministic bytes below vstart
    for nregs, sel, vd, vs2, dst_addr in ((1, 0, 8, 16, 0x2800),
                                           (1, 0, 0, 16, 0x2810),
                                           (2, 1, 8, 16, 0x2820)):
        _a3_setvl(p, 0, 2, 1)
        li(p, t1, 7); emit(csrw(VSTART, t1))
        emit(FENCE_IORW)
        emit(a3_vaop_vm(3, 0x27, 1, vd, vs2, sel))
        emit(FENCE_IORW)
        _a3_store_reg_e8(p, vd, dst_addr)
        if nregs == 2:
            _a3_store_reg_e8(p, vd + 1, dst_addr + 16)
    _a3_hash_mem(p, 0x2800, 64, 0)

    # slot 1: vmv2r.v v8<-v16 with vstart=3, vl=1, e8/m1
    load_group(8, 0x2600, 2)
    _a3_setvl(p, 1, 0, 0)
    li(p, t1, 3); emit(csrw(VSTART, t1))
    emit(FENCE_IORW)
    emit(a3_vaop_vm(3, 0x27, 1, 8, 16, 1))
    emit(FENCE_IORW)
    spill_group(8, 0x2840, 2)
    _a3_hash_mem(p, 0x2840, 32, 1)

    # slot 2: vmv4r.v v8<-v16
    load_group(8, 0x2600, 4)
    _a3_setvl(p, 0, 0, 3)
    emit(FENCE_IORW)
    emit(a3_vaop_vm(3, 0x27, 1, 8, 16, 3))
    emit(FENCE_IORW)
    spill_group(8, 0x2860, 4)
    _a3_hash_mem(p, 0x2860, 64, 2)

    # slot 3: vmv8r.v v8<-v16
    load_group(8, 0x2600, 8)
    _a3_setvl(p, 16, 1, 2)
    emit(FENCE_IORW)
    emit(a3_vaop_vm(3, 0x27, 1, 8, 16, 7))
    emit(FENCE_IORW)
    spill_group(8, 0x28A0, 8)
    _a3_hash_mem(p, 0x28A0, 128, 3)
    emit(jal(x0, 0))
    return p


def a3_scalarmove():
    """vmv.s.x / vmv.x.s / vfmv.s.f / vfmv.f.s with SEW widths, NaN-boxing
    and misboxing, vl/vstart edge semantics, and dependent scalar consumes."""
    p = []; emit = p.append; _a3_prologue(p)
    vwords = [0x89ABCDEF, 0x01234567, 0x55667788, 0x11223344,
              0x809FC0FF, 0x7F0001FE, 0xAAAAAAAA, 0xBBBBBBBB,
              0xCCCCCCCC, 0xDDDDDDDD, 0xEEEEEEEE, 0xFFFFFFFF,
              0x12345678, 0x9ABCDEF0, 0x0F1E2D3C, 0x4B5A6978]
    old_words = [0xAAAAAAAA, 0xAAAAAAAA, 0xBBBBBBBB, 0xBBBBBBBB,
                 0xCCCCCCCC, 0xCCCCCCCC, 0xDDDDDDDD, 0xDDDDDDDD,
                 0x11111111, 0x22222222, 0x33333333, 0x44444444,
                 0x55555555, 0x66666666, 0x77777777, 0x88888888]
    _a3_write_words(p, 0x2400, vwords)
    _a3_write_words(p, 0x2480, old_words)
    # scalar FP sources: boxed f32 (flw at 0x2500), misboxed f32 raw u64
    # (fld at 0x2508: low=3fc00000 high=0), boxed f16 word (0x2510),
    # raw f64 3.0 (0x2518).
    _a3_write_words(p, 0x2500, [0x3FC00000, 0, 0x3FC00000, 0,
                                0xFFFF3C00, 0xFFFFFFFF, 0x00000000,
                                0x40080000])
    for k in range(4):
        _a3_load_reg_e8(p, 12 + k, 0x2400 + 16 * k)

    # slot 0: vmv.s.x at e8/e16/e32/e64 with old vd
    for idx, (sew, sc) in enumerate(((0, 0x123456789ABCDEF0),
                                      (1, 0x123456789ABCDEF0),
                                      (2, 0xCAFEBABE12345678),
                                      (3, 0x0123456789ABCDEF))):
        _a3_load_reg_e8(p, 8, 0x2480)
        li(p, a5, sc & 0xffffffffffffffff)
        _a3_setvl(p, 4, sew, 0)
        emit(FENCE_IORW)
        emit(a3_vaop_vm(6, 0x10, 1, 8, 0, 15))
        emit(FENCE_IORW)
        _a3_store_reg_e8(p, 8, 0x2800 + 16 * idx)
    _a3_hash_mem(p, 0x2800, 64, 0)

    # slot 1: vmv.s.x no-ops (vl=0, vstart==vl), write with vstart<vl, and
    # f16 boxed vfmv.s.f
    _a3_load_reg_e8(p, 8, 0x2480); _a3_setvl(p, 0, 2, 0); li(p, a5, 0xCAFEBABE)
    emit(FENCE_IORW); emit(a3_vaop_vm(6, 0x10, 1, 8, 0, 15)); emit(FENCE_IORW)
    _a3_store_reg_e8(p, 8, 0x2840)
    _a3_load_reg_e8(p, 8, 0x2480); _a3_setvl(p, 4, 2, 0)
    li(p, t1, 4); emit(csrw(VSTART, t1)); li(p, a5, 0xCAFEBABE)
    emit(FENCE_IORW); emit(a3_vaop_vm(6, 0x10, 1, 8, 0, 15)); emit(FENCE_IORW)
    _a3_store_reg_e8(p, 8, 0x2850)
    _a3_load_reg_e8(p, 8, 0x2480); _a3_setvl(p, 4, 2, 0)
    li(p, t1, 2); emit(csrw(VSTART, t1)); li(p, a5, 0xCAFEBABE)
    emit(FENCE_IORW); emit(a3_vaop_vm(6, 0x10, 1, 8, 0, 15)); emit(FENCE_IORW)
    _a3_store_reg_e8(p, 8, 0x2860)
    _a3_load_reg_e8(p, 8, 0x2480)
    li(p, t1, 0x2510); emit(flw(1, t1, 0))
    _a3_setvl(p, 8, 1, 0); emit(FENCE_IORW)
    emit(a3_vaop_vm(5, 0x10, 1, 8, 0, 1)); emit(FENCE_IORW)
    _a3_store_reg_e8(p, 8, 0x2870)
    _a3_hash_mem(p, 0x2840, 64, 1)

    # slot 2: vfmv.s.f e32 boxed, e32 misboxed, e64 raw, e16 vl=0 no-op
    for idx, (sew, src_kind, addr, vl) in enumerate((
            (2, "flw", 0x2500, 4),
            (2, "fld", 0x2508, 4),
            (3, "fld", 0x2518, 2),
            (1, "flw", 0x2510, 0))):
        _a3_load_reg_e8(p, 8, 0x2480)
        if src_kind == "flw":
            li(p, t1, addr); emit(flw(1, t1, 0))
        else:
            li(p, t1, addr); emit(fld(1, t1, 0))
        _a3_setvl(p, vl, sew, 0)
        emit(FENCE_IORW)
        emit(a3_vaop_vm(5, 0x10, 1, 8, 0, 1))
        emit(FENCE_IORW)
        _a3_store_reg_e8(p, 8, 0x2880 + 16 * idx)
    _a3_hash_mem(p, 0x2880, 64, 2)

    # slot 3: vector-to-scalar results.  vmv.x.s e8/e16/e32/e64 (element0
    # 0xef/cdef/89abcdef/0123456789abcdef) with vl=0/vstart=2 (must still
    # read element0), then e16 with vl=4; vfmv.f.s e16/e32/e64 boxed.
    for idx, sew in enumerate((0, 1, 2, 3)):
        _a3_load_reg_e8(p, 12, 0x2400)
        _a3_setvl(p, 0, sew, 0)
        li(p, t1, 2); emit(csrw(VSTART, t1))
        emit(FENCE_IORW)
        emit(a3_vaop_vm(2, 0x10, 1, a0, 12, 0))
        emit(FENCE_IORW)
        li(p, t0, 0x28C0 + 8 * idx); emit(sd(a0, t0, 0))
    _a3_setvl(p, 4, 1, 0)
    emit(FENCE_IORW)
    emit(a3_vaop_vm(2, 0x10, 1, a0, 12, 0)); emit(FENCE_IORW)
    li(p, t0, 0x28C0 + 32); emit(sd(a0, t0, 0))
    _a3_load_reg_e8(p, 12, 0x2400)
    for idx, sew in enumerate((1, 2, 3)):
        _a3_setvl(p, 0, sew, 0)
        emit(FENCE_IORW)
        emit(a3_vaop_vm(1, 0x10, 1, 2, 12, 0))
        emit(FENCE_IORW)
        li(p, t0, 0x28C0 + 40 + 8 * idx)
        emit(fsd(2, t0, 0))
    _a3_hash_mem(p, 0x28C0, 64, 3)
    emit(jal(x0, 0))
    return p


def a3_maskcnt():
    """vcpop.m/vfirst.m scalar-destination mask reductions across vl 0/1/
    63/64/65/80/127/128, with and without v0 masking."""
    p = []; emit = p.append; _a3_prologue(p)
    src_words = [0x80000800, 0x55AAF00F, 0x00800100, 0x000000FF]
    v0_words  = [0xFFFF0000, 0xF00F0000, 0xFFFFFFFF, 0x00000000]
    _a3_write_words(p, 0x2400, src_words)
    _a3_write_words(p, 0x2410, v0_words)
    # Alternate mask with the first 64 bits clear and the upper 64 bits set,
    # so masked vfirst returns a beat-1 index (>63) and vl65 sees no active bit.
    _a3_write_words(p, 0x2420, [0, 0, 0xFFFFFFFF, 0xFFFFFFFF])
    _a3_load_reg_e8(p, 12, 0x2400)
    _a3_load_reg_e8(p, 0, 0x2410)

    cases = []
    for vl in (80, 0, 64, 1, 127, 128, 65, 63):
        for opname in ("vcpop", "vfirst"):
            for vm in (1, 0):
                cases.append((vl, opname, vm))
    for i, (vl, nm, vm) in enumerate(cases):
        if i == 16:
            _a3_load_reg_e8(p, 0, 0x2420)
        _a3_setvl(p, vl, 0, 3)
        emit(FENCE_IORW)
        sel = 16 if nm == "vcpop" else 17
        emit(a3_vaop_vm(2, 0x10, vm, a0, 12, sel))
        emit(FENCE_IORW)
        li(p, t0, 0x2800 + 8 * i)
        emit(sd(a0, t0, 0))
    _a3_hash_slots(p, [(0x2800, 64), (0x2840, 64), (0x2880, 64), (0x28C0, 64)])
    emit(jal(x0, 0))
    return p



def a3_elemwalk():
    """Element Walker differential: gather/slide/compress with multi-cycle
    indexed VRF reads, masks, vstart, tails, fractional LMUL and FP slide1
    NaN-box handling.  Output is a 64-bit rotating/xor hash of the spilled
    destination bytes in signature words 0..1 (words 2..3 zero)."""
    p = []
    emit = p.append
    _a3_prologue(p)

    def words_of(bs):
        return [int.from_bytes(bytes(bs[i:i+4]), "little")
                for i in range(0, len(bs), 4)]

    def mkmask(bits):
        b = bytearray(16)
        for x in bits:
            b[x // 8] |= 1 << (x % 8)
        return bytes(b)

    # --- input data layout relative to 0x2400 ---
    srcw = _a3_pat(32, 0x24E00001)          # 0x000..0x07f source data
    oldw = _a3_pat(32, 0x24E00002)          # 0x080..0x0ff old vd
    m0w = words_of(mkmask([0, 2, 5, 8, 13, 31, 32, 63, 64, 65, 90, 127]))
    m1w = words_of(mkmask([1, 3, 4, 9, 16, 33, 40, 62, 66, 80, 100, 126]))
    idx8 = bytearray()
    for x in ([3,1,4,15,16,0,7,31, 2,9,8,20,32,17,6,5,
               23,11,10,12,13,14,28,27, 18,19,21,22,24,25,26,29,
               30,31,0,1,2,3,4,5, 6,7,8,9,10,11,12,13,
               14,15,16,17,18,19,20,21, 22,23,24,25,26,27,28,29]):
        idx8 += bytes([x & 0xff])
    idx16 = bytearray()
    for x in ([3,1,4,7, 8,2,0,5, 15,16,9,6, 10,11,12,13,
               31,32,14,20, 21,22,23,24, 25,26,27,28, 29,30,17,18]):
        idx16 += x.to_bytes(2, "little")
    i32w = [3, 1, 4, 2, 0, 7, 6, 5]
    i64w = [1, 0, 0, 0, 2, 0, 3, 0]
    fpw = [(0x200, 0x40400000), (0x204, 0x00000000),
           (0x208, 0x40400000), (0x20c, 0x00000000),
           (0x210, 0xffff4200), (0x214, 0xffffffff),
           (0x218, 0x00004200), (0x21c, 0x00000000),
           (0x220, 0x00000000), (0x224, 0x40080000)]

    # write all constant words through one base register (offsets < 2K)
    li(p, s0 if False else a0, 0x2400)
    words = []
    for i, w in enumerate(srcw):
        words.append((4 * i, w))
    for i, w in enumerate(oldw):
        words.append((0x80 + 4 * i, w))
    for i, w in enumerate(m0w):
        words.append((0x100 + 4 * i, w))
    for i, w in enumerate(m1w):
        words.append((0x110 + 4 * i, w))
    for i, w in enumerate(words_of(idx8)):
        words.append((0x120 + 4 * i, w))
    for i, w in enumerate(i32w):
        words.append((0x160 + 4 * i, w))
    for i, w in enumerate(words_of(idx16)):
        words.append((0x180 + 4 * i, w))
    for i, w in enumerate(i64w):
        words.append((0x1c0 + 4 * i, w))
    for off, w in fpw:
        words.append((off, w))
    for off, w in words:
        li(p, t0, w & 0xffffffff)
        emit(sw(t0, a0, off))
    emit(FENCE_IORW)

    # base registers: s0=src 0x2400, s1=old 0x2480, s2=mask0 0x2500,
    # s3=mask1 0x2510, s4=idx8 0x2520, s5=idx32 0x2560, s6=idx16 0x2580,
    # s7=idx64 0x25c0, s8=spill 0x2800; a0=fp scalar base 0x2600.
    li(p, s0, 0x2400)
    emit(addi(s1, s0, 0x80))
    emit(addi(s2, s0, 0x100))
    emit(addi(s3, s0, 0x110))
    emit(addi(s4, s0, 0x120))
    emit(addi(s5, s0, 0x160))
    emit(addi(s6, s0, 0x180))
    emit(addi(s7, s0, 0x1c0))
    li(p, s8, 0x2800)
    emit(addi(a0, s0, 0x200))

    # vtype e8/m1 vl=16 for register loads/spills
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))

    spill_ptr = [0x2800]
    regions = [(0x2400, s0), (0x2480, s1), (0x2500, s2), (0x2510, s3),
               (0x2520, s4), (0x2560, s5), (0x2580, s6), (0x25c0, s7)]

    def region_base(addr):
        best = regions[0]
        for r in regions:
            if r[0] <= addr:
                best = r
        return best[1], addr - best[0]

    def ld_e8(reg, base_reg, off):
        if off == 0:
            emit(vle8(reg, base_reg))
        else:
            emit(addi(t1, base_reg, off))
            emit(vle8(reg, t1))

    def st_e8(reg, off):
        if off == 0:
            emit(vse8(reg, s8))
        else:
            emit(addi(t1, s8, off))
            emit(vse8(reg, t1))

    def load_group(dst, nregs, addr):
        br, off0 = region_base(addr)
        for k in range(nregs):
            ld_e8(dst + k, br, off0 + 16 * k)

    def do_op(name, opword, sew, lm, vl, vs=0, vm=1, vd=8, nregs=1,
              mask_addr=None, mask_reg=0, scalar=None, fp=None, idx=None,
              overlap=False, spill_n=None):
        if overlap:
            load_group(vd, nregs, 0x2400)
        else:
            load_group(vd, nregs, 0x2480)
            load_group(16, nregs, 0x2400)
        if idx is not None:
            ib, inreg, iaddr = idx
            load_group(ib, inreg, iaddr)
        if mask_addr is not None:
            load_group(mask_reg, 1, mask_addr)
        _a3_setvl(p, vl, sew, lm)
        if vs:
            emit(addi(t1, x0, vs))
            emit(csrw(VSTART, t1))
        if scalar is not None:
            li(p, a5, scalar & 0xffffffffffffffff)
        if fp is not None:
            kind, faddr = fp
            emit(addi(t1, a0, faddr - 0x2600))
            if kind == "flw":
                emit(flw(1, t1, 0))
            else:
                emit(fld(1, t1, 0))
        emit(FENCE_IORW)
        emit(opword)
        emit(FENCE_IORW)
        # spill with e8/m1 vl16; this also resets vstart and leaves e8/m1
        # active for the next case's register loads.
        emit(addi(t0, x0, 16))
        emit(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
        sn = nregs if spill_n is None else spill_n
        for k in range(sn):
            st_e8(vd + k, spill_ptr[0] - 0x2800)
            spill_ptr[0] += 16
        emit(FENCE_IORW)

    GATHER = lambda vd, vs2, vs1: a3_vopvv(0x0c, vd, vs2, vs1)
    GATHER_X = lambda vd, vs2, rs1: a3_vopvx(0x0c, vd, vs2, rs1)
    GATHER_I = lambda vd, vs2, imm: a3_vopvi(0x0c, vd, vs2, imm)
    GATHER16 = lambda vd, vs2, vs1: a3_vopvv(0x0e, vd, vs2, vs1)
    UP_X = lambda vd, vs2, rs1: a3_vopvx(0x0e, vd, vs2, rs1)
    UP_I = lambda vd, vs2, imm: a3_vopvi(0x0e, vd, vs2, imm)
    DN_X = lambda vd, vs2, rs1: a3_vopvx(0x0f, vd, vs2, rs1)
    DN_I = lambda vd, vs2, imm: a3_vopvi(0x0f, vd, vs2, imm)
    S1UP = lambda vd, vs2, rs1: a3_vopmvx(0x0e, vd, vs2, rs1)
    S1DN = lambda vd, vs2, rs1: a3_vopmvx(0x0f, vd, vs2, rs1)
    VFS1UP = lambda vd, vs2, vm: a3_vaop_vm(5, 0x0e, vm, vd, vs2, 1)
    VFS1DN = lambda vd, vs2, vm: a3_vaop_vm(5, 0x0f, vm, vd, vs2, 1)
    COMP = lambda vd, vs2, vs1: a3_vaop_vm(2, 0x17, 1, vd, vs2, vs1)

    # ---- gather ----
    do_op("gather vv e8/m2", GATHER(8, 16, 4), 0, 1, 20, 0, 1,
          nregs=2, idx=(4, 2, 0x2520))
    do_op("gather vx e16/m1", GATHER_X(8, 16, a5), 1, 0, 5, 1, 1,
          scalar=7)
    do_op("gather vi e32/m1", GATHER_I(8, 16, 2), 2, 0, 3, 0, 1)
    do_op("gather vv e32/m1 masked", GATHER(8, 16, 4), 2, 0, 4, 0, 0,
          mask_addr=0x2500, idx=(4, 1, 0x2560))
    do_op("gather vi e64/m1", GATHER_I(8, 16, 1), 3, 0, 2, 0, 1)
    do_op("gather16 e8/m1", GATHER16(8, 16, 4), 0, 0, 10, 2, 1,
          idx=(4, 2, 0x2580))
    do_op("gather16 e8/m2 masked", GATHER16(8, 16, 4), 0, 1, 24, 0, 0,
          nregs=2, mask_addr=0x2510, idx=(4, 4, 0x2580))

    # ---- slide up/down ----
    do_op("up vx e32/m1", UP_X(8, 16, a5), 2, 0, 4, 0, 1, scalar=1)
    do_op("up vi e8/m2", UP_I(8, 16, 3), 0, 1, 20, 5, 1, nregs=2)
    do_op("up vx e16/m1 masked", UP_X(8, 16, a5), 1, 0, 5, 2, 0,
          mask_addr=0x2500, scalar=2)
    do_op("up vx e64/m1 noop", UP_X(8, 16, a5), 3, 0, 2, 0, 1, scalar=3)
    do_op("up frac e32/mf2", UP_X(8, 16, a5), 2, 7, 2, 0, 1, scalar=1)
    do_op("down vx e32/m1", DN_X(8, 16, a5), 2, 0, 4, 0, 1, scalar=1)
    do_op("down vi e8/m2 masked", DN_I(8, 16, 5), 0, 1, 20, 3, 0,
          nregs=2, mask_addr=0x2510)
    do_op("down vx e64/m1 out", DN_X(8, 16, a5), 3, 0, 2, 0, 1, scalar=2)
    do_op("down vx e16/m2 vl<vlmax", DN_X(8, 16, a5), 1, 1, 8, 0, 1,
          nregs=2, scalar=2)
    do_op("down overlap vd=vs2", DN_X(8, 8, a5), 2, 0, 4, 0, 1,
          overlap=True, scalar=1)
    do_op("down overlap vd=vs2 vstart2", DN_X(8, 8, a5), 2, 0, 4, 2, 1,
          overlap=True, scalar=1)

    # ---- slide1 up/down ----
    do_op("s1up e32/m1", S1UP(8, 16, a5), 2, 0, 4, 0, 1, scalar=0x99)
    do_op("s1up e8/m2 masked", S1UP(8, 16, a5), 0, 1, 20, 6, 0,
          nregs=2, mask_addr=0x2500, scalar=0xAB)
    do_op("s1dn e16/m1", S1DN(8, 16, a5), 1, 0, 5, 2, 1, scalar=0x1234)
    do_op("s1dn e32/m1 vl3", S1DN(8, 16, a5), 2, 0, 3, 0, 1,
          scalar=0xdeadbeef)
    do_op("s1dn e64/m1 masked", S1DN(8, 16, a5), 3, 0, 2, 0, 0,
          mask_addr=0x2510, scalar=0x0123456789abcdef)
    do_op("vfs1up e32 boxed", VFS1UP(8, 16, 1), 2, 0, 4, 1, 1,
          fp=("flw", 0x2600))
    do_op("vfs1up e32 misbox masked", VFS1UP(8, 16, 0), 2, 0, 4, 0, 0,
          mask_addr=0x2500, fp=("fld", 0x2608))
    do_op("vfs1dn e16 boxed", VFS1DN(8, 16, 1), 1, 0, 6, 2, 1,
          fp=("fld", 0x2610))
    do_op("vfs1dn e16 misbox masked", VFS1DN(8, 16, 0), 1, 0, 8, 0, 0,
          mask_addr=0x2510, fp=("fld", 0x2618))

    # ---- compress ----
    do_op("compress e32/m1 vl4", COMP(8, 16, 4), 2, 0, 4, 0, 1,
          mask_addr=0x2500, mask_reg=4)
    do_op("compress e8/m2", COMP(8, 16, 4), 0, 1, 20, 0, 1, nregs=2,
          mask_addr=0x2500, mask_reg=4)
    do_op("compress e8/m8 crossbeat", COMP(8, 16, 4), 0, 3, 100, 0, 1,
          nregs=8, spill_n=1, mask_addr=0x2500, mask_reg=4)
    do_op("compress vl0", COMP(8, 16, 4), 2, 0, 0, 0, 1,
          mask_addr=0x2500, mask_reg=4)

    # compact hash loop over all spilled bytes: 64-bit rotate-left-7 / xor
    total_bytes = spill_ptr[0] - 0x2800
    if total_bytes > 0x800:
        raise SystemExit("a3_elemwalk spill overflow: %d bytes" % total_bytes)
    li(p, a0, 0x2800)
    li(p, a1, total_bytes)
    emit(addi(t4, x0, 0))
    loop_start = len(p)
    emit(ld(t5, a0, 0))
    emit(slli(t3, t4, 7))
    emit(srli(t2, t4, 57))
    emit(or_(t3, t3, t2))
    emit(xor_(t4, t3, t5))
    emit(addi(a0, a0, 8))
    emit(addi(a1, a1, -8))
    loop_end = len(p)
    emit(bne(a1, x0, (loop_start - loop_end) * 4))
    emit(sw(t4, a2, 0))
    emit(srli(t3, t4, 32))
    emit(sw(t3, a2, 4))
    emit(sw(x0, a2, 8))
    emit(sw(x0, a2, 12))
    emit(jal(x0, 0))
    return p


def a3_stateful():
    """Stateful Engine differential: integer reductions (normal + widening),
    mask-prefix unary, viota and vid across masks, vstart-free masked forms,
    multiple beats, tails, LMUL groups and fractional LMUL.  Signature words
    0..1 carry the 64-bit rotate/xor hash of all spilled destination bytes;
    words 2..3 are zero."""
    p = []
    emit = p.append
    _a3_prologue(p)

    def words_of(bs):
        return [int.from_bytes(bytes(bs[i:i+4]), "little")
                for i in range(0, len(bs), 4)]

    def mkmask(bits):
        b = bytearray(16)
        for x in bits:
            b[x // 8] |= 1 << (x % 8)
        return bytes(b)

    # data memory 0x2400..:
    #   0x2400 source vs2 data (64 B), 0x2440 old vd (64 B)
    #   0x2480 seed register bytes (16 B)
    #   0x24a0 mask0, 0x24b0 mask1, 0x24c0 mask2 (bit70 only), 0x24d0 zeros
    srcw = _a3_pat(16, 0x25F00001)          # 64 bytes
    oldw = _a3_pat(16, 0x25F00002)
    seedw = [0x89abcdef, 0x01234567, 0x0badf00d, 0xdeadbeef]
    m0w = words_of(mkmask([0, 1, 3, 5, 8, 13, 31, 32, 63, 64, 65, 70, 90, 127]))
    m1w = words_of(mkmask([2, 4, 7, 16, 33, 40, 62, 66, 80, 100, 126]))
    m2w = words_of(mkmask([70]))
    data = []
    for i, w in enumerate(srcw): data.append((0x000 + 4 * i, w))
    for i, w in enumerate(oldw): data.append((0x040 + 4 * i, w))
    for i, w in enumerate(seedw): data.append((0x080 + 4 * i, w))
    for i, w in enumerate(m0w): data.append((0x0a0 + 4 * i, w))
    for i, w in enumerate(m1w): data.append((0x0b0 + 4 * i, w))
    for i, w in enumerate(m2w): data.append((0x0c0 + 4 * i, w))
    for i in range(4): data.append((0x0d0 + 4 * i, 0))
    li(p, a0, 0x2400)
    for off, w in data:
        li(p, t0, w & 0xffffffff)
        emit(sw(t0, a0, off))
    emit(FENCE_IORW)

    # s0=src, s1=old, s2=seed, s3=mask0, s4=mask1, s5=mask2, s6=zero,
    # s7=spill base 0x2800
    li(p, s0, 0x2400)
    emit(addi(s1, s0, 0x40))
    emit(addi(s2, s0, 0x80))
    emit(addi(s3, s0, 0xa0))
    emit(addi(s4, s0, 0xb0))
    emit(addi(s5, s0, 0xc0))
    emit(addi(s6, s0, 0xd0))
    li(p, s7, 0x2800)

    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))

    mask_base = {0x24a0: s3, 0x24b0: s4, 0x24c0: s5, 0x24d0: s6}
    spill_ptr = [0x2800]

    def ld_e8(reg, base_reg, off):
        if off == 0:
            emit(vle8(reg, base_reg))
        else:
            emit(addi(t1, base_reg, off))
            emit(vle8(reg, t1))

    def st_e8(reg, off):
        if off == 0:
            emit(vse8(reg, s7))
        else:
            emit(addi(t1, s7, off))
            emit(vse8(reg, t1))

    def load_group(dst, nregs, src_base_reg, off0=0):
        for k in range(nregs):
            ld_e8(dst + k, src_base_reg, off0 + 16 * k)

    def spill_group(reg, nregs):
        emit(addi(t0, x0, 16))
        emit(vsetvli(x0, t0, vt(0, 0, ta=0, ma=0)))
        for k in range(nregs):
            st_e8(reg + k, spill_ptr[0] - 0x2800)
            spill_ptr[0] += 16
        emit(FENCE_IORW)

    # kind: "red" / "wide" / "maskpfx" / "iota" / "vid"
    def do_case(name, opword, kind, sew, lm, vl, vm=1, dest_nregs=1,
                src_nregs=1, seed=False, mask_src=None, mask_v0=None, vs=0):
        if kind in ("red", "wide"):
            load_group(8, dest_nregs, s1, 0)
            load_group(16, src_nregs, s0, 0)
            if seed:
                ld_e8(4, s2, 0)
        elif kind == "maskpfx" or kind == "iota":
            load_group(8, dest_nregs, s1, 0)
            ld_e8(4, mask_base[mask_src], 0)
        else:  # vid
            load_group(8, dest_nregs, s1, 0)
        if vm == 0:
            ld_e8(0, mask_base[mask_v0], 0)
        _a3_setvl(p, vl, sew, lm)
        if vs:
            emit(addi(t1, x0, vs))
            emit(csrw(VSTART, t1))
        emit(FENCE_IORW)
        emit(opword)
        emit(FENCE_IORW)
        spill_group(8, dest_nregs)

    def RED(f6, vm, vd, vs2, vs1):
        return a3_vaop_vm(2, f6, vm, vd, vs2, vs1)
    def WRED(f6, vm, vd, vs2, vs1):
        return a3_vaop_vm(0, f6, vm, vd, vs2, vs1)
    def MASKPFX(sel, vm, vd, vs2):
        return a3_vaop_vm(2, 0x14, vm, vd, vs2, sel)
    def IOTA(vm, vd, vs2):
        return a3_vaop_vm(2, 0x14, vm, vd, vs2, 0x10)
    def VID(vm, vd):
        return a3_vaop_vm(2, 0x14, vm, vd, 0, 0x11)

    # ---- integer reductions: OPMVV funct6 0x00..0x07 ----
    do_case("redsum e8/m1", RED(0x00, 1, 8, 16, 4), "red", 0, 0, 8,
            dest_nregs=1, src_nregs=1, seed=True)
    do_case("redsum e16/m1 masked", RED(0x00, 0, 8, 16, 4), "red", 1, 0, 5,
            vm=0, dest_nregs=1, src_nregs=1, seed=True, mask_v0=0x24b0)
    do_case("redsum e32/m1", RED(0x00, 1, 8, 16, 4), "red", 2, 0, 4,
            dest_nregs=1, src_nregs=1, seed=True)
    do_case("redsum e64/m1", RED(0x00, 1, 8, 16, 4), "red", 3, 0, 2,
            dest_nregs=1, src_nregs=1, seed=True)
    do_case("redand e8/m1 masked", RED(0x01, 0, 8, 16, 4), "red", 0, 0, 8,
            vm=0, dest_nregs=1, src_nregs=1, seed=True, mask_v0=0x24a0)
    do_case("redor e16/m2", RED(0x02, 1, 8, 16, 4), "red", 1, 1, 8,
            dest_nregs=1, src_nregs=2, seed=True)
    do_case("redxor e32/m1 masked", RED(0x03, 0, 8, 16, 4), "red", 2, 0, 4,
            vm=0, dest_nregs=1, src_nregs=1, seed=True, mask_v0=0x24b0)
    do_case("redminu e8/m2", RED(0x04, 1, 8, 16, 4), "red", 0, 1, 12,
            dest_nregs=1, src_nregs=2, seed=True)
    do_case("redmin e32/m1", RED(0x05, 1, 8, 16, 4), "red", 2, 0, 4,
            dest_nregs=1, src_nregs=1, seed=True)
    do_case("redmaxu e16/m1", RED(0x06, 1, 8, 16, 4), "red", 1, 0, 5,
            dest_nregs=1, src_nregs=1, seed=True)
    do_case("redmax e64/m1", RED(0x07, 1, 8, 16, 4), "red", 3, 0, 2,
            dest_nregs=1, src_nregs=1, seed=True)
    do_case("redsum vl0", RED(0x00, 1, 8, 16, 4), "red", 2, 0, 0,
            dest_nregs=1, src_nregs=1, seed=True)
    # ---- widening reductions: OPIVV funct6 0x30/0x31 ----
    do_case("vwredsumu e8/m2", WRED(0x30, 1, 8, 16, 4), "wide", 0, 1, 12,
            dest_nregs=1, src_nregs=2, seed=True)
    do_case("vwredsum e8/m2 masked", WRED(0x31, 0, 8, 16, 4), "wide", 0, 1, 12,
            vm=0, dest_nregs=1, src_nregs=2, seed=True, mask_v0=0x24a0)
    do_case("vwredsumu e16/m1", WRED(0x30, 1, 8, 16, 4), "wide", 1, 0, 4,
            dest_nregs=1, src_nregs=1, seed=True)
    do_case("vwredsum e16/m2 masked", WRED(0x31, 0, 8, 16, 4), "wide", 1, 1, 8,
            vm=0, dest_nregs=1, src_nregs=2, seed=True, mask_v0=0x24b0)
    do_case("vwredsum e32/m1", WRED(0x31, 1, 8, 16, 4), "wide", 2, 0, 2,
            dest_nregs=1, src_nregs=1, seed=True)

    # ---- mask-prefix unary: OPMVV funct6 0x14, selectors 1/2/3 ----
    do_case("vmsbf vl80", MASKPFX(1, 1, 8, 4), "maskpfx", 0, 3, 80,
            dest_nregs=1, mask_src=0x24a0)
    do_case("vmsif vl80 masked", MASKPFX(3, 0, 8, 4), "maskpfx", 0, 3, 80,
            vm=0, dest_nregs=1, mask_src=0x24a0, mask_v0=0x24b0)
    do_case("vmsof vl80", MASKPFX(2, 1, 8, 4), "maskpfx", 0, 3, 80,
            dest_nregs=1, mask_src=0x24a0)
    do_case("vmsbf vl8 beyond-src", MASKPFX(1, 1, 8, 4), "maskpfx", 0, 0, 8,
            dest_nregs=1, mask_src=0x24c0)
    do_case("vmsif vl8 masked beyond", MASKPFX(3, 0, 8, 4), "maskpfx", 0, 0, 8,
            vm=0, dest_nregs=1, mask_src=0x24c0, mask_v0=0x24b0)
    do_case("vmsof vl8 masked", MASKPFX(2, 0, 8, 4), "maskpfx", 0, 0, 8,
            vm=0, dest_nregs=1, mask_src=0x24a0, mask_v0=0x24b0)

    # ---- viota.m ----
    do_case("viota e8/m2", IOTA(1, 8, 4), "iota", 0, 1, 12,
            dest_nregs=2, mask_src=0x24a0)
    do_case("viota e8/m2 masked", IOTA(0, 8, 4), "iota", 0, 1, 12,
            vm=0, dest_nregs=2, mask_src=0x24a0, mask_v0=0x24b0)
    do_case("viota e32/m1", IOTA(1, 8, 4), "iota", 2, 0, 3,
            dest_nregs=1, mask_src=0x24a0)
    do_case("viota e64/m2 masked", IOTA(0, 8, 4), "iota", 3, 1, 3,
            vm=0, dest_nregs=2, mask_src=0x24a0, mask_v0=0x24b0)
    do_case("viota frac e8/mf2", IOTA(0, 8, 4), "iota", 0, 7, 4,
            vm=0, dest_nregs=1, mask_src=0x24a0, mask_v0=0x24b0)

    # ---- vid.v ----
    do_case("vid e8/m2", VID(1, 8), "vid", 0, 1, 12, dest_nregs=2)
    do_case("vid e8/m2 masked", VID(0, 8), "vid", 0, 1, 12,
            vm=0, dest_nregs=2, mask_v0=0x24b0)
    do_case("vid e32/m1", VID(1, 8), "vid", 2, 0, 3, dest_nregs=1)
    do_case("vid e64/m1 masked", VID(0, 8), "vid", 3, 0, 2,
            vm=0, dest_nregs=1, mask_v0=0x24a0)
    do_case("vid e16/m1 masked", VID(0, 8), "vid", 1, 0, 5,
            vm=0, dest_nregs=1, mask_v0=0x24b0)
    do_case("vid vl0", VID(1, 8), "vid", 2, 0, 0, dest_nregs=1)
    do_case("vid e16/m1 vstart3", VID(1, 8), "vid", 1, 0, 6, vs=3,
            dest_nregs=1)
    do_case("vid e8/m2 masked vstart5", VID(0, 8), "vid", 0, 1, 12,
            vm=0, dest_nregs=2, mask_v0=0x24b0, vs=5)

    total_bytes = spill_ptr[0] - 0x2800
    if total_bytes > 0x800:
        raise SystemExit("a3_stateful spill overflow: %d bytes" % total_bytes)
    li(p, a0, 0x2800)
    li(p, a1, total_bytes)
    emit(addi(t4, x0, 0))
    loop_start = len(p)
    emit(ld(t5, a0, 0))
    emit(slli(t3, t4, 7))
    emit(srli(t2, t4, 57))
    emit(or_(t3, t3, t2))
    emit(xor_(t4, t3, t5))
    emit(addi(a0, a0, 8))
    emit(addi(a1, a1, -8))
    loop_end = len(p)
    emit(bne(a1, x0, (loop_start - loop_end) * 4))
    emit(sw(t4, a2, 0))
    emit(srli(t3, t4, 32))
    emit(sw(t3, a2, 4))
    emit(sw(x0, a2, 8))
    emit(sw(x0, a2, 12))
    emit(jal(x0, 0))
    return p

A3_MODES = ("a3vwadd", "a3vwaddw", "a3vwaddx", "a3vwaddwx", "a3vwsll",
            "a3ext", "a3ext8", "a3narrow", "a3narrowx", "a3narrowni",
            "a3frac", "a3vsmul", "a3vsmulx", "a3wmul", "a3wmulx",
            "a3wmacc", "a3wmaccx", "a3ctx", "a3interleave", "a3maxgrp",
            "a3lmul8", "a3vsmul64", "a3irq", "a3flush", "a3fpwloop",
            "a3fpwirq", "a3fpwctx",
            "a3masklog", "a3merge", "a3move", "a3fpmove",
            "a3carry", "a3zvbb", "a3vmvnr", "a3scalarmove", "a3maskcnt",
            "a3elemwalk", "a3stateful",
            "a3freeze", "a3freeze_start", "a3freeze_wb",
            "a3freeze_last", "a3freeze_done", "a3freezec", "a3vtrap")

A4_MODES = ("a4muls", "a4muld", "a4fmas", "a4fmad", "a4rms", "a4chains", "a4chaind")

# ---------------------------------------------------------------------------
# A5 vector FP FMUL/FMA differential modes (a5mule16/32/64, a5fmae32/64,
# a5wide16/32, a5rm, a5mask, a5chain).
#
# Opcode map (RVV 1.0): OP-V major 0x57, OPFVV funct3=001 (.vv),
# OPFVF funct3=101 (.vf), funct6 selects the FP operation and bit 25 is vm
# (1 = unmasked, 0 = masked by v0).  Vector FP has no static rm field: the
# rounding mode is dynamic frm, so a5rm sweeps it with fsrmi.  Signature
# layout matches A4 (16 bytes at 0x3000): word0/1 first result (little-endian
# 64-bit, zero-padded for e16/e32), word2 rotate/xor result hash, word3
# rotate/xor fflags hash (fflags read-and-cleared with csrrw after each op).
# ---------------------------------------------------------------------------

A5_OPC = {
    "vfadd": 0x00, "vfsub": 0x02, "vfrsub": 0x27,
    "vfmin": 0x04, "vfmax": 0x06,
    "vmfeq": 0x18, "vmfne": 0x1c, "vmflt": 0x1b, "vmfle": 0x19,
    "vmfgt": 0x1d, "vmfge": 0x1f,
    "vfdiv": 0x20, "vfrdiv": 0x21,
    "vfsgnj": 0x08, "vfsgnjn": 0x09, "vfsgnjx": 0x0a,
    "vfmul": 0x24,
    "vfmadd": 0x28, "vfnmadd": 0x29, "vfmsub": 0x2a, "vfnmsub": 0x2b,
    "vfmacc": 0x2c, "vfnmacc": 0x2d, "vfmsac": 0x2e, "vfnmsac": 0x2f,
    "vfwmul": 0x38,
    "vfwmacc": 0x3c, "vfwnmacc": 0x3d, "vfwmsac": 0x3e, "vfwnmsac": 0x3f,
    # 2e30 widening FP add/sub: .vv/.vf (narrow vs2) and .wv/.wf (wide vs2)
    "vfwadd": 0x30, "vfwsub": 0x32,
    "vfwaddw": 0x34, "vfwsubw": 0x36,
}
A5_ADD_OPS = ("vfmadd", "vfnmadd", "vfmsub", "vfnmsub")
A5_ACC_OPS = ("vfmacc", "vfnmacc", "vfmsac", "vfnmsac")
A5_FMA_OPS = A5_ADD_OPS + A5_ACC_OPS
A5_WFMA_OPS = ("vfwmacc", "vfwnmacc", "vfwmsac", "vfwnmsac")
A5_RESULT = 0x2600
A5_MASK_ADDR = 0x25c0


def flh(rd, rs1, imm):             return enc_i(0x07, rd, 1, rs1, imm)
def fsrmi(rd, imm):                return enc_i(0x73, rd, 5, imm & 0x1f, 0x002)
def lhu(rd, rs1, imm):             return enc_i(0x03, rd, 5, rs1, imm)
def lbu(rd, rs1, imm):             return enc_i(0x03, rd, 4, rs1, imm)


def vfp_vv(funct6, vd, vs2, vs1, vm=1):
    return (((funct6 & 0x3f) << 26) | ((vm & 1) << 25) |
            ((vs2 & 31) << 20) | ((vs1 & 31) << 15) | (1 << 12) |
            ((vd & 31) << 7) | 0x57)


def vfp_vf(funct6, vd, vs2, rs1, vm=1):
    return (((funct6 & 0x3f) << 26) | ((vm & 1) << 25) |
            ((vs2 & 31) << 20) | ((rs1 & 31) << 15) | (5 << 12) |
            ((vd & 31) << 7) | 0x57)


_A5_F16 = {
    "p0": 0x0000, "n0": 0x8000, "one": 0x3c00, "none": 0xbc00,
    "two": 0x4000, "half": 0x3800, "three": 0x4200, "nthree": 0xc200,
    "submin": 0x0001, "submax": 0x03ff, "minnorm": 0x0400,
    "maxnorm": 0x7bff, "nmaxnorm": 0xfbff, "inf": 0x7c00,
    "ninf": 0xfc00, "qnan": 0x7e00, "snan": 0x7c01,
    "p6": 0x4600, "n6": 0xc600,
}
_A5_F32 = {
    "p0": 0x00000000, "n0": 0x80000000, "one": 0x3f800000,
    "none": 0xbf800000, "two": 0x40000000, "half": 0x3f000000,
    "three": 0x40400000, "nthree": 0xc0400000, "p01": 0x3dcccccd,
    "p6": 0x40c00000, "n6": 0xc0c00000, "submin": 0x00000001,
    "submax": 0x007fffff, "minnorm": 0x00800000, "maxnorm": 0x7f7fffff,
    "nmaxnorm": 0xff7fffff, "inf": 0x7f800000, "ninf": 0xff800000,
    "qnan": 0x7fc00000, "qnan1": 0x7fc00123, "snan": 0x7f800001,
    "snan1": 0x7f800123, "big": 0x4b800000, "small": 0x33800000,
    "ovf_a": 0x7f7ffffe, "ovf_b": 0x3f800001, "onehalf": 0x3fc00000,
}
_A5_F64 = {
    "p0": 0x0000000000000000, "n0": 0x8000000000000000,
    "one": 0x3ff0000000000000, "none": 0xbff0000000000000,
    "two": 0x4000000000000000, "half": 0x3fe0000000000000,
    "three": 0x4008000000000000, "nthree": 0xc008000000000000,
    "p01": 0x3fb999999999999a, "p6": 0x4018000000000000,
    "n6": 0xc018000000000000, "submin": 0x0000000000000001,
    "submax": 0x000fffffffffffff, "minnorm": 0x0010000000000000,
    "maxnorm": 0x7fefffffffffffff, "nmaxnorm": 0xffefffffffffffff,
    "inf": 0x7ff0000000000000, "ninf": 0xfff0000000000000,
    "qnan": 0x7ff8000000000000, "qnan1": 0x7ff8000000000123,
    "snan": 0x7ff0000000000001, "snan1": 0x7ff0000000000123,
    "big": 0x4170000000000000, "small": 0x3e70000000000000,
    "ovf_a": 0x7feffffffffffffe, "ovf_b": 0x3ff0000000000001,
    "onehalf": 0x3ff8000000000000,
}


def _a5_words32(vals):
    vals = (list(vals) * 4)[:4]
    return [v & 0xffffffff for v in vals]


def _a5_words64(vals):
    vals = (list(vals) * 2)[:2]
    out = []
    for v in vals:
        out.append(v & 0xffffffff)
        out.append((v >> 32) & 0xffffffff)
    return out


def _a5_words16(vals):
    vals = (list(vals) * 8)[:8]
    out = []
    for i in range(0, 8, 2):
        out.append((vals[i] & 0xffff) | ((vals[i + 1] & 0xffff) << 16))
    return out


def _a5_table(p, entries, base=0x2400):
    emit = p.append
    li(p, a0, base)
    addr = {}
    for idx, (name, words) in enumerate(entries):
        assert len(words) == 4, (name, len(words))
        addr[name] = base + 16 * idx
        for k, w in enumerate(words):
            li(p, t0, w)
            emit(sw(t0, a0, 16 * idx + 4 * k))
    emit(FENCE_IORW)
    return addr


def _a5_init(p):
    emit = p.append
    _a3_prologue(p)
    li(p, t0, 16)
    emit(vsetvli(x0, t0, vt(0, 0)))      # VS-dirty smoke-test requirement
    li(p, a4, A5_RESULT)
    emit(addi(s0, x0, 0))
    emit(addi(s1, x0, 0))
    emit(sw(x0, a2, 4))


def _a5_setvl(p, avl, sew_l2, lmul=0):
    p.append(addi(t0, x0, avl))
    p.append(vsetvli(x0, t0, vt(sew_l2, lmul, ta=1, ma=1)))


def _a5_vle(p, width, vreg, addr):
    li(p, t1, addr)
    if width == 16:
        p.append(vle16(vreg, t1))
    elif width == 32:
        p.append(vle32_m(vreg, t1))
    elif width == 64:
        p.append(vle64(vreg, t1))
    else:
        raise ValueError(width)


def _a5_fload(p, width, freg, addr):
    li(p, t1, addr)
    if width == 16:
        p.append(flh(freg, t1, 0))
    elif width == 32:
        p.append(flw(freg, t1, 0))
    elif width == 64:
        p.append(fld(freg, t1, 0))
    else:
        raise ValueError(width)


def _a5_vse(p, width, vreg):
    if width == 16:
        p.append(vse16_m(vreg, a4))
    elif width == 32:
        p.append(vse32_m(vreg, a4))
    elif width == 64:
        p.append(vse64(vreg, a4))
    else:
        raise ValueError(width)


def _a5_hash(p, nbytes):
    emit = p.append
    off = 0
    while off + 8 <= nbytes:
        emit(ld(t1, a4, off))
        _a4_fold(p, s0, t1)
        off += 8
    if off < nbytes:
        if nbytes - off != 4:
            raise ValueError("a5 hash size %d not 4/8 aligned" % nbytes)
        emit(lwu(t1, a4, off))
        _a4_fold(p, s0, t1)


def _a5_capture(p, width):
    emit = p.append
    if width == 16:
        emit(lhu(t1, a4, 0))
        emit(sw(t1, a2, 0))
    elif width == 32:
        emit(lwu(t1, a4, 0))
        emit(sw(t1, a2, 0))
    else:
        emit(ld(t1, a4, 0))
        emit(sw(t1, a2, 0))
        emit(srli(t2, t1, 32))
        emit(sw(t2, a2, 4))


def _a5_flags(p):
    p.append(csrrw(t3, FFLAGS, x0))
    _a4_fold(p, s1, t3)


def _a5_emit_op(p, op, form, vd=8, vs2=10, vs1=12, vm=1, fsc=0):
    if form in ("vv", "wv"):
        p.append(vfp_vv(A5_OPC[op], vd, vs2, vs1, vm))
    elif form in ("vf", "wf"):
        p.append(vfp_vf(A5_OPC[op], vd, vs2, fsc, vm))
    else:
        raise ValueError("bad A5 form %s" % form)


def _a5_finish(p):
    emit = p.append
    emit(sw(s0, a2, 8))
    emit(sw(s1, a2, 12))
    emit(jal(x0, 0))


def _a5_row(p, width, sew_l2, op, form, vd_addr, vs2_addr, vs1_addr, vl,
            is_acc, first=False, vm=1, hash_bytes=None):
    _a5_setvl(p, vl, sew_l2)
    if is_acc:
        _a5_vle(p, width, 8, vd_addr)
    _a5_vle(p, width, 10, vs2_addr)
    if form == "vv":
        _a5_vle(p, width, 12, vs1_addr)
    else:
        _a5_fload(p, width, 0, vs1_addr)
    _a5_emit_op(p, op, form, vm=vm)
    _a5_vse(p, width, 8)
    if first:
        _a5_capture(p, width)
    if hash_bytes is None:
        hash_bytes = vl * (width // 8)
    _a5_hash(p, hash_bytes)
    _a5_flags(p)


def _a5_mule(width):
    vals = _A5_F16 if width == 16 else (_A5_F32 if width == 32 else _A5_F64)
    wrap = _a5_words16 if width == 16 else (
        _a5_words32 if width == 32 else _a5_words64)
    names = ["p0", "n0", "one", "none", "two", "half", "three", "nthree",
             "p01", "submin", "submax", "minnorm", "maxnorm", "nmaxnorm",
             "inf", "ninf", "qnan", "snan", "big", "small"]
    names = [n for n in names if n in vals]
    p = []
    addr = _a5_table(p, [(n, wrap([vals[n]])) for n in names])
    _a5_init(p)
    rows = [
        ("vv", "one", "half", 2), ("vf", "one", "two", 2),
        ("vv", "three", "p01", 2), ("vf", "maxnorm", "two", 2),
        ("vv", "minnorm", "half", 2), ("vf", "submin", "half", 1),
        ("vv", "p0", "inf", 2), ("vf", "qnan", "one", 2),
        ("vv", "minnorm", "maxnorm", 2), ("vf", "big", "small", 2),
        ("vv", "submax", "submax", 1), ("vf", "none", "minnorm", 2),
        ("vv", "ninf", "half", 2), ("vf", "snan", "one", 2),
        ("vv", "nmaxnorm", "half", 2), ("vf", "nthree", "two", 2),
        ("vv", "half", "half", 1), ("vf", "submin", "two", 2),
        ("vv", "maxnorm", "maxnorm", 2), ("vf", "inf", "p0", 2),
        ("vv", "one", "three", 2), ("vf", "p01", "three", 2),
        ("vv", "minnorm", "minnorm", 1), ("vf", "maxnorm", "p01", 2),
        ("vv", "none", "inf", 2), ("vf", "qnan", "half", 2),
        ("vv", "submax", "two", 2), ("vf", "three", "half", 2),
        ("vv", "small", "big", 2), ("vf", "minnorm", "half", 2),
    ]
    if width == 16:
        # skip p01/big/small rows that have no e16 table entry
        rows = [(f, a, b, vl) for (f, a, b, vl) in rows
                if a in addr and b in addr]
    sew_l2 = {16: 1, 32: 2, 64: 3}[width]
    first = True
    for i, (form, a, b, vl) in enumerate(rows):
        _a5_row(p, width, sew_l2, "vfmul", form, 0,
                addr[a], addr[b], vl, False, first=first)
        first = False
    _a5_finish(p)
    return p


def a5_mule16():
    """e16/m1 vfmul/vfmacc .vv/.vf rows (Zvfh)."""
    p = []
    vals = _A5_F16
    names = ["p0", "n0", "one", "none", "two", "half", "three", "nthree",
             "p6", "n6", "submin", "submax", "minnorm", "maxnorm",
             "nmaxnorm", "inf", "ninf", "qnan", "snan"]
    addr = _a5_table(p, [(n, _a5_words16([vals[n]])) for n in names])
    _a5_init(p)
    rows = [
        ("vfmul", "vv", None, "one", "half", 2),
        ("vfmul", "vf", None, "one", "two", 2),
        ("vfmacc", "vv", "one", "two", "three", 2),
        ("vfmacc", "vf", "n6", "two", "three", 2),
        ("vfmul", "vv", None, "three", "nthree", 4),
        ("vfmul", "vf", None, "maxnorm", "two", 2),
        ("vfmacc", "vv", "one", "minnorm", "half", 2),
        ("vfmacc", "vf", "half", "two", "half", 2),
        ("vfmul", "vv", None, "p0", "inf", 2),
        ("vfmul", "vf", None, "qnan", "one", 2),
        ("vfmacc", "vv", "one", "three", "half", 4),
        ("vfmacc", "vf", "none", "nthree", "two", 2),
        ("vfmul", "vv", None, "minnorm", "maxnorm", 2),
        ("vfmul", "vf", None, "snan", "one", 2),
        ("vfmacc", "vv", "n6", "half", "two", 2),
        ("vfmacc", "vf", "p6", "nthree", "two", 2),
        ("vfmul", "vv", None, "nmaxnorm", "half", 4),
        ("vfmul", "vf", None, "nthree", "two", 2),
        ("vfmacc", "vv", "p6", "nthree", "half", 2),
        ("vfmacc", "vf", "one", "half", "half", 2),
        ("vfmul", "vv", None, "submax", "submax", 2),
        ("vfmul", "vf", None, "submin", "two", 2),
        ("vfmacc", "vv", "n6", "one", "half", 4),
        ("vfmacc", "vf", "one", "nthree", "two", 2),
    ]
    first = True
    for op, form, vd_n, a_n, b_n, vl in rows:
        _a5_row(p, 16, 1, op, form,
                addr[vd_n] if vd_n else 0, addr[a_n], addr[b_n],
                vl, op == "vfmacc", first=first)
        first = False
    _a5_finish(p)
    return p


def a5_mule32():
    return _a5_mule(32)


def a5_mule64():
    return _a5_mule(64)


def a5_fma(width):
    vals = _A5_F32 if width == 32 else _A5_F64
    wrap = _a5_words32 if width == 32 else _a5_words64
    names = ["p0", "n0", "one", "none", "two", "half", "onehalf", "three",
             "nthree", "p6", "n6", "p01", "minnorm", "maxnorm", "nmaxnorm",
             "inf", "ninf", "qnan", "snan"]
    p = []
    addr = _a5_table(p, [(n, wrap([vals[n]])) for n in names])
    _a5_init(p)
    triples = [
        ("half", "two", "three"),
        ("n6", "two", "three"),
        ("nthree", "two", "p6"),
        ("one", "p0", "inf"),
        ("qnan", "one", "two"),
        ("one", "minnorm", "half"),
        ("maxnorm", "half", "half"),
        ("none", "ninf", "half"),
    ]
    nrows = 32 if width == 32 else 24
    sew_l2 = 2 if width == 32 else 3
    first = True
    for i in range(nrows):
        op = A5_FMA_OPS[i % 8]
        form = "vv" if (i % 16) < 8 else "vf"
        vd_n, a_n, b_n = triples[(i // 8 + i % 8) % len(triples)]
        _a5_row(p, width, sew_l2, op, form, addr[vd_n], addr[a_n],
                addr[b_n], 2, True, first=first)
        first = False
    _a5_finish(p)
    return p


def a5_fmae32():
    return a5_fma(32)


def a5_fmae64():
    return a5_fma(64)


def a5_wide(sew):
    """Widening vector FP: e16->e32 (sew=16) or e32->e64 (sew=32)."""
    if sew == 16:
        narrow_vals, dest_vals = _A5_F16, _A5_F32
        narrow_wrap, dest_wrap = _a5_words16, _a5_words32
        narrow_width, dest_width = 16, 32
        narrow_l2, dest_l2 = 1, 2
    else:
        narrow_vals, dest_vals = _A5_F32, _A5_F64
        narrow_wrap, dest_wrap = _a5_words32, _a5_words64
        narrow_width, dest_width = 32, 64
        narrow_l2, dest_l2 = 2, 3
    nnames = ["p0", "n0", "one", "none", "two", "half", "three", "nthree",
              "submin", "minnorm", "maxnorm", "nmaxnorm", "inf", "ninf",
              "qnan", "snan"]
    dnames = ["p0", "one", "half", "n6", "p6", "maxnorm", "minnorm"]
    p = []
    t = _a5_table(p, [(n, narrow_wrap([narrow_vals[n]])) for n in nnames],
                  base=0x2400)
    td = _a5_table(p, [("d_" + n, dest_wrap([dest_vals[n]])) for n in dnames],
                   base=0x2500)
    _a5_init(p)
    wpairs = [
        ("half", "two"), ("two", "three"), ("maxnorm", "two"),
        ("minnorm", "half"), ("p0", "inf"), ("qnan", "one"),
        ("snan", "one"), ("three", "nthree"), ("none", "half"),
        ("nmaxnorm", "half"),
    ]
    wops = ("vfwmul",) + A5_WFMA_OPS
    first = True
    for i in range(20):
        op = wops[i % 5]
        form = "vv" if (i // 5) % 2 == 0 else "vf"
        pair_idx = (i % 5) + (5 if (i // 5) % 2 else 0)
        a_n, b_n = wpairs[pair_idx]
        is_acc = op != "vfwmul"
        if pair_idx == 1 and op in ("vfwmacc", "vfwnmacc"):
            add_n = "n6"
        elif pair_idx == 1 and op in ("vfwmsac", "vfwnmsac"):
            add_n = "p6"
        else:
            add_n = dnames[(i * 2) % len(dnames)]
        vl = 1 if (i % 4 == 3) else 2
        # load narrow sources at narrow SEW
        _a5_setvl(p, vl, narrow_l2)
        _a5_vle(p, narrow_width, 10, t[a_n])
        if form == "vv":
            _a5_vle(p, narrow_width, 12, t[b_n])
        else:
            _a5_fload(p, narrow_width, 0, t[b_n])
        if is_acc:
            # wide vd addend loaded at destination SEW/width
            _a5_setvl(p, vl, dest_l2)
            _a5_vle(p, dest_width, 8, td["d_" + add_n])
        # execute widening at narrow SEW (destination is implicitly 2*SEW)
        _a5_setvl(p, vl, narrow_l2)
        _a5_emit_op(p, op, form)
        # store destination at its own wide SEW/EMUL=1 (first vl elements)
        _a5_setvl(p, vl, dest_l2)
        _a5_vse(p, dest_width, 8)
        if first:
            _a5_capture(p, dest_width)
            first = False
        _a5_hash(p, vl * (dest_width // 8))
        _a5_flags(p)
    _a5_finish(p)
    return p


def a5_wide16():
    return a5_wide(16)


def a5_wide32():
    return a5_wide(32)


def a5_add():
    """Vector FP ADD/SUB differential (2e26): vfadd/vfsub .vv/.vf and
    vfrsub.vf at e16/e32/e64, special values, masks and nonzero vstart.
    Signature layout follows the other A5 modes."""
    p = []
    _a5_init(p)
    first = True
    for width, sew_l2 in ((16, 1), (32, 2), (64, 3)):
        if width == 16:
            vals, wrap = _A5_F16, _a5_words16
        elif width == 32:
            vals, wrap = _A5_F32, _a5_words32
        else:
            vals, wrap = _A5_F64, _a5_words64
        names = [n for n in ("one", "three", "maxnorm", "inf", "ninf",
                             "qnan", "snan") if n in vals]
        addr = _a5_table(p, [(n, wrap([vals[n]])) for n in names])
        rows = [
            ("vfadd", "vv", "one", "three"),
            ("vfsub", "vv", "one", "three"),
            ("vfadd", "vv", "maxnorm", "maxnorm"),
            ("vfadd", "vv", "inf", "ninf"),
            ("vfadd", "vv", "qnan", "one"),
            ("vfadd", "vv", "snan", "one"),
            ("vfadd", "vf", "three", "one"),
            ("vfsub", "vf", "three", "one"),
            ("vfrsub", "vf", "three", "one"),
        ]
        for op, form, an, bn in rows:
            _a5_row(p, width, sew_l2, op, form, 0, addr[an], addr[bn],
                    2, False, first=first)
            first = False
    # One directed rounding row through fsrmi: overflow must clamp to
    # maxnorm under RTZ instead of becoming infinity.
    p.append(fsrmi(x0, 1))
    vals = _A5_F32
    addr = _a5_table(p, [(n, _a5_words32([vals[n]]))
                         for n in ("maxnorm", "one")])
    _a5_row(p, 32, 2, "vfadd", "vv", 0, addr["maxnorm"],
            addr["maxnorm"], 2, False, first=first)
    _a5_row(p, 32, 2, "vfadd", "vf", 0, addr["maxnorm"],
            addr["one"], 2, False, first=False)
    p.append(fsrmi(x0, 0))

    # Masked vfadd and nonzero-vstart vfsub with sentinel destination
    # prefill, proving masked-off/pre-vstart elements stay undisturbed.
    sent32 = [0xdeadbeef, 0xfeedface, 0xcafebabe, 0x13572468]
    sent_addr = _a5_table(p, [
        ("sent32", _a5_words32(sent32)),
        ("two32", _a5_words32([_A5_F32["two"]])),
        ("three32", _a5_words32([_A5_F32["three"]])),
    ], base=0x2400)
    mask_addr = 0x25d0
    emit = p.append
    li(p, a3, mask_addr)
    for off in (0, 4, 8, 12):
        emit(sw(x0, a3, off))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0, ta=1, ma=1)))
    emit(addi(t0, x0, 0x05))  # elements 0 and 2 active
    emit(sw(t0, a3, 0))
    emit(vle8(0, a3))
    for i, w in enumerate(sent32):
        li(p, t0, w)
        emit(sw(t0, a4, 4 * i))
    _a5_setvl(p, 4, 2)
    _a5_vle(p, 32, 8, sent_addr["sent32"])
    _a5_vle(p, 32, 10, sent_addr["two32"])
    _a5_vle(p, 32, 12, sent_addr["three32"])
    _a5_fload(p, 32, 0, sent_addr["three32"])
    _a5_emit_op(p, "vfadd", "vf", vm=0)
    _a5_vse(p, 32, 8)
    _a5_capture(p, 32)
    _a5_hash(p, 16)  # includes the untouched sentinel words
    _a5_flags(p)
    # vfsub.vv with vstart=2: elements 0..1 stay sentinel, 2..3 compute.
    for i, w in enumerate(sent32):
        li(p, t0, w)
        emit(sw(t0, a4, 4 * i))
    _a5_setvl(p, 4, 2)
    emit(addi(t0, x0, 2))
    emit(csrw(VSTART, t0))
    _a5_vle(p, 32, 8, sent_addr["sent32"])
    _a5_vle(p, 32, 10, sent_addr["sent32"])
    _a5_vle(p, 32, 12, sent_addr["two32"])
    _a5_emit_op(p, "vfsub", "vv")
    _a5_vse(p, 32, 8)
    _a5_hash(p, 16)
    _a5_flags(p)
    _a5_finish(p)
    return p


def a5_rm():
    """Fixed rounding-sensitive cases swept across frm 0..4 (rne/rtz/rdn/
    rup/rmm) via fsrmi; vector FP reads dynamic frm."""
    cases = {
        32: [
            ("vfmul", "vv", False, None, "ovf_a", "ovf_b"),
            ("vfmul", "vv", False, None, "minnorm", "maxnorm"),
            ("vfmadd", "vv", True, "onehalf", "nthree", "two"),
        ],
        64: [
            ("vfmul", "vv", False, None, "ovf_a", "ovf_b"),
            ("vfmul", "vv", False, None, "minnorm", "maxnorm"),
            ("vfmadd", "vv", True, "onehalf", "nthree", "two"),
        ],
    }
    p = []
    t32 = _a5_table(p, [("e32_" + n, _a5_words32([_A5_F32[n]]))
                        for n in ("ovf_a", "ovf_b", "maxnorm", "minnorm",
                                  "onehalf", "two", "nthree")], base=0x2400)
    t64 = _a5_table(p, [("e64_" + n, _a5_words64([_A5_F64[n]]))
                        for n in ("ovf_a", "ovf_b", "maxnorm", "minnorm",
                                  "onehalf", "two", "nthree")], base=0x2500)
    _a5_init(p)
    first = True
    for width, sew_l2, tab, pref in ((32, 2, t32, "e32_"),
                                     (64, 3, t64, "e64_")):
        for op, form, is_acc, vd_n, a_n, b_n in cases[width]:
            for rm in (0, 1, 2, 3, 4):
                p.append(fsrmi(x0, rm))
                _a5_row(p, width, sew_l2, op, form,
                        tab[pref + vd_n] if vd_n else 0,
                        tab[pref + a_n], tab[pref + b_n],
                        2, is_acc, first=first)
                first = False
    p.append(fsrmi(x0, 0))                 # restore RNE
    _a5_finish(p)
    return p


def a5_mask():
    """Masked (vm=0) vector FP rows with undisturbed sentinel verification,
    vl tail variations, and a sentinel-prefilled result window."""
    p = []
    sent32 = [0xdeadbeef, 0xfeedface, 0xcafebabe, 0x13572468]
    sent64 = [0xdeadbeefcafebabe, 0x0123456789abcdef]
    entries = [
        ("sent32", _a5_words32(sent32)),
        ("A32", _a5_words32([_A5_F32["two"]])),
        ("B32", _a5_words32([_A5_F32["three"]])),
        ("C32", _a5_words32([_A5_F32["p01"]])),
        ("sent64", _a5_words64(sent64)),
        ("A64", _a5_words64([_A5_F64["two"]])),
        ("B64", _a5_words64([_A5_F64["three"]])),
        ("C64", _a5_words64([_A5_F64["p01"]])),
    ]
    addr = _a5_table(p, entries)
    _a5_init(p)
    li(p, a3, A5_MASK_ADDR)
    emit = p.append
    for off in (0, 4, 8, 12):
        emit(sw(x0, a3, off))              # zero mask memory (16 bytes)
    # sentinel register preload for result-buffer prefill (e32 words first)
    for reg, w in zip((s2, s3, s4, s5), sent32):
        li(p, reg, w)
    rows = [
        (32, "vfmul", "vv", 2, 0x01, "A", "B"),
        (32, "vfmul", "vv", 3, 0x05, "A", "B"),
        (32, "vfmul", "vf", 2, 0x02, "B", "C"),   # active 3*0.1 -> NX
        (32, "vfmul", "vv", 4, 0x0a, "A", "B"),
        (32, "vfmacc", "vv", 1, 0x00, "A", "B"),
        (64, "vfmul", "vv", 2, 0x01, "A", "B"),
        (64, "vfmul", "vv", 2, 0x02, "A", "B"),
        (64, "vfmul", "vf", 1, 0x01, "B", "C"),   # active 3*0.1 -> NX
    ]
    first = True
    for idx, (width, op, form, vl, mask, asel, bsel) in enumerate(rows):
        if width == 64 and idx == 5:
            for reg, w in zip((s2, s3, s4, s5), _a5_words64(sent64)):
                li(p, reg, w)
        emit = p.append
        # prefill 16-byte result window with sentinel
        emit(sw(s2, a4, 0)); emit(sw(s3, a4, 4))
        emit(sw(s4, a4, 8)); emit(sw(s5, a4, 12))
        # stage mask byte/word and load v0 at e8/m1 vl=16 (whole 128-bit mask)
        emit(addi(t0, x0, 16))
        emit(vsetvli(x0, t0, vt(0, 0, ta=1, ma=1)))
        emit(addi(t0, x0, mask))
        emit(sw(t0, a3, 0))
        emit(vle8(0, a3))
        sew_l2 = {16: 1, 32: 2, 64: 3}[width]
        _a5_setvl(p, vl, sew_l2)
        sent_key = "sent32" if width == 32 else "sent64"
        suff = "32" if width == 32 else "64"
        a_key = asel + suff
        b_key = bsel + suff
        _a5_vle(p, width, 8, addr[sent_key])
        _a5_vle(p, width, 10, addr[a_key])
        if form == "vv":
            _a5_vle(p, width, 12, addr[b_key])
        else:
            _a5_fload(p, width, 0, addr[b_key])
        _a5_emit_op(p, op, form, vm=0)
        _a5_vse(p, width, 8)               # writes vl elements, tail keeps sentinel
        if first:
            _a5_capture(p, width)
            first = False
        _a5_hash(p, 16)                    # full sentinel-inclusive window
        _a5_flags(p)
    _a5_finish(p)
    return p


def a5_chain():
    """vd->vd dependency chains across consecutive vector instructions
    (accumulator forwarding stress), with single-op rows carrying
    per-instruction fflags and chain rows carrying accumulated-chain fflags."""
    cnames = ["one", "two", "three", "half", "p01", "nthree", "none",
              "onehalf"]
    p = []
    t32 = _a5_table(p, [(n, _a5_words32([_A5_F32[n]])) for n in cnames],
                    base=0x2400)
    t64 = _a5_table(p, [(n, _a5_words64([_A5_F64[n]])) for n in cnames],
                    base=0x2500)
    _a5_init(p)
    first = True
    # single-op rows with per-instruction fflags
    singles = [
        (32, "vfmacc", "vv", "one", "half", "two"),
        (32, "vfmadd", "vv", "three", "two", "half"),
        (32, "vfmul", "vv", None, "two", "three"),
        (64, "vfmacc", "vv", "one", "half", "two"),
        (64, "vfmadd", "vv", "three", "two", "half"),
        (64, "vfmul", "vv", None, "two", "three"),
    ]
    for width, op, form, vd_n, a_n, b_n in singles:
        tab = t32 if width == 32 else t64
        sew_l2 = 2 if width == 32 else 3
        is_acc = op != "vfmul"
        _a5_row(p, width, sew_l2, op, form,
                tab[vd_n] if vd_n else 0, tab[a_n], tab[b_n],
                2, is_acc, first=first)
        first = False
    # back-to-back chains of 6 consecutive vector instructions on v8
    chain_acc = [("vfmacc", 10, 12), ("vfnmacc", 11, 13),
                 ("vfmsac", 12, 14), ("vfnmsac", 13, 15),
                 ("vfmacc", 14, 10), ("vfmacc", 15, 11)]
    chain_add = [("vfmadd", 10, 12), ("vfnmadd", 11, 13),
                 ("vfmsub", 12, 14), ("vfnmsub", 13, 15),
                 ("vfmadd", 14, 10), ("vfnmsub", 15, 11)]
    chain_mix = [("vfmacc", 10, 12), ("vfmul", 11, 13),
                 ("vfmadd", 12, 14), ("vfnmacc", 13, 15),
                 ("vfmul", 14, 10), ("vfmsac", 15, 11)]
    chains = [(32, "acc", chain_acc), (32, "add", chain_add),
              (32, "mix", chain_mix), (64, "acc", chain_acc),
              (64, "add", chain_add), (64, "mix", chain_mix)]
    for ci, (width, tag, templ) in enumerate(chains):
        tab = t32 if width == 32 else t64
        sew_l2 = 2 if width == 32 else 3
        _a5_setvl(p, 2, sew_l2)
        vd_n = cnames[(ci + 1) % len(cnames)]
        _a5_vle(p, width, 8, tab[vd_n])
        for k in range(6):
            op_n = cnames[(ci * 3 + k) % len(cnames)]
            _a5_vle(p, width, 10 + k, tab[op_n])
        for op, r2, r1 in templ:
            _a5_emit_op(p, op, "vv", vd=8, vs2=r2, vs1=r1)
        _a5_vse(p, width, 8)
        if first:
            _a5_capture(p, width)
            first = False
        _a5_hash(p, 2 * (width // 8))
        _a5_flags(p)
    _a5_finish(p)
    return p



A5_UNARY_SEL = {"vfsqrt": 0, "vfrsqrt7": 4, "vfrec7": 5, "vfclass": 16}
A5_RED_OPC = {
    "vfredusum": 0x01, "vfredosum": 0x03,
    "vfredmax": 0x07, "vfredmin": 0x05,
    "vfwredusum": 0x31, "vfwredosum": 0x33,
}


def vfp_unary(sel, vd, vs2, vm=1):
    return (((0x13 & 0x3f) << 26) | ((vm & 1) << 25) |
            ((vs2 & 31) << 20) | ((sel & 31) << 15) | (1 << 12) |
            ((vd & 31) << 7) | 0x57)


def vfp_red(funct6, vd, vs2, vs1, vm=1):
    return (((funct6 & 0x3f) << 26) | ((vm & 1) << 25) |
            ((vs2 & 31) << 20) | ((vs1 & 31) << 15) | (1 << 12) |
            ((vd & 31) << 7) | 0x57)


def _a5_table_fast(p, entries, base=0x2400):
    emit = p.append
    li(p, a0, base)
    addr = {}
    for idx, (name, words) in enumerate(entries):
        assert len(words) == 4, (name, len(words))
        addr[name] = base + 16 * idx
        last = None
        for k, w in enumerate(words):
            w &= 0xffffffff
            if w != last:
                li(p, t0, w)
                last = w
            emit(sw(t0, a0, 16 * idx + 4 * k))
    emit(FENCE_IORW)
    return addr


def _a5_widths():
    return ((16, 1, _A5_F16, _a5_words16),
            (32, 2, _A5_F32, _a5_words32),
            (64, 3, _A5_F64, _a5_words64))


def _a5_special_names(width):
    sp = _A5_F16 if width == 16 else (_A5_F32 if width == 32 else _A5_F64)
    names = ["p0", "n0", "one", "none", "two", "three", "ntwo", "nthree",
             "submin", "nsubmin", "minnorm", "maxnorm", "nmaxnorm",
             "inf", "ninf", "qnan", "snan"]
    return sp, [n for n in names if n in sp]


def _a5_emit_unary(p, op, vd=8, vs2=10, vm=1):
    p.append(vfp_unary(A5_UNARY_SEL[op], vd, vs2, vm))


def _a5_unary_row(p, width, sew_l2, op, vs2_addr, vl, first,
                  rm=None, hash_bytes=None):
    if rm is not None:
        p.append(fsrmi(x0, rm))
    _a5_setvl(p, vl, sew_l2)
    _a5_vle(p, width, 10, vs2_addr)
    _a5_emit_unary(p, op)
    _a5_vse(p, width, 8)
    if first:
        _a5_capture(p, width)
    if hash_bytes is None:
        hash_bytes = vl * (width // 8)
    _a5_hash(p, hash_bytes)
    _a5_flags(p)


def _a5_cmp_row(p, width, sew_l2, op, form, vs2_addr, vs1_addr, vl, first,
                mask=None):
    if mask is not None:
        emit = p.append
        li(p, a3, A5_MASK_ADDR)
        for off in (0, 4, 8, 12):
            emit(sw(x0, a3, off))
        if mask:
            li(p, t0, mask); emit(sw(t0, a3, 0))
        emit(addi(t0, x0, 16))
        emit(vsetvli(x0, t0, vt(0, 0, ta=1, ma=1)))
        emit(vle8(0, a3))
    _a5_setvl(p, vl, sew_l2)
    _a5_vle(p, width, 10, vs2_addr)
    if form == "vv":
        _a5_vle(p, width, 12, vs1_addr)
    else:
        _a5_fload(p, width, 0, vs1_addr)
    _a5_emit_op(p, op, form, vm=1 if mask is None else 0)
    p.append(vsm(8, a4))
    p.append(lbu(t1, a4, 0))
    p.append(andi(t1, t1, (1 << vl) - 1))
    if first:
        p.append(sw(t1, a2, 0))
    _a4_fold(p, s0, t1)
    _a5_flags(p)


def a5_minmax():
    """vfmin/vfmax .vv/.vf across e16/e32/e64 with special values."""
    p = []
    _a5_init(p)
    first = True
    for width, sew_l2, vals, wrap in _a5_widths():
        sp, names = _a5_special_names(width)
        used = ["one", "two", "p0", "n0", "qnan", "snan",
                "submin", "minnorm", "inf", "ninf"]
        addr = _a5_table_fast(p, [(n, wrap([sp[n]])) for n in used])
        rows = [
            ("vfmin", "vv", "one", "two"),
            ("vfmin", "vv", "p0", "n0"),
            ("vfmin", "vv", "qnan", "one"),
            ("vfmin", "vv", "snan", "one"),
            ("vfmin", "vf", "submin", "minnorm"),
            ("vfmax", "vv", "two", "one"),
            ("vfmax", "vv", "n0", "p0"),
            ("vfmax", "vv", "qnan", "snan"),
            ("vfmax", "vv", "inf", "ninf"),
            ("vfmax", "vf", "snan", "one"),
        ]
        vl = 8 if width == 16 else (4 if width == 32 else 2)
        for op, form, a_n, b_n in rows:
            _a5_row(p, width, sew_l2, op, form, 0,
                    addr[a_n], addr[b_n], vl, False, first=first)
            first = False
    _a5_finish(p)
    return p


def a5_cmp():
    """FP compare legal forms .vv/.vf for eq/ne/lt/le and .vf for gt/ge,
    across SEWs with special values and per-instruction fflags."""
    p = []
    _a5_init(p)
    first = True
    forms = (("vmfeq", "vv"), ("vmfeq", "vf"),
             ("vmfne", "vv"), ("vmfne", "vf"),
             ("vmflt", "vv"), ("vmflt", "vf"),
             ("vmfle", "vv"), ("vmfle", "vf"),
             ("vmfgt", "vf"), ("vmfge", "vf"))
    pairs = [
        ("one", "two"), ("two", "one"), ("p0", "n0"), ("n0", "p0"),
        ("inf", "ninf"), ("qnan", "one"), ("snan", "two"),
        ("one", "qnan"), ("submin", "minnorm"), ("maxnorm", "inf"),
    ]
    for width, sew_l2, vals, wrap in _a5_widths():
        sp, names = _a5_special_names(width)
        used = ["one", "two", "p0", "n0", "inf", "ninf", "qnan", "snan",
                "submin", "minnorm", "maxnorm"]
        addr = _a5_table_fast(p, [(n, wrap([sp[n]])) for n in used])
        vl = 8 if width == 16 else (4 if width == 32 else 2)
        for fi, (op, form) in enumerate(forms):
            pi = (fi + (0 if width != 64 else 3)) % len(pairs)
            a_n, b_n = pairs[pi]
            _a5_cmp_row(p, width, sew_l2, op, form,
                        addr[a_n], addr[b_n], vl, first)
            first = False
            if width == 32 and fi < 4:
                a_n, b_n = pairs[(fi + 5) % len(pairs)]
                _a5_cmp_row(p, width, sew_l2, op, form,
                            addr[a_n], addr[b_n], vl, first)
                first = False
    _a5_finish(p)
    return p


def a5_unary():
    """vfsqrt/vfrec7/vfrsqrt7/vfclass across SEWs and rounding modes."""
    p = []
    _a5_init(p)
    first = True
    for width, sew_l2, vals, wrap in _a5_widths():
        sp, names = _a5_special_names(width)
        used = ["one", "two", "p0", "n0", "submin", "ninf", "qnan", "snan",
                "inf"]
        addr = _a5_table_fast(p, [(n, wrap([sp[n]])) for n in used])
        vl = 8 if width == 16 else (4 if width == 32 else 2)
        if width == 32:
            rows = ([("vfsqrt", n, None) for n in
                     ("one", "submin", "ninf", "qnan")] +
                    [("vfrsqrt7", n, None) for n in
                     ("one", "submin", "n0", "qnan")] +
                    [("vfclass", n, None) for n in
                     ("one", "p0", "n0", "qnan")] +
                    [("vfrec7", n, None) for n in
                     ("one", "qnan", "snan")] +
                    [("vfrec7", "submin", rm) for rm in range(5)])
        else:
            rows = ([("vfsqrt", "two", None), ("vfsqrt", "ninf", None)] +
                    [("vfrsqrt7", "one", None), ("vfrsqrt7", "submin", None)] +
                    [("vfclass", "one", None), ("vfclass", "qnan", None)] +
                    [("vfrec7", "submin", 1), ("vfrec7", "one", None)])
        for op, n, rm in rows:
            _a5_unary_row(p, width, sew_l2, op, addr[n], vl, first, rm=rm)
            first = False
        p.append(fsrmi(x0, 0))
    _a5_finish(p)
    return p


def a5_div():
    """vfdiv.vv/.vf and vfrdiv.vf across SEWs, special cases and frm sweep."""
    p = []
    _a5_init(p)
    first = True
    for width, sew_l2, vals, wrap in _a5_widths():
        sp, names = _a5_special_names(width)
        used = ["one", "two", "three", "p0", "n0", "minnorm", "submin",
                "maxnorm", "ninf", "qnan", "snan"]
        addr = _a5_table_fast(p, [(n, wrap([sp[n]])) for n in used])
        vl = 8 if width == 16 else (4 if width == 32 else 2)
        if width == 32:
            rows = ([("vfdiv", "vv", a, b) for a, b in
                     (("one", "two"), ("p0", "p0"), ("minnorm", "two"),
                      ("submin", "one"), ("ninf", "ninf"), ("snan", "one"))] +
                    [("vfdiv", "vf", a, b) for a, b in
                     (("one", "three"), ("one", "submin"), ("qnan", "one"))] +
                    [("vfrdiv", "vf", a, b) for a, b in
                     (("three", "one"), ("one", "two"), ("snan", "two"))])
            rms = (("vfdiv", "vv", "submin", "one"),
                   ("vfdiv", "vv", "minnorm", "submin"),
                   ("vfdiv", "vv", "maxnorm", "maxnorm"))
        else:
            rows = ([("vfdiv", "vv", a, b) for a, b in
                     (("one", "two"), ("p0", "p0"), ("submin", "one"))] +
                    [("vfdiv", "vf", a, b) for a, b in
                     (("one", "three"), ("qnan", "one"))] +
                    [("vfrdiv", "vf", a, b) for a, b in
                     (("three", "one"), ("snan", "two"))])
            rms = (("vfdiv", "vv", "submin", "one"),
                   ("vfdiv", "vv", "minnorm", "submin"))
        for op, form, a_n, b_n in rows:
            _a5_row(p, width, sew_l2, op, form, 0,
                    addr[a_n], addr[b_n], vl, False, first=first)
            first = False
        for rm in range(5 if width == 32 else 2):
            op, form, a_n, b_n = rms[rm % len(rms)]
            p.append(fsrmi(x0, rm))
            _a5_row(p, width, sew_l2, op, form, 0,
                    addr[a_n], addr[b_n], vl, False, first=first)
            first = False
        p.append(fsrmi(x0, 0))
    _a5_finish(p)
    return p


def _a5_v0_mask(p, mask):
    emit = p.append
    li(p, a3, A5_MASK_ADDR)
    for off in (0, 4, 8, 12):
        emit(sw(x0, a3, off))
    if mask:
        li(p, t0, mask)
        emit(sw(t0, a3, 0))
    emit(addi(t0, x0, 16))
    emit(vsetvli(x0, t0, vt(0, 0, ta=1, ma=1)))
    emit(vle8(0, a3))


def _a5_red_row(p, src_width, dest_width, sew_l2, vl_src, op,
                src_addr, seed_addr, sent_addr, first, mask=None,
                vl_zero=False):
    if mask is not None:
        _a5_v0_mask(p, mask)
    dest_l2 = {16: 1, 32: 2, 64: 3}[dest_width]
    vl_dest = 128 // dest_width
    _a5_setvl(p, vl_dest, dest_l2)
    _a5_vle(p, dest_width, 8, sent_addr)
    _a5_vle(p, dest_width, 9, seed_addr)
    if vl_zero:
        _a5_setvl(p, 0, sew_l2)
    else:
        _a5_setvl(p, vl_src, sew_l2)
        _a5_vle(p, src_width, 10, src_addr)
    p.append(vfp_red(A5_RED_OPC[op], 8, 10, 9,
                     1 if mask is None else 0))
    _a5_setvl(p, vl_dest, dest_l2)
    _a5_vse(p, dest_width, 8)
    if first:
        _a5_capture(p, dest_width)
    _a5_hash(p, 16)
    _a5_flags(p)


def a5_fred():
    """Non-widening FP reductions across SEWs with masks/flags/vl=0."""
    p = []
    _a5_init(p)
    first = True
    for width, sew_l2, vals, wrap in _a5_widths():
        sp, names = _a5_special_names(width)
        sent = [0xdeadbeef, 0xfeedface, 0xcafebabe, 0x13572468]
        entries = [
            ("m1", wrap([sp["one"], sp["two"], sp["three"], sp["none"]])),
            ("qz", wrap([sp["p0"], sp["n0"], sp["submin"], sp["inf"]])),
            ("na", wrap([sp["qnan"], sp["snan"], sp["one"], sp["two"]])),
            ("seed", wrap([sp["one"]])),
            ("seed_q", wrap([sp["qnan"]])),
            ("seed_s", wrap([sp["snan"]])),
            ("sent", sent),
        ]
        addr = _a5_table_fast(p, entries)
        vl_src = 8 if width == 16 else (4 if width == 32 else 2)
        rows = [
            ("vfredusum", "m1", "seed", None, False),
            ("vfredosum", "m1", "seed", None, False),
            ("vfredmax", "qz", "seed", None, False),
            ("vfredmin", "qz", "seed", None, False),
            ("vfredusum", "na", "seed", None, False),
            ("vfredosum", "na", "seed_s", None, False),
            ("vfredusum", "m1", "seed", 0x05, False),
            ("vfredusum", "na", "seed", 0x08, False),
            ("vfredusum", "m1", "seed", None, True),
        ]
        for op, sn, seedn, mask, vlz in rows:
            _a5_red_row(p, width, width, sew_l2, vl_src, op,
                        addr[sn], addr[seedn], addr["sent"], first,
                        mask=mask, vl_zero=vlz)
            first = False
    _a5_finish(p)
    return p


def a5_fwred():
    """Widening FP reductions vfwredusum/vfwredosum (e16->e32, e32->e64)."""
    p = []
    _a5_init(p)
    first = True
    for src_width, dest_width, sew_l2, src_vals, dest_vals, src_wrap, dest_wrap in (
            (16, 32, 1, _A5_F16, _A5_F32, _a5_words16, _a5_words32),
            (32, 64, 2, _A5_F32, _A5_F64, _a5_words32, _a5_words64)):
        sent = [0xdeadbeef, 0xfeedface, 0xcafebabe, 0x13572468]
        entries = [
            ("m1", src_wrap([src_vals["one"], src_vals["two"],
                             src_vals["three"], src_vals["submin"]])),
            ("sub", src_wrap([src_vals["submin"], src_vals["submin"]])),
            ("qnan", src_wrap([src_vals["qnan"]])),
            ("snan", src_wrap([src_vals["snan"]])),
            ("half", src_wrap([src_vals["half"], src_vals["two"]])),
            ("seed", dest_wrap([dest_vals["one"]])),
            ("seed_q", dest_wrap([dest_vals["qnan"]])),
            ("sent", sent),
        ]
        addr = _a5_table_fast(p, entries)
        vl_src = 8 if src_width == 16 else 4
        rows = [
            ("vfwredusum", "m1", "seed", None),
            ("vfwredosum", "m1", "seed", None),
            ("vfwredusum", "sub", "seed", None),
            ("vfwredosum", "half", "seed", None),
            ("vfwredusum", "qnan", "seed", None),
            ("vfwredosum", "snan", "seed", None),
            ("vfwredusum", "m1", "seed_q", None),
            ("vfwredusum", "m1", "seed", 0x05),
            ("vfwredosum", "m1", "seed", 0),
        ]
        for op, sn, seedn, mask in rows:
            _a5_red_row(p, src_width, dest_width, sew_l2, vl_src, op,
                        addr[sn], addr[seedn], addr["sent"], first,
                        mask=mask)
            first = False
        _a5_red_row(p, src_width, dest_width, sew_l2, vl_src, "vfwredusum",
                    addr["m1"], addr["seed"], addr["sent"], first, vl_zero=True)
        first = False
    _a5_finish(p)
    return p


def _a5_mask_row(p, width, sew_l2, vl, op, form, vs2_addr, vs1_addr,
                 sent_addr, first, mask=None, vstart=0, is_cmp=False,
                 hash_bytes=None):
    if mask is not None:
        _a5_v0_mask(p, mask)
    _a5_setvl(p, vl, sew_l2)
    _a5_vle(p, width, 8, sent_addr)
    _a5_vle(p, width, 10, vs2_addr)
    if is_cmp or form == "vv":
        _a5_vle(p, width, 12, vs1_addr)
    elif form == "vf":
        _a5_fload(p, width, 0, vs1_addr)
    if vstart:
        p.append(addi(t0, x0, vstart))
        p.append(csrw(VSTART, t0))
    if is_cmp:
        _a5_emit_op(p, op, form, vm=1 if mask is None else 0)
    elif op in A5_UNARY_SEL:
        _a5_emit_unary(p, op, vm=1 if mask is None else 0)
    else:
        _a5_emit_op(p, op, form, vm=1 if mask is None else 0)
    if vstart:
        p.append(csrw(VSTART, x0))
    if is_cmp:
        p.append(vsm(8, a4))
        p.append(lbu(t1, a4, 0))
        p.append(andi(t1, t1, (1 << vl) - 1))
        if first:
            p.append(sw(t1, a2, 0))
        _a4_fold(p, s0, t1)
    else:
        _a5_vse(p, width, 8)
        if first:
            _a5_capture(p, width)
        _a5_hash(p, 16 if hash_bytes is None else hash_bytes)
    _a5_flags(p)


def a5_fpmask():
    """Masked new FP element ops, compare mask preservation and vstart."""
    p = []
    _a5_init(p)
    first = True
    sp, names = _a5_special_names(32)
    w32 = _a5_words32
    addr = _a5_table_fast(p, [
        ("sent", [0xdeadbeef, 0xfeedface, 0xcafebabe, 0x13572468]),
        ("minA", w32([sp["one"], sp["qnan"], sp["two"], sp["snan"]])),
        ("minB", w32([sp["three"], sp["one"], sp["one"], sp["one"]])),
        ("divA", w32([sp["snan"], sp["one"], sp["qnan"], sp["three"]])),
        ("divB", w32([sp["one"], sp["two"], sp["one"], sp["one"]])),
        ("recA", w32([sp["snan"], sp["one"], sp["qnan"], sp["submin"]])),
        ("cmpA", w32([sp["one"], sp["qnan"], sp["two"], sp["snan"]])),
        ("cmpB", w32([sp["two"], sp["one"], sp["three"], sp["one"]])),
        ("vstA", w32([sp["one"], sp["two"], sp["three"], sp["none"]])),
        ("vstB", w32([sp["two"], sp["one"], sp["one"], sp["two"]])),
    ])
    rows = [
        # masked min: lanes 0,2 active; inactive lanes carry qNaN/sNaN
        ("vfmin", "vv", "minA", "minB", 0x05, 0, False),
        # masked div: lanes 1,3 active; inactive lanes carry sNaN/qNaN
        ("vfdiv", "vv", "divA", "divB", 0x0a, 0, False),
        # masked rec7: lanes 1,3 active; inactive sNaN must not flag
        ("vfrec7", "v", "recA", "recA", 0x0a, 0, False),
        # masked compare: old mask byte bits 1,3 preserved from sentinel
        ("vmflt", "vv", "cmpA", "cmpB", 0x05, 0, True),
        # unmasked vstart=2: elements 0,1 keep sentinel
        ("vfmin", "vv", "vstA", "vstB", None, 2, False),
    ]
    for op, form, an, bn, mask, vs, iscmp in rows:
        _a5_mask_row(p, 32, 2, 4, op, form, addr[an], addr[bn], addr["sent"],
                     first, mask=mask, vstart=vs, is_cmp=iscmp)
        first = False
    # e16 masked min (8 elements, 2 beats) and e64 masked div (2 elements)
    sp16 = _A5_F16; w16 = _a5_words16
    a16 = _a5_table_fast(p, [
        ("sent", [0xdeadbeef, 0xfeedface, 0xcafebabe, 0x13572468]),
        ("a", w16([sp16["one"], sp16["qnan"], sp16["two"], sp16["snan"],
                   sp16["three"], sp16["one"], sp16["two"], sp16["none"]])),
        ("b", w16([sp16["two"], sp16["one"], sp16["one"], sp16["two"],
                   sp16["one"], sp16["three"], sp16["three"], sp16["one"]])),
    ])
    _a5_mask_row(p, 16, 1, 8, "vfmin", "vv", a16["a"], a16["b"],
                 a16["sent"], first, mask=0x55)
    first = False
    sp64 = _A5_F64; w64 = _a5_words64
    a64 = _a5_table_fast(p, [
        ("sent", [0xdeadbeef, 0xfeedface, 0xcafebabe, 0x13572468]),
        ("a", w64([sp64["snan"], sp64["one"]])),
        ("b", w64([sp64["one"], sp64["two"]])),
    ])
    _a5_mask_row(p, 64, 3, 2, "vfdiv", "vv", a64["a"], a64["b"],
                 a64["sent"], first, mask=0x01)
    first = False
    _a5_finish(p)
    return p



# ---------------------------------------------------------------------------
# 2e28: vector FP sign injection and conversions (vfcvt/vfwcvt/vfncvt)
# ---------------------------------------------------------------------------
A5_CVT_SEL = {
    "vfcvt.xu.f.v": 0x00, "vfcvt.x.f.v": 0x01,
    "vfcvt.f.xu.v": 0x02, "vfcvt.f.x.v": 0x03,
    "vfcvt.rtz.xu.f.v": 0x06, "vfcvt.rtz.x.f.v": 0x07,
    "vfwcvt.xu.f.v": 0x08, "vfwcvt.x.f.v": 0x09,
    "vfwcvt.f.xu.v": 0x0a, "vfwcvt.f.x.v": 0x0b,
    "vfwcvt.f.f.v": 0x0c, "vfwcvt.rtz.xu.f.v": 0x0e,
    "vfwcvt.rtz.x.f.v": 0x0f,
    "vfncvt.xu.f.w": 0x10, "vfncvt.x.f.w": 0x11,
    "vfncvt.f.xu.w": 0x12, "vfncvt.f.x.w": 0x13,
    "vfncvt.f.f.w": 0x14, "vfncvt.rod.f.f.w": 0x15,
    "vfncvt.rtz.xu.f.w": 0x16, "vfncvt.rtz.x.f.w": 0x17,
}


def vfp_unary0(sel, vd, vs2, vm=1):
    return (((0x12 & 0x3f) << 26) | ((vm & 1) << 25) |
            ((vs2 & 31) << 20) | ((sel & 31) << 15) | (1 << 12) |
            ((vd & 31) << 7) | 0x57)


def _a5_sgnj_alias_row(p, width, sew_l2, f6, addr, first, hash_bytes=None):
    vl = 8 if width == 16 else (4 if width == 32 else 2)
    _a5_setvl(p, vl, sew_l2)
    _a5_vle(p, width, 10, addr)
    # vfneg.v / vfabs.v aliases have vs1 == vs2.
    p.append(vfp_vv(f6, 8, 10, 10, 1))
    _a5_vse(p, width, 8)
    if first:
        _a5_capture(p, width)
    if hash_bytes is None:
        hash_bytes = vl * (width // 8)
    _a5_hash(p, hash_bytes)
    _a5_flags(p)


def a5_sgnj():
    """vfsgnj/jn/jx .vv/.vf across SEWs, special values and aliases."""
    p = []
    _a5_init(p)
    first = True
    entries = [
        ("f16a", _a5_words16([0x0000, 0x8000, 0x3c00, 0xbc00,
                              0x0001, 0x8001, 0x7c00, 0x7e01])),
        ("f16b", _a5_words16([0x8000, 0x0000, 0xbc00, 0x3c00,
                              0x8001, 0x0001, 0xfc00, 0xfc01])),
        ("f32a", _a5_words32([0x00000000, 0x3f800000,
                              0x7fc00123, 0x7f800001])),
        ("f32b", _a5_words32([0x80000000, 0xbf800000,
                              0xff800000, 0x00000001])),
        ("f32c", _a5_words32([0x40000000, 0xc0400000,
                              0x7f800000, 0x7f7fffff])),
        ("f64a", _a5_words64([0x0000000000000000,
                              0x3ff0000000000000])),
        ("f64b", _a5_words64([0x8000000000000000,
                              0xbff0000000000000])),
        ("f64c", _a5_words64([0x7ff8000000000123,
                              0x7ff0000000000001])),
        ("f64d", _a5_words64([0x0000000000000001,
                              0x7ff0000000000000])),
    ]
    addrs = _a5_table_fast(p, entries)
    for width, sew_l2, vl, an, bn in (
            (16, 1, 8, "f16a", "f16b"),
            (32, 2, 4, "f32a", "f32b"),
            (64, 3, 2, "f64a", "f64b")):
        for op in ("vfsgnj", "vfsgnjn", "vfsgnjx"):
            _a5_row(p, width, sew_l2, op, "vv", 0,
                    addrs[an], addrs[bn], vl, False, first=first)
            first = False
            _a5_row(p, width, sew_l2, op, "vf", 0,
                    addrs[an], addrs[bn], vl, False, first=first)
            first = False
        # Additional vv row with other special payloads.
        _a5_row(p, width, sew_l2, "vfsgnj", "vv", 0,
                addrs["f32c" if width == 32 else
                       ("f64c" if width == 64 else "f16b")],
                addrs[bn], vl, False, first=False)
        # vf scalar with a second scalar pattern.
        _a5_row(p, width, sew_l2, "vfsgnjx", "vf", 0,
                addrs[an], addrs["f32c" if width == 32 else
                                   ("f64d" if width == 64 else "f16a")],
                vl, False, first=False)
        # alias encodings: vfneg = sgnjn(vs,vs), vfabs = sgnjx(vs,vs)
        _a5_sgnj_alias_row(p, width, sew_l2, 0x09, addrs[an], False)
        _a5_sgnj_alias_row(p, width, sew_l2, 0x0a, addrs[an], False)
    # masked row (e32): vd old loaded, only active lanes overwritten
    _a5_v0_mask(p, 0x5)
    _a5_row(p, 32, 2, "vfsgnj", "vv", addrs["f32c"],
            addrs["f32a"], addrs["f32b"], 4, True, vm=0)
    _a5_finish(p)
    return p


def _a5_cvt_row(p, instr_width, kind, op, src_width, dst_width,
                vl, src_addr, first, rm=None, mask=None, vd_addr=None,
                hash_bytes=None):
    """One vfcvt/vfwcvt/vfncvt row.

    instr_width is the vtype SEW during the conversion (16/32/64).
    kind is same/widen/narrow; source and destination widths follow it.
    """
    sel = A5_CVT_SEL[op]
    if rm is not None:
        p.append(fsrmi(x0, rm))
    src_l2 = {16: 1, 32: 2, 64: 3}[src_width]
    dst_l2 = {16: 1, 32: 2, 64: 3}[dst_width]
    instr_l2 = {16: 1, 32: 2, 64: 3}[instr_width]
    if mask is not None:
        # Load old vd at destination geometry so masked-off lanes are
        # deterministic in both qemu and RTL.
        if kind == "widen":
            _a5_setvl(p, vl, dst_l2, 1)   # dest EMUL = 2 (m2)
        else:
            _a5_setvl(p, vl, dst_l2, 0)   # dest EMUL = 1 (m1)
        _a5_vle(p, dst_width, 8, vd_addr)
        _a5_v0_mask(p, mask)
    if kind == "narrow":
        # source occupies an LMUL=2 group at the source width
        _a5_setvl(p, vl, src_l2, 1)
        _a5_vle(p, src_width, 10, src_addr)
        _a5_setvl(p, vl, instr_l2, 0)
    else:
        _a5_setvl(p, vl, instr_l2, 0)
        _a5_vle(p, src_width, 10, src_addr)
    p.append(vfp_unary0(sel, 8, 10, 1 if mask is None else 0))
    if kind == "widen":
        _a5_setvl(p, vl, dst_l2, 1)       # destination EMUL = 2 (m2)
    else:
        _a5_setvl(p, vl, dst_l2, 0)
    _a5_vse(p, dst_width, 8)
    if first:
        _a5_capture(p, dst_width)
    if hash_bytes is None:
        hash_bytes = vl * (dst_width // 8)
    _a5_hash(p, hash_bytes)
    _a5_flags(p)
    if rm is not None:
        p.append(fsrmi(x0, 0))


A5_CVT_DATA = {
    "fp16a": _a5_words16([0x0000, 0x8000, 0x3c00, 0xbc00,
                          0x3800, 0xb800, 0x0001, 0x7c00]),
    "fp16b": _a5_words16([0xfc00, 0x7e00, 0x7c01, 0x7bff,
                          0xfbff, 0x6400, 0xe400, 0x3e00]),
    "fp16c": _a5_words16([0x7bff, 0x6000, 0x6400, 0x6800,
                          0x3801, 0x3c01, 0x5c00, 0x5400]),
    "i16a": _a5_words16([0x0000, 0x0001, 0x7fff, 0x8000,
                         0xffff, 0x0080, 0xff80, 0x1234]),
    "i16b": _a5_words16([0x0002, 0x0003, 0x7ffe, 0x8001,
                         0xfffe, 0x00ff, 0xff01, 0x5555]),
    "fp32a": _a5_words32([0x00000000, 0x80000000,
                          0x3f800000, 0xbf800000]),
    "fp32b": _a5_words32([0x3f000000, 0xbf000000,
                          0x7fc00000, 0x7f800001]),
    "fp32c": _a5_words32([0x7f800000, 0xff800000,
                          0x4f000000, 0xcf000000]),
    "fp32d": _a5_words32([0x4f7fffff, 0xcf000001,
                          0x4effffff, 0x3fc00000]),
    "fp32e": _a5_words32([0x477fe000, 0x477ff000,
                          0x47800000, 0x33800000]),
    "fp32f": _a5_words32([0x33000000, 0x00000001,
                          0x7f800001, 0xffc00123]),
    "fp32g": _a5_words32([0x3f800001, 0x3f800003,
                          0xbf800001, 0xbf800003]),
    "i32a": _a5_words32([0x00000000, 0x00000001,
                         0x7fffffff, 0x80000000]),
    "i32b": _a5_words32([0xffffffff, 0x0000ffff,
                         0x7fffff00, 0x80000001]),
    "fp64a": _a5_words64([0x0000000000000000,
                          0x3ff0000000000000]),
    "fp64b": _a5_words64([0xbff0000000000000,
                          0x7ff8000000000000]),
    "fp64c": _a5_words64([0x7ff0000000000001,
                          0xfff0000000000000]),
    "fp64d": _a5_words64([0x41e0000000000000,
                          0xc1e0000000000000]),
    "fp64e": _a5_words64([0x43e0000000000000,
                          0xc3e0000000000000]),
    "fp64f": _a5_words64([0x47efffffe0000000,
                          0x3810000000000000]),
    "fp64g": _a5_words64([0x36a0000000000000,
                          0x3ff0000000000001]),
    "i64a": _a5_words64([0x0000000000000000,
                         0x7fffffffffffffff]),
    "i64b": _a5_words64([0x8000000000000000,
                         0xffffffffffffffff]),
    "i64c": _a5_words64([0x0000000000000001,
                         0x8000000000000001]),
}


def _a5_cvt_table(p, keys):
    return _a5_table_fast(p, [(k, A5_CVT_DATA[k]) for k in keys])


def a5_cvts():
    """Same-width vfcvt at e16/e32: rounding, tails and masks."""
    p = []
    _a5_init(p)
    p.append(fsrmi(x0, 0))
    first = True
    a = _a5_cvt_table(p, ["fp16a", "fp16b", "fp16c", "i16a", "i16b",
                          "fp32a", "fp32b", "fp32c", "fp32d", "fp32g",
                          "i32a", "i32b"])

    def row(iw, op, sw, vl, src, **kw):
        nonlocal first
        _a5_cvt_row(p, iw, "same", op, sw, sw, vl, a[src], first, **kw)
        first = False

    row(16, "vfcvt.f.x.v", 16, 8, "i16b")
    row(16, "vfcvt.x.f.v", 16, 8, "fp16a")
    row(16, "vfcvt.f.xu.v", 16, 4, "i16a")
    row(16, "vfcvt.xu.f.v", 16, 4, "fp16b")
    row(16, "vfcvt.x.f.v", 16, 4, "fp16b")
    row(16, "vfcvt.xu.f.v", 16, 4, "fp16a")
    row(16, "vfcvt.rtz.x.f.v", 16, 4, "fp16c")
    row(16, "vfcvt.rtz.xu.f.v", 16, 4, "fp16b")
    row(16, "vfcvt.x.f.v", 16, 6, "fp16c")
    row(16, "vfcvt.f.x.v", 16, 4, "i16a")
    row(16, "vfcvt.f.xu.v", 16, 4, "i16b")
    for rm in range(5):
        row(16, "vfcvt.f.x.v", 16, 4, "i16b", rm=rm)
    for rm in (1, 2, 4):
        row(16, "vfcvt.x.f.v", 16, 4, "fp16c", rm=rm)
    row(32, "vfcvt.f.x.v", 32, 4, "i32a")
    row(32, "vfcvt.x.f.v", 32, 4, "fp32a")
    row(32, "vfcvt.f.xu.v", 32, 2, "i32b")
    row(32, "vfcvt.xu.f.v", 32, 2, "fp32b")
    row(32, "vfcvt.x.f.v", 32, 2, "fp32b")
    row(32, "vfcvt.xu.f.v", 32, 2, "fp32a")
    row(32, "vfcvt.rtz.x.f.v", 32, 2, "fp32d")
    row(32, "vfcvt.rtz.xu.f.v", 32, 2, "fp32b")
    row(32, "vfcvt.x.f.v", 32, 2, "fp32c")
    row(32, "vfcvt.x.f.v", 32, 2, "fp32g")
    row(32, "vfcvt.f.x.v", 32, 2, "i32b")
    row(32, "vfcvt.f.xu.v", 32, 2, "i32a")
    for rm in range(5):
        row(32, "vfcvt.x.f.v", 32, 2, "fp32g", rm=rm)
    row(32, "vfcvt.x.f.v", 32, 3, "fp32a")
    row(32, "vfcvt.x.f.v", 32, 4, "fp32b", mask=0x1, vd_addr=a["fp32a"])
    row(16, "vfcvt.x.f.v", 16, 6, "fp16b", mask=0x5, vd_addr=a["fp16a"])
    _a5_finish(p)
    return p


def a5_cvts64():
    """Same-width vfcvt at e64 including signed/unsigned extremes."""
    p = []
    _a5_init(p)
    p.append(fsrmi(x0, 0))
    first = True
    a = _a5_cvt_table(p, ["fp64a", "fp64b", "fp64c", "fp64d", "fp64e",
                          "fp64f", "fp64g", "i64a", "i64b", "i64c"])

    def row(op, vl, src, **kw):
        nonlocal first
        _a5_cvt_row(p, 64, "same", op, 64, 64, vl, a[src], first, **kw)
        first = False

    row("vfcvt.f.x.v", 2, "i64b")
    row("vfcvt.f.xu.v", 2, "i64a")
    row("vfcvt.x.f.v", 2, "fp64a")
    row("vfcvt.xu.f.v", 2, "fp64c")
    row("vfcvt.x.f.v", 2, "fp64b")
    row("vfcvt.xu.f.v", 2, "fp64b")
    row("vfcvt.x.f.v", 2, "fp64d")
    row("vfcvt.x.f.v", 2, "fp64e")
    row("vfcvt.xu.f.v", 2, "fp64e")
    row("vfcvt.rtz.x.f.v", 2, "fp64d")
    row("vfcvt.rtz.xu.f.v", 2, "fp64b")
    row("vfcvt.x.f.v", 2, "fp64f")
    row("vfcvt.x.f.v", 2, "fp64g")
    row("vfcvt.f.x.v", 2, "i64b")
    row("vfcvt.f.xu.v", 2, "i64c")
    for rm in range(5):
        row("vfcvt.x.f.v", 1, "fp64g", rm=rm)
    for rm in (1, 4):
        row("vfcvt.f.x.v", 1, "i64b", rm=rm)
    row("vfcvt.f.x.v", 1, "i64c")
    row("vfcvt.x.f.v", 2, "fp64b", mask=0x1, vd_addr=a["fp64a"])
    _a5_finish(p)
    return p


def a5_cvtw():
    """Widening vfwcvt e16->e32 and e32->e64."""
    p = []
    _a5_init(p)
    p.append(fsrmi(x0, 0))
    first = True
    a = _a5_cvt_table(p, ["fp16a", "fp16b", "fp16c", "i16a", "i16b",
                          "fp32a", "fp32b", "fp32c", "fp32e", "i32a", "i32b"])

    def row(iw, op, sw, dw, vl, src, **kw):
        nonlocal first
        _a5_cvt_row(p, iw, "widen", op, sw, dw, vl, a[src], first, **kw)
        first = False

    # 16 -> 32
    row(16, "vfwcvt.f.f.v", 16, 32, 8, "fp16b")
    row(16, "vfwcvt.f.f.v", 16, 32, 4, "fp16c")
    row(16, "vfwcvt.x.f.v", 16, 32, 4, "fp16a")
    row(16, "vfwcvt.xu.f.v", 16, 32, 4, "fp16b")
    row(16, "vfwcvt.rtz.x.f.v", 16, 32, 4, "fp16a")
    row(16, "vfwcvt.rtz.xu.f.v", 16, 32, 4, "fp16b")
    row(16, "vfwcvt.f.x.v", 16, 32, 4, "i16a")
    row(16, "vfwcvt.f.xu.v", 16, 32, 4, "i16b")
    row(16, "vfwcvt.x.f.v", 16, 32, 4, "fp16c")
    for rm in range(5):
        row(16, "vfwcvt.f.x.v", 16, 32, 2, "i16b", rm=rm)
    row(16, "vfwcvt.f.f.v", 16, 32, 4, "fp16a",
        mask=0x5, vd_addr=a["fp32a"])
    row(16, "vfwcvt.x.f.v", 16, 32, 5, "fp16c")
    # 32 -> 64
    row(32, "vfwcvt.f.f.v", 32, 64, 4, "fp32a")
    row(32, "vfwcvt.f.f.v", 32, 64, 2, "fp32b")
    row(32, "vfwcvt.x.f.v", 32, 64, 2, "fp32a")
    row(32, "vfwcvt.xu.f.v", 32, 64, 2, "fp32b")
    row(32, "vfwcvt.rtz.x.f.v", 32, 64, 2, "fp32c")
    row(32, "vfwcvt.rtz.xu.f.v", 32, 64, 2, "fp32b")
    row(32, "vfwcvt.f.x.v", 32, 64, 2, "i32a")
    row(32, "vfwcvt.f.xu.v", 32, 64, 2, "i32b")
    row(32, "vfwcvt.x.f.v", 32, 64, 2, "fp32e")
    for rm in range(5):
        row(32, "vfwcvt.f.x.v", 32, 64, 2, "i32b", rm=rm)
    row(32, "vfwcvt.f.f.v", 32, 64, 2, "fp32a",
        mask=0x5, vd_addr=a["fp32a"])
    row(32, "vfwcvt.x.f.v", 32, 64, 3, "fp32e")
    _a5_finish(p)
    return p


def a5_cvtn():
    """Narrowing vfncvt e32->e16 and e64->e32 including ROD."""
    p = []
    _a5_init(p)
    p.append(fsrmi(x0, 0))
    first = True
    a = _a5_cvt_table(p, ["fp32a", "fp32b", "fp32c", "fp32d", "fp32e",
                          "fp32f", "fp32g", "i32a", "i32b",
                          "fp64a", "fp64b", "fp64c", "fp64d", "fp64e",
                          "fp64f", "fp64g", "i64a", "i64b", "i64c"])

    def row(iw, op, sw, dw, vl, src, **kw):
        nonlocal first
        _a5_cvt_row(p, iw, "narrow", op, sw, dw, vl, a[src], first, **kw)
        first = False

    # 32 -> 16
    row(16, "vfncvt.f.f.w", 32, 16, 8, "fp32b")
    row(16, "vfncvt.f.f.w", 32, 16, 4, "fp32a")
    row(16, "vfncvt.f.f.w", 32, 16, 4, "fp32e")
    row(16, "vfncvt.f.f.w", 32, 16, 4, "fp32g")
    row(16, "vfncvt.rod.f.f.w", 32, 16, 4, "fp32e")
    row(16, "vfncvt.rod.f.f.w", 32, 16, 4, "fp32f")
    row(16, "vfncvt.x.f.w", 32, 16, 4, "fp32a")
    row(16, "vfncvt.x.f.w", 32, 16, 4, "fp32d")
    row(16, "vfncvt.x.f.w", 32, 16, 4, "fp32b")
    row(16, "vfncvt.xu.f.w", 32, 16, 4, "fp32b")
    row(16, "vfncvt.rtz.x.f.w", 32, 16, 4, "fp32b")
    row(16, "vfncvt.rtz.xu.f.w", 32, 16, 4, "fp32c")
    row(16, "vfncvt.f.x.w", 32, 16, 4, "i32a")
    row(16, "vfncvt.f.xu.w", 32, 16, 4, "i32b")
    for rm in range(5):
        row(16, "vfncvt.f.f.w", 32, 16, 4, "fp32e", rm=rm)
    row(16, "vfncvt.rod.f.f.w", 32, 16, 4, "fp32f", rm=3)
    row(16, "vfncvt.f.f.w", 32, 16, 6, "fp32g")
    row(16, "vfncvt.f.f.w", 32, 16, 6, "fp32a",
        mask=0x5, vd_addr=a["fp32a"])
    # 64 -> 32
    row(32, "vfncvt.f.f.w", 64, 32, 4, "fp64a")
    row(32, "vfncvt.f.f.w", 64, 32, 2, "fp64b")
    row(32, "vfncvt.f.f.w", 64, 32, 2, "fp64f")
    row(32, "vfncvt.rod.f.f.w", 64, 32, 2, "fp64f")
    row(32, "vfncvt.rod.f.f.w", 64, 32, 2, "fp64g")
    row(32, "vfncvt.x.f.w", 64, 32, 2, "fp64a")
    row(32, "vfncvt.x.f.w", 64, 32, 2, "fp64d")
    row(32, "vfncvt.x.f.w", 64, 32, 2, "fp64e")
    row(32, "vfncvt.xu.f.w", 64, 32, 2, "fp64b")
    row(32, "vfncvt.rtz.x.f.w", 64, 32, 2, "fp64b")
    row(32, "vfncvt.rtz.xu.f.w", 64, 32, 2, "fp64c")
    row(32, "vfncvt.f.x.w", 64, 32, 2, "i64a")
    row(32, "vfncvt.f.xu.w", 64, 32, 2, "i64b")
    row(32, "vfncvt.f.x.w", 64, 32, 2, "i64c")
    row(32, "vfncvt.f.f.w", 64, 32, 3, "fp64f")
    row(32, "vfncvt.f.f.w", 64, 32, 4, "fp64a",
        mask=0x5, vd_addr=a["fp32a"])
    _a5_finish(p)
    return p



# ---------------------------------------------------------------------------
# 2e30: widening FP add/sub (vfwadd/vfwsub .vv/.vf/.wv/.wf)
# ---------------------------------------------------------------------------
def _a5_wpack(elems, width):
    """Pack element bit patterns LSB-first into eight 32-bit words."""
    bits = 0
    sh = 0
    for v in elems:
        bits |= (v & ((1 << width) - 1)) << sh
        sh += width
    assert sh <= 256, sh
    return [(bits >> (32 * i)) & 0xffffffff for i in range(8)]


def _a5_wtab(p, entries, base):
    """Write named 32-byte table entries with 32-byte stride."""
    emit = p.append
    li(p, a0, base)
    addr = {}
    for idx, (name, words) in enumerate(entries):
        assert len(words) == 8, (name, len(words))
        addr[name] = base + 32 * idx
        last = None
        for k, w in enumerate(words):
            w &= 0xffffffff
            if w != last:
                li(p, t0, w)
                last = w
            emit(sw(t0, a0, 32 * idx + 4 * k))
    emit(FENCE_IORW)
    return addr


def _a5_wrow(p, sew, op, form, vs2_addr, vs1_addr, vl, first,
             rm=None, mask=None, vstart=0, sent_addr=None,
             scalar_raw=None, hash_bytes=None):
    """One widening FP add/sub row.  Narrow SEW=16/32; wide destination
    EEW=2*SEW with EMUL=2.  Stores and hashes the whole 32-byte destination
    group so undisturbed tail/mask/vstart lanes are compared too."""
    wide = 2 * sew
    sew_l2 = {16: 1, 32: 2}[sew]
    wide_l2 = {16: 2, 32: 3}[sew]
    vlmax = 128 // sew
    vm = 1 if mask is None else 0
    if rm is not None:
        p.append(fsrmi(x0, rm))
    if sent_addr is not None:
        _a5_setvl(p, vlmax, wide_l2, 1)
        _a5_vle(p, wide, 8, sent_addr)
    if mask is not None:
        _a5_v0_mask(p, mask)
    if form in ("wv", "wf"):
        _a5_setvl(p, vlmax, wide_l2, 1)
        _a5_vle(p, wide, 10, vs2_addr)
    else:
        _a5_setvl(p, vlmax, sew_l2, 0)
        _a5_vle(p, sew, 10, vs2_addr)
    if form in ("vv", "wv"):
        _a5_setvl(p, vlmax, sew_l2, 0)
        _a5_vle(p, sew, 12, vs1_addr)
    else:
        if scalar_raw is not None:
            li(p, t0, scalar_raw)
            p.append(fmv_d_x(0, t0))
        else:
            _a5_fload(p, sew, 0, vs1_addr)
    if vstart:
        li(p, t0, vstart)
        p.append(csrw(VSTART, t0))
    _a5_setvl(p, vl, sew_l2, 0)
    _a5_emit_op(p, op, form, vm=vm)
    _a5_setvl(p, vlmax, wide_l2, 1)
    _a5_vse(p, wide, 8)
    if first:
        _a5_capture(p, wide)
    if hash_bytes is None:
        hash_bytes = vlmax * (wide // 8)
    _a5_hash(p, hash_bytes)
    _a5_flags(p)
    if rm is not None:
        p.append(fsrmi(x0, 0))


def _a5_wadd_entries(sew):
    """Element vectors for one widening width pair (narrow at sew, wide at
    2*sew), packed into 32-byte records."""
    sent = ("sent", [0xdeadbeef, 0xfeedface, 0xcafebabe, 0x13572468,
                     0xdeadc0de, 0x8badf00d, 0xfacefeed, 0x0badc0de])
    if sew == 16:
        n, w = _A5_F16, _A5_F32
        nent = [
            ("n0", [n["p0"], n["one"], n["maxnorm"], n["submin"],
                    n["qnan"], n["snan"], n["inf"], n["ninf"]]),
            ("n1", [n["three"], n["two"], n["half"], n["nthree"],
                    n["nmaxnorm"], n["submax"], n["minnorm"], n["n0"]]),
            ("n2", [n["one"]] * 8),
            ("n3", [n["submin"]] * 8),
            ("ns", [n["snan"], n["qnan"], n["p6"], n["n6"],
                    n["one"], n["three"], n["two"], n["half"]]),
            ("nq", [n["qnan"], n["one"], n["two"], n["three"],
                    n["nthree"], n["half"], n["submin"], n["maxnorm"]]),
            ("z0", [n["p0"], n["n0"], n["p0"], n["n0"],
                    n["one"], n["none"], n["three"], n["nthree"]]),
            ("z1", [n["p0"], n["p0"], n["n0"], n["n0"],
                    n["one"], n["none"], n["nthree"], n["three"]]),
        ]
        went = [
            ("w0", [w["p0"], w["n0"], w["one"], w["none"],
                    w["qnan"], w["snan"], w["inf"], w["ninf"]]),
            ("w1", [w["maxnorm"], w["nmaxnorm"], w["minnorm"], w["submin"],
                    w["submax"], w["two"], w["three"], w["half"]]),
            ("w2", [w["big"], w["small"], w["ovf_a"], w["onehalf"],
                    w["p6"], w["n6"], w["p01"], w["qnan1"]]),
            ("w3", [w["minnorm"], w["two"], w["one"], w["n0"],
                    w["p0"], w["none"], w["three"], w["nthree"]]),
        ]
        data = {k: _a5_wpack(v, 16) for k, v in nent}
        data.update({k: _a5_wpack(v, 32) for k, v in went})
        return data, sent

    n, w = _A5_F32, _A5_F64
    nent = [
        ("m0", [n["p0"], n["one"], n["maxnorm"], n["submin"]]),
        ("m1", [n["qnan"], n["snan"], n["inf"], n["ninf"]]),
        ("m2", [n["n0"], n["none"], n["three"], n["two"]]),
        ("m3", [n["one"]] * 4),
        ("mt", [0x25000000] * 4),     # 2^-53, half an f64 ulp at 1.0
        ("ms", [n["snan"], n["qnan"], n["three"], n["submin"]]),
        ("mq", [n["qnan"], n["two"], n["three"], n["half"]]),
        ("mz0", [n["p0"], n["n0"], n["one"], n["none"]]),
        ("mz1", [n["p0"], n["p0"], n["none"], n["one"]]),
    ]
    went = [
        ("d0", [w["p0"], w["one"], w["qnan"], w["snan"]]),
        ("d1", [w["maxnorm"], w["nmaxnorm"], w["minnorm"], w["submin"]]),
        ("d2", [w["inf"], w["ninf"], w["two"], w["three"]]),
        ("d3", [w["submax"], w["big"], w["small"], w["onehalf"]]),
        ("d4", [w["minnorm"], w["two"], w["three"], w["nthree"]]),
    ]
    data = {k: _a5_wpack(v, 32) for k, v in nent}
    data.update({k: _a5_wpack(v, 64) for k, v in went})
    return data, sent


def _a5_wadd(sew, part):
    """One of the four widening FP add/sub differential modes:
      a5wadd16/a5wadd32   all eight instructions, special values, signed zero
      a5wadd16r/a5wadd32r rounding sweep, masks, tails, vstart, misbox
    Each mode stays within the 0x1000..0x2400 text window shared with the
    full-core testbench memory map."""
    p = []
    _a5_init(p)
    first = True
    data, (sent_name, sent_words) = _a5_wadd_entries(sew)
    if part == "base":
        if sew == 16:
            used = ["n0", "n1", "n2", "n3", "ns", "nq", "z0", "z1",
                    "w0", "w1", "w2"]
        else:
            used = ["m0", "m1", "m2", "m3", "mt", "ms", "mq", "mz0", "mz1",
                    "d0", "d1", "d2", "d3", "d4"]
    else:
        if sew == 16:
            used = ["n0", "n1", "n2", "n3", "w1"]
        else:
            used = ["m0", "m1", "m2", "m3", "mt", "d0", "d1"]
    entries = [(k, data[k]) for k in used]
    if part != "base":
        entries.append((sent_name, sent_words))
    base = 0x2800 if sew == 16 else 0x2a00
    addr = _a5_wtab(p, entries, base)

    def row(op, form, a2, a1, vl=None, **kw):
        nonlocal first
        if vl is None:
            vl = 128 // sew
        va1 = addr[a1] if isinstance(a1, str) else 0
        _a5_wrow(p, sew, op, form, addr[a2], va1, vl, first, **kw)
        first = False

    if part == "base" and sew == 16:
        # all eight instructions at full VLMAX
        row("vfwadd", "vv", "n0", "n1")
        row("vfwadd", "vf", "n0", "n1")
        row("vfwsub", "vv", "n0", "n1")
        row("vfwsub", "vf", "n0", "n3")
        row("vfwaddw", "wv", "w0", "n1")
        row("vfwaddw", "wf", "w0", "n2")
        row("vfwsubw", "wv", "w1", "n0")
        row("vfwsubw", "wf", "w1", "n2")
        # special values, NaN/Inf, wide-only data
        row("vfwadd", "vv", "ns", "nq")
        row("vfwsub", "vv", "nq", "ns")
        row("vfwadd", "vf", "n0", "ns")
        row("vfwsub", "vf", "ns", "nq")
        row("vfwsubw", "wv", "w2", "n3")
        row("vfwaddw", "wf", "w2", "n2")
        # signed zero behavior
        row("vfwadd", "vv", "z0", "z0")
        row("vfwadd", "vv", "z0", "z1")
        row("vfwsub", "vv", "z0", "z1")
        row("vfwadd", "vv", "z0", "z1", rm=2)
        row("vfwsub", "vv", "z0", "z1", rm=3)
    elif part == "base" and sew == 32:
        row("vfwadd", "vv", "m0", "m1")
        row("vfwadd", "vf", "m0", "m1")
        row("vfwsub", "vv", "m0", "m1")
        row("vfwsub", "vf", "m0", "mt")
        row("vfwaddw", "wv", "d0", "m1")
        row("vfwaddw", "wf", "d0", "m2")
        row("vfwsubw", "wv", "d1", "m0")
        row("vfwsubw", "wf", "d1", "m3")
        row("vfwadd", "vv", "ms", "mq")
        row("vfwsub", "vv", "mq", "ms")
        row("vfwadd", "vf", "m0", "ms")
        row("vfwsub", "vf", "ms", "mq")
        row("vfwsubw", "wv", "d3", "mt")
        row("vfwaddw", "wf", "d4", "m2")
        row("vfwadd", "vv", "mz0", "mz1")
        row("vfwsub", "vv", "mz0", "mz1")
        row("vfwadd", "vv", "mz0", "mz1", rm=2)
    elif part == "r" and sew == 16:
        for rm in range(5):
            row("vfwadd", "vv", "n2", "n3", rm=rm)
            row("vfwsub", "vv", "n2", "n3", rm=rm)
            row("vfwadd", "vf", "n2", "n3", rm=rm)
        row("vfwadd", "vv", "n0", "n1", mask=0x55,
            sent_addr=addr["sent"])
        row("vfwsubw", "wf", "w1", "n1", mask=0x5a,
            sent_addr=addr["sent"])
        row("vfwadd", "vv", "n0", "n1", vl=5, sent_addr=addr["sent"])
        row("vfwsubw", "wv", "w1", "n0", vl=3, sent_addr=addr["sent"])
        row("vfwsub", "vv", "n0", "n1", vstart=2,
            sent_addr=addr["sent"])
        row("vfwadd", "vf", "n0", None, scalar_raw=0x3c00)
    else:   # part == "r", sew == 32
        for rm in range(5):
            row("vfwadd", "vv", "m3", "mt", rm=rm)
            row("vfwsub", "vv", "m3", "mt", rm=rm)
            row("vfwsubw", "wf", "d0", "mt", rm=rm)
        row("vfwaddw", "wv", "d0", "m1", mask=0x5,
            sent_addr=addr["sent"])
        row("vfwsub", "vv", "m0", "m1", mask=0xa,
            sent_addr=addr["sent"])
        row("vfwadd", "vf", "m0", "m1", vl=3, sent_addr=addr["sent"])
        row("vfwsubw", "wf", "d1", "m2", vl=1, sent_addr=addr["sent"])
        row("vfwaddw", "wv", "d0", "m1", vstart=1,
            sent_addr=addr["sent"])
        row("vfwsubw", "wf", "d0", None, scalar_raw=0x3f800000)

    _a5_finish(p)
    return p


def a5_wadd16():
    return _a5_wadd(16, "base")


def a5_wadd16r():
    return _a5_wadd(16, "r")


def a5_wadd32():
    return _a5_wadd(32, "base")


def a5_wadd32r():
    return _a5_wadd(32, "r")


def a5_vector_fp(mode):
    return {
        "a5mule16": a5_mule16,
        "a5mule32": a5_mule32,
        "a5mule64": a5_mule64,
        "a5fmae32": a5_fmae32,
        "a5fmae64": a5_fmae64,
        "a5wide16": a5_wide16,
        "a5wide32": a5_wide32,
        "a5rm": a5_rm,
        "a5mask": a5_mask,
        "a5add": a5_add,
        "a5chain": a5_chain,
        "a5minmax": a5_minmax,
        "a5cmp": a5_cmp,
        "a5unary": a5_unary,
        "a5div": a5_div,
        "a5fred": a5_fred,
        "a5fwred": a5_fwred,
        "a5fpmask": a5_fpmask,
        "a5sgnj": a5_sgnj,
        "a5cvts": a5_cvts,
        "a5cvts64": a5_cvts64,
        "a5cvtw": a5_cvtw,
        "a5cvtn": a5_cvtn,
        "a5wadd16": a5_wadd16,
        "a5wadd16r": a5_wadd16r,
        "a5wadd32": a5_wadd32,
        "a5wadd32r": a5_wadd32r,
    }[mode]()


A5_MODES = ("a5mule16", "a5mule32", "a5mule64", "a5fmae32", "a5fmae64",
            "a5wide16", "a5wide32", "a5rm", "a5mask", "a5chain", "a5add",
            "a5minmax", "a5cmp", "a5unary", "a5div", "a5fred", "a5fwred",
            "a5fpmask", "a5sgnj", "a5cvts", "a5cvts64", "a5cvtw", "a5cvtn",
            "a5wadd16", "a5wadd16r", "a5wadd32", "a5wadd32r")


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
elif mode == "capgate":
    words = capgate()
elif mode in A3_MODES:
    words = {
        "a3vwadd": a3_vwadd, "a3vwaddw": a3_vwaddw,
        "a3vwaddx": a3_vwaddx, "a3vwaddwx": a3_vwaddwx,
        "a3vwsll": a3_vwsll, "a3ext": a3_ext, "a3ext8": a3_ext8,
        "a3narrow": a3_narrow, "a3narrowx": a3_narrowx,
        "a3narrowni": a3_narrowni, "a3frac": a3_frac,
        "a3vsmul": a3_vsmul, "a3vsmulx": a3_vsmulx,
        "a3wmul": a3_wmul, "a3wmulx": a3_wmulx,
        "a3wmacc": a3_wmacc, "a3wmaccx": a3_wmaccx,
        "a3ctx": a3_ctx, "a3interleave": a3_interleave,
        "a3maxgrp": a3_maxgrp, "a3lmul8": a3_lmul8,
        "a3vsmul64": a3_vsmul64, "a3irq": a3_irq, "a3flush": a3_flush,
        "a3fpwloop": a3_fpwloop, "a3fpwirq": a3fpwirq,
        "a3fpwctx": a3fpwctx,
        "a3masklog": a3_masklog, "a3merge": a3_merge, "a3move": a3_move,
        "a3fpmove": a3_fpmove,
        "a3carry": a3_carry, "a3zvbb": a3_zvbb, "a3vmvnr": a3_vmvnr,
        "a3scalarmove": a3_scalarmove, "a3maskcnt": a3_maskcnt,
        "a3elemwalk": a3_elemwalk, "a3stateful": a3_stateful,
        "a3freeze": lambda: a3_retire(1),
        "a3freeze_start": lambda: a3_retire(2),
        "a3freeze_wb": lambda: a3_retire(3),
        "a3freeze_last": lambda: a3_retire(4),
        "a3freeze_done": lambda: a3_retire(5),
        "a3freezec": lambda: a3_retire_compressed(1),
        "a3vtrap": a3_vtrap,
    }[mode]()
elif mode in A4_MODES:
    words = a4_scalar_fp(mode)
elif mode in A5_MODES:
    words = a5_vector_fp(mode)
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
