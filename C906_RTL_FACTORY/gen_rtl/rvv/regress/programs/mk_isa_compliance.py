#!/usr/bin/env python3
"""Independent RVV behaviour-compliance program generator.

This battery is deliberately separate from the ISA manifest under rvv/isa/:
the manifest proves encoding/execution-table agreement, while these programs
run real vector instructions on the core and compare the observed 16-byte
signature against qemu-riscv64 (or qemu-system-riscv64 for M-mode trap rows).

Word format matches mk_fpseq.py: one 32-bit instruction per line, four little
endian bytes per word (so the RTL byte-lane loader and the qemu ELF builder can
consume the same .pat file).

Coverage modes (see MODES):
  isa_int_e{8,16,32,64}      integer ops across all four SEWs
  isa_fp_e{16,32,64}         vfmul/vfadd/vfsub/vfcvt.x.f/vfcvt.f.x/reductions
  isa_lmul{1,2,4,8}          LMUL=1/2/4/8 with matching register groups
  isa_emul_widen/narrow      EMUL != LMUL (widening / narrowing)
  isa_overlap_vd_vs1/vs2     destination group overlaps a source group
  isa_mask_masked/unmasked   same op with vm=0 and vm=1
  isa_tail_e8/e32            non-multiple vl, undisturbed tail retention
  isa_vstart_mid/gevl        vstart=2 skip and vstart>=vl no-op
  isa_fp_rm/fp_flags         rounding-mode difference and fflags path
  isa_trap_illegal_funct6    reserved OPIVV funct6, mcause=2, state intact
  isa_trap_fp_e8             FP op at unsupported SEW=8, mcause=2, state intact
  isa_trap_vec_csr_vsoff     vector CSR access with mstatus.VS=Off, mcause=2
  isa_trap_vec_csr_ro        write to read-only vlenb, mcause=2

usage: mk_isa_compliance.py <out.pat> <mode>
"""
import io
import sys

# ---------------------------------------------------------------------------
# Scalar encoders (same field layout as mk_fpseq.py)
# ---------------------------------------------------------------------------

def enc_i(op, rd, f3, rs1, imm):
    return ((imm & 0xfff) << 20) | ((rs1 & 31) << 15) | ((f3 & 7) << 12) | ((rd & 31) << 7) | op

def enc_u(op, rd, imm20):
    return ((imm20 & 0xfffff) << 12) | ((rd & 31) << 7) | op

def addi(rd, rs1, imm):  return enc_i(0x13, rd, 0, rs1, imm)
def andi(rd, rs1, imm):  return enc_i(0x13, rd, 7, rs1, imm)
def ori(rd, rs1, imm):   return enc_i(0x13, rd, 6, rs1, imm)
def slli(rd, rs1, sh):   return enc_i(0x13, rd, 1, rs1, sh & 0x3f)
def srli(rd, rs1, sh):   return enc_i(0x13, rd, 5, rs1, sh & 0x3f)
def lb(rd, rs1, imm):    return enc_i(0x03, rd, 0, rs1, imm)
def lbu(rd, rs1, imm):   return enc_i(0x03, rd, 4, rs1, imm)
def lhu(rd, rs1, imm):   return enc_i(0x03, rd, 5, rs1, imm)
def lw(rd, rs1, imm):    return enc_i(0x03, rd, 2, rs1, imm)
def ld(rd, rs1, imm):    return enc_i(0x03, rd, 3, rs1, imm)
def lui(rd, imm20):      return enc_u(0x37, rd, imm20)
def auipc(rd, imm20):    return enc_u(0x17, rd, imm20)
def sw(rs2, rs1, imm):
    imm &= 0xfff
    return (((imm >> 5) & 0x7f) << 25) | ((rs2 & 31) << 20) | ((rs1 & 31) << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x23
def jal(rd, off=0):
    o = off & 0x1fffff
    return ((((o >> 20) & 1) << 31) | (((o >> 1) & 0x3ff) << 21) |
            (((o >> 11) & 1) << 20) | (((o >> 12) & 0xff) << 12) |
            ((rd & 31) << 7) | 0x6f)
def bne(rs1, rs2, off):
    o = off & 0x1fff
    return ((((o >> 12) & 1) << 31) | (((o >> 5) & 0x3f) << 25) |
            ((rs2 & 31) << 20) | ((rs1 & 31) << 15) | (1 << 12) |
            (((o >> 1) & 0xf) << 8) | (((o >> 11) & 1) << 7) | 0x63)
def add(rd, rs1, rs2):   return (rs2 << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x33
def xor_(rd, rs1, rs2):  return (rs2 << 20) | (rs1 << 15) | (4 << 12) | (rd << 7) | 0x33
def or_(rd, rs1, rs2):   return (rs2 << 20) | (rs1 << 15) | (6 << 12) | (rd << 7) | 0x33

def csrr(rd, csr):       return enc_i(0x73, rd, 2, 0, csr)
def csrw(csr, rs1):      return enc_i(0x73, 0, 1, rs1, csr)
def csrs(csr, rs1):      return enc_i(0x73, 0, 2, rs1, csr)
def csrc(csr, rs1):      return enc_i(0x73, 0, 3, rs1, csr)
def csrrw(rd, csr, rs1): return enc_i(0x73, rd, 1, rs1, csr)
def fsrmi(rd, imm):      return enc_i(0x73, rd, 5, imm & 0x1f, 0x002)

FENCE_IORW = 0x0ff0000f
NOP = 0x00000013
ECALL = 0x00000073
MRET = 0x30200073
PARK = 0x0000006f

x0, t0, t1, t2, t3, t4, t5 = 0, 5, 6, 7, 28, 29, 30
a0, a1, a2 = 10, 11, 12
a3, a4, a5 = 13, 14, 15
s0, s1, s2, s3 = 8, 9, 18, 19

MSTATUS = 0x300
MTVEC = 0x305
MEPC = 0x341
MCAUSE = 0x342
MTVAL = 0x343
FFLAGS = 0x001
FRM = 0x002
VSTART = 0x008
VXSAT = 0x009
VXRM = 0x00a
VCSR = 0x00f
VLADDR = 0xc20
VTYPE = 0xc21
VLENB = 0xc22

# ---------------------------------------------------------------------------
# Vector encoders
# ---------------------------------------------------------------------------

W_F3 = {8: 0, 16: 5, 32: 6, 64: 7}
SEW_L2 = {8: 0, 16: 1, 32: 2, 64: 3}
LMUL_CODE = {"m1": 0, "m2": 1, "m4": 2, "m8": 3,
             "mf2": 7, "mf4": 6, "mf8": 5}

def vsetvli(rd, rs1, vtype):
    return ((vtype & 0x7ff) << 20) | ((rs1 & 31) << 15) | (7 << 12) | ((rd & 31) << 7) | 0x57
def vsetivli(rd, uimm, vtype):
    return (3 << 30) | ((vtype & 0x3ff) << 20) | ((uimm & 0x1f) << 15) | (7 << 12) | ((rd & 31) << 7) | 0x57
def vt(sew_l2, lmul=0, ta=0, ma=0):
    return ((ma & 1) << 7) | ((ta & 1) << 6) | ((sew_l2 & 3) << 3) | (lmul & 7)

def vv(funct6, vd, vs2, vs1, vm=1):        # OPIVV
    return (((funct6 & 0x3f) << 26) | ((vm & 1) << 25) |
            ((vs2 & 31) << 20) | ((vs1 & 31) << 15) | (0 << 12) |
            ((vd & 31) << 7) | 0x57)
def vv_mvv(funct6, vd, vs2, vs1, vm=1):    # OPMVV
    return (((funct6 & 0x3f) << 26) | ((vm & 1) << 25) |
            ((vs2 & 31) << 20) | ((vs1 & 31) << 15) | (2 << 12) |
            ((vd & 31) << 7) | 0x57)
def vv_mvx(funct6, vd, vs2, rs1, vm=1):    # OPMVX
    return (((funct6 & 0x3f) << 26) | ((vm & 1) << 25) |
            ((vs2 & 31) << 20) | ((rs1 & 31) << 15) | (6 << 12) |
            ((vd & 31) << 7) | 0x57)
def vfp_vv(funct6, vd, vs2, vs1, vm=1):    # OPFVV
    return (((funct6 & 0x3f) << 26) | ((vm & 1) << 25) |
            ((vs2 & 31) << 20) | ((vs1 & 31) << 15) | (1 << 12) |
            ((vd & 31) << 7) | 0x57)
def vfp_vf(funct6, vd, vs2, rs1, vm=1):    # OPFVF
    return (((funct6 & 0x3f) << 26) | ((vm & 1) << 25) |
            ((vs2 & 31) << 20) | ((rs1 & 31) << 15) | (5 << 12) |
            ((vd & 31) << 7) | 0x57)
def vfp_unary(sel, vd, vs2, vm=1):         # OPFVV funct6=0x12
    return vfp_vv(0x12, vd, vs2, sel, vm)
def vfp_red(funct6, vd, vs2, vs1, vm=1):   # OPFVV reductions
    return vfp_vv(funct6, vd, vs2, vs1, vm)

def vle(width, vd, rs1, vm=1):
    return ((vm & 1) << 25) | ((rs1 & 31) << 15) | (W_F3[width] << 12) | ((vd & 31) << 7) | 0x07
def vse(width, vs3, rs1, vm=1):
    return ((vm & 1) << 25) | ((rs1 & 31) << 15) | (W_F3[width] << 12) | ((vs3 & 31) << 7) | 0x27
def vle8(vd, rs1, vm=1):  return vle(8, vd, rs1, vm)
def vle16(vd, rs1, vm=1): return vle(16, vd, rs1, vm)
def vle32(vd, rs1, vm=1): return vle(32, vd, rs1, vm)
def vle64(vd, rs1, vm=1): return vle(64, vd, rs1, vm)
def vse8(vs3, rs1, vm=1):  return vse(8, vs3, rs1, vm)
def vse16(vs3, rs1, vm=1): return vse(16, vs3, rs1, vm)
def vse32(vs3, rs1, vm=1): return vse(32, vs3, rs1, vm)
def vse64(vs3, rs1, vm=1): return vse(64, vs3, rs1, vm)

# ---------------------------------------------------------------------------
# Small assembly helpers
# ---------------------------------------------------------------------------

def li(p, rd, val):
    """Load a 32-bit constant (upper bits are sign-extended; low 32 exact)."""
    val &= 0xffffffff
    hi = ((val + 0x800) >> 12) & 0xfffff
    lo = val - (hi << 12)
    p.append(lui(rd, hi))
    p.append(addi(rd, rd, lo))

def li64(p, rd, val, tmp=t4):
    hi = (val >> 32) & 0xffffffff
    lo = val & 0xffffffff
    li(p, rd, hi)
    p.append(slli(rd, rd, 32))
    if lo:
        li(p, tmp, lo)
        p.append(slli(tmp, tmp, 32))
        p.append(srli(tmp, tmp, 32))
        p.append(or_(rd, rd, tmp))

def _range_pair(imm):
    hi = (imm + 0x800) >> 12
    lo = imm - (hi << 12)
    return hi, lo

def emit_base_li(p, rd, offset):
    """rd = (load base + offset) on both RTL (base=0) and qemu-system
    (base=0x80000000).  Uses auipc+addi at the current PC."""
    idx = len(p)
    imm = offset - 4 * idx
    hi, lo = _range_pair(imm)
    p.append(auipc(rd, hi))
    p.append(addi(rd, rd, lo))

def patch_base_li(p, idx, rd, target_word_index):
    """Patch an earlier auipc+addi pair so rd = load_base + 4*target."""
    imm = 4 * (target_word_index - idx)
    hi, lo = _range_pair(imm)
    p[idx] = auipc(rd, hi)
    p[idx + 1] = addi(rd, rd, lo)

def start(p):
    li(p, t0, 0x6200)            # FS=3, VS=Initial
    p.append(csrw(MSTATUS, t0))
    li(p, a0, 0x2400)
    li(p, a1, 0x2800)
    li(p, a2, 0x3000)

def set_vl(p, vl, sew_l2, lmul=0, ta=0, ma=0):
    p.append(addi(t0, x0, vl))
    p.append(vsetvli(x0, t0, vt(sew_l2, lmul, ta, ma)))

def init_bytes(p, base_reg, off, vals, width):
    """Store little-endian `width`-bit values at base_reg+off."""
    data = bytearray()
    mask = (1 << width) - 1
    for v in vals:
        data += (v & mask).to_bytes(width // 8, "little")
    while len(data) % 4:
        data.append(0)
    for i in range(0, len(data), 4):
        w = int.from_bytes(data[i:i + 4], "little")
        li(p, t0, w)
        p.append(sw(t0, base_reg, off + i))

def init_words(p, base_reg, off, words):
    for i, w in enumerate(words):
        li(p, t0, w & 0xffffffff)
        p.append(sw(t0, base_reg, off + 4 * i))

def sig_hash_from_mem(p, a2, base_reg, first_off, second_off, word_offsets,
                      marker=0x7ac0):
    p.append(lw(t3, base_reg, first_off))
    p.append(sw(t3, a2, 0))
    p.append(lw(t3, base_reg, second_off))
    p.append(sw(t3, a2, 4))
    p.append(addi(t4, x0, 0))
    for off in word_offsets:
        p.append(lw(t3, base_reg, off))
        p.append(add(t4, t4, t3))
    p.append(sw(t4, a2, 8))
    if marker is not None:
        li(p, t3, marker)
        p.append(sw(t3, a2, 12))

def finish(p):
    p.append(PARK)

# ---------------------------------------------------------------------------
# Integer SEW modes: vadd/vsub/vand/vor/vxor/vsll/vsrl/vmul
# ---------------------------------------------------------------------------

INT_VALS = {
    8: ([0x01, 0x7f, 0x80, 0xff, 0x55, 0xaa, 0x12, 0x34,
         0xfe, 0x03, 0xc0, 0x66, 0x99, 0x21, 0x43, 0x87],
        [0x01, 0x01, 0x01, 0x02, 0x0f, 0x55, 0x03, 0x04,
         0x02, 0x05, 0x40, 0x10, 0x08, 0x20, 0x11, 0x01]),
    16: ([0x0001, 0x7fff, 0x8000, 0xffff, 0x1234, 0xfedc, 0x00ff, 0x5a5a],
         [0x0001, 0x0001, 0x0002, 0x0003, 0x00ff, 0x5555, 0x0010, 0x8001]),
    32: ([0x00000001, 0x7fffffff, 0x80000000, 0xffffffff],
         [0x00000001, 0x00000002, 0x00000003, 0x7fffffff]),
    64: ([0x0000000000000001, 0x7fffffffffffffff],
         [0x0000000000000001, 0x0000000000000003]),
}

def prog_int_sew(width):
    p = []
    emit = p.append
    start(p)
    v2, v1 = INT_VALS[width]
    init_bytes(p, a0, 0x00, v2, width)
    init_bytes(p, a0, 0x20, v1, width)
    emit(FENCE_IORW)
    n = 128 // width
    set_vl(p, n, SEW_L2[width], 0, ta=0, ma=0)
    emit(vle(width, 8, a0))
    li(p, t1, 0x2400 + 0x20)
    emit(vle(width, 9, t1))
    emit(vv(0x00, 10, 8, 9))        # vadd.vv
    emit(vv(0x02, 11, 8, 9))        # vsub.vv
    emit(vv(0x09, 12, 8, 9))        # vand.vv
    emit(vv(0x0a, 13, 8, 9))        # vor.vv
    emit(vv(0x0b, 14, 8, 9))        # vxor.vv
    emit(vv(0x25, 15, 8, 9))        # vsll.vv
    emit(vv(0x28, 16, 8, 9))        # vsrl.vv
    emit(vv_mvv(0x25, 17, 8, 9))    # vmul.vv
    for i, reg in enumerate(range(10, 18)):
        li(p, t1, 0x2800 + 16 * i)
        emit(vse(width, reg, t1))
    emit(FENCE_IORW)
    # 32 words of results (8 ops * 16 bytes); word0 vadd, word1 vmul
    sig_hash_from_mem(p, a2, a1, 0, 7 * 16, range(0, 8 * 16, 4))
    finish(p)
    return p

# ---------------------------------------------------------------------------
# FP SEW modes: vfmul/vfadd/vfsub/vfcvt.x.f/vfcvt.f.x + reductions
# ---------------------------------------------------------------------------

FP_VALS = {
    16: ([0x3c00, 0x4000, 0x3800, 0x4200, 0xbc00, 0x3e00, 0x3400, 0x4400],
         [0x4000, 0x3800, 0xc000, 0x3c00, 0x3e00, 0x3400, 0x4400, 0xb800]),
    32: ([0x3f800000, 0x40000000, 0x3f000000, 0x40400000],
         [0x40000000, 0x3f000000, 0xc0000000, 0x3fc00000]),
    64: ([0x3ff0000000000000, 0x4000000000000000],
         [0x4000000000000000, 0x3fe0000000000000]),
}

def prog_fp_sew(width):
    p = []
    emit = p.append
    start(p)
    v2, v1 = FP_VALS[width]
    init_bytes(p, a0, 0x00, v2, width)
    init_bytes(p, a0, 0x20, v1, width)
    init_words(p, a0, 0x60, [0, 0, 0, 0])   # zero seed for v0 / reduction tails
    emit(FENCE_IORW)
    n = 128 // width
    set_vl(p, n, SEW_L2[width], 0, ta=0, ma=0)
    emit(vle(width, 8, a0))
    li(p, t1, 0x2420)
    emit(vle(width, 9, t1))
    li(p, t1, 0x2460)
    emit(vle(width, 0, t1))         # v0 = +0 seed
    # prefill reduction destinations so undisturbed tails stay deterministic 0
    emit(vle(width, 15, t1))
    emit(vle(width, 16, t1))
    emit(vle(width, 17, t1))
    emit(csrrw(x0, FFLAGS, x0))     # clear fflags
    emit(vfp_vv(0x24, 10, 8, 9))    # vfmul.vv
    emit(vfp_vv(0x00, 11, 8, 9))    # vfadd.vv
    emit(vfp_vv(0x02, 12, 8, 9))    # vfsub.vv
    emit(vfp_unary(0x01, 13, 8))    # vfcvt.x.f.v
    emit(vfp_unary(0x03, 14, 13))   # vfcvt.f.x.v
    emit(vfp_red(0x01, 15, 10, 0))  # vfredusum.vs
    emit(vfp_red(0x07, 16, 10, 0))  # vfredmax.vs
    emit(vfp_red(0x05, 17, 10, 0))  # vfredmin.vs
    emit(csrrw(s0, FFLAGS, x0))     # capture fflags
    for i, reg in enumerate(range(10, 18)):
        li(p, t1, 0x2800 + 16 * i)
        emit(vse(width, reg, t1))
    emit(FENCE_IORW)
    # word0 vfmul elem0, word1 vfadd elem0, word2 hash, word3 fflags
    w0_off, w1_off = (4, 20) if width == 64 else (0, 16)
    emit(lw(t3, a1, w0_off))
    emit(sw(t3, a2, 0))
    emit(lw(t3, a1, w1_off))
    emit(sw(t3, a2, 4))
    emit(addi(t4, x0, 0))
    for off in range(0, 8 * 16, 4):
        emit(lw(t3, a1, off))
        emit(add(t4, t4, t3))
    emit(sw(t4, a2, 8))
    emit(sw(s0, a2, 12))
    finish(p)
    return p

# ---------------------------------------------------------------------------
# LMUL 1/2/4/8 modes: e8 vadd.vv + vmul.vv over matching register groups
# ---------------------------------------------------------------------------

def prog_lmul(lmul_code, lmul_n):
    p = []
    emit = p.append
    start(p)
    nbytes = 16 * lmul_n
    v2 = [(i * 7 + 3) & 0xff for i in range(nbytes)]
    v1 = [(i * 11 + 1) & 0xff for i in range(nbytes)]
    init_bytes(p, a0, 0x000, v2, 8)
    init_bytes(p, a0, 0x080, v1, 8)
    emit(FENCE_IORW)
    set_vl(p, nbytes, SEW_L2[8], lmul_code, ta=0, ma=0)
    emit(vle8(8, a0))               # vs2 group
    li(p, t1, 0x2480)
    emit(vle8(16, t1))              # vs1 group
    emit(vv(0x00, 24, 8, 16))       # vadd.vv :: v24 group
    emit(vv_mvv(0x25, 0, 8, 16))    # vmul.vv :: v0 group
    li(p, t1, 0x2800)
    emit(vse8(24, t1))
    li(p, t1, 0x2900)
    emit(vse8(0, t1))
    emit(FENCE_IORW)
    words = 4 * lmul_n
    # vadd output at 0x2800, vmul output at 0x2900
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 0))
    emit(lw(t3, a1, nbytes - 4))
    emit(sw(t3, a2, 4))
    emit(addi(t4, x0, 0))
    for off in range(0, nbytes, 4):
        emit(lw(t3, a1, off))
        emit(add(t4, t4, t3))
    emit(addi(t5, x0, 0))
    for off in range(0, nbytes, 4):
        emit(lw(t3, a1, 0x100 + off))
        emit(add(t5, t5, t3))
    emit(add(t4, t4, t5))
    emit(sw(t4, a2, 8))
    li(p, t3, 0x7ac0)
    emit(sw(t3, a2, 12))
    finish(p)
    return p

# ---------------------------------------------------------------------------
# EMUL != LMUL: widening and narrowing
# ---------------------------------------------------------------------------

def prog_emul_widen():
    p = []
    emit = p.append
    start(p)
    v2 = [0x0001, 0x7fff, 0x8000, 0xffff, 0x1234, 0xfedc, 0x00ff, 0x5a5a]
    v1 = [1, 2, 3, 4, 5, 6, 7, 8]
    init_bytes(p, a0, 0x00, v2, 16)
    init_bytes(p, a0, 0x20, v1, 16)
    emit(FENCE_IORW)
    set_vl(p, 8, SEW_L2[16], 0, ta=0, ma=0)     # e16, m1
    emit(vle16(8, a0))
    li(p, t1, 0x2420)
    emit(vle16(9, t1))
    emit(vv_mvv(0x30, 12, 8, 9))                # vwaddu.vv v12, v8, v9: EMUL=2
    set_vl(p, 8, SEW_L2[32], LMUL_CODE["m2"], ta=0, ma=0)
    li(p, t1, 0x2800)
    emit(vse32(12, t1))
    emit(FENCE_IORW)
    sig_hash_from_mem(p, a2, a1, 0, 28, range(0, 32, 4))
    finish(p)
    return p

def prog_emul_narrow():
    p = []
    emit = p.append
    start(p)
    wide = [0x1122334455667788, 0x99aabbccddeeff00,
            0x0123456789abcdef, 0xfedcba9876543210]
    init_bytes(p, a0, 0x00, wide, 64)
    init_bytes(p, a0, 0x20, [0, 8, 16, 24], 32)
    emit(FENCE_IORW)
    set_vl(p, 4, SEW_L2[64], LMUL_CODE["m2"], ta=0, ma=0)  # e64, m2 -> v12:v13
    emit(vle64(12, a0))
    set_vl(p, 4, SEW_L2[32], 0, ta=0, ma=0)                # e32, m1
    li(p, t1, 0x2420)
    emit(vle32(9, t1))
    emit(vv(0x2c, 8, 12, 9))                                # vnsrl.wv v8, v12, v9
    li(p, t1, 0x2800)
    emit(vse32(8, t1))
    emit(FENCE_IORW)
    sig_hash_from_mem(p, a2, a1, 0, 12, range(0, 16, 4))
    finish(p)
    return p

# ---------------------------------------------------------------------------
# Destination-group overlap with an LMUL=2 source group
# ---------------------------------------------------------------------------

def prog_overlap(which):
    p = []
    emit = p.append
    start(p)
    vs2 = [0x00000010 + i for i in range(8)]
    vs1 = [0x00000100 + 2 * i for i in range(8)]
    init_bytes(p, a0, 0x00, vs2, 32)
    init_bytes(p, a0, 0x40, vs1, 32)
    emit(FENCE_IORW)
    set_vl(p, 8, SEW_L2[32], LMUL_CODE["m2"], ta=0, ma=0)
    if which == "vd_vs1":
        # v8 group holds vs1 (0x2440); v16 group holds vs2 (0x2400);
        # vd == vs1 == v8 group (LMUL=2 group v8:v9).
        li(p, t1, 0x2440)
        emit(vle32(8, t1))
        emit(vle32(16, a0))
        emit(vv(0x00, 8, 16, 8))                 # vadd.vv v8, v16, v8
    else:
        emit(vle32(8, a0))                       # vs2 = v8
        li(p, t1, 0x2440)
        emit(vle32(16, t1))                      # vs1 = v16
        emit(vv(0x02, 8, 8, 16))                 # vsub.vv v8, v8, v16
    li(p, t1, 0x2800)
    emit(vse32(8, t1))
    emit(FENCE_IORW)
    sig_hash_from_mem(p, a2, a1, 0, 28, range(0, 32, 4))
    finish(p)
    return p

# ---------------------------------------------------------------------------
# Masked vs unmasked execution of the same op
# ---------------------------------------------------------------------------

def prog_mask(masked):
    p = []
    emit = p.append
    start(p)
    init_bytes(p, a0, 0x00, [0x10, 0x20, 0x30, 0x40], 32)
    init_bytes(p, a0, 0x20, [1, 2, 3, 4], 32)
    init_bytes(p, a0, 0x40, [0x5, 0, 0, 0], 32)      # v0 mask bits 0 and 2
    init_bytes(p, a0, 0x60, [0xdeadbeef] * 4, 32)    # dest prefill
    emit(FENCE_IORW)
    set_vl(p, 4, SEW_L2[32], 0, ta=0, ma=0)
    emit(vle32(8, a0))
    li(p, t1, 0x2420)
    emit(vle32(9, t1))
    li(p, t1, 0x2440)
    emit(vle32(0, t1))
    li(p, t1, 0x2460)
    emit(vle32(10, t1))
    if masked:
        emit(vv(0x00, 10, 8, 9, vm=0))   # vm=0, mask from v0.t
    else:
        emit(vv(0x00, 10, 8, 9, vm=1))   # vm=1, unmasked
    li(p, t1, 0x2800)
    emit(vse32(10, t1))
    emit(FENCE_IORW)
    for i in range(4):
        emit(lw(t3, a1, 4 * i))
        emit(sw(t3, a2, 4 * i))
    finish(p)
    return p

# ---------------------------------------------------------------------------
# Tail undisturbed: vl not a multiple of the register element count
# ---------------------------------------------------------------------------

def prog_tail(width):
    p = []
    emit = p.append
    start(p)
    n = 128 // width
    if width == 8:
        v2 = [0x10 + i for i in range(16)]
        v1 = [0x01 + i for i in range(16)]
        vend = [0xaa] * 16
        target_vl = 5
    else:
        v2 = [1, 2, 3, 4]
        v1 = [10, 20, 30, 40]
        vend = [0xdeadbeef] * 4
        target_vl = 3
    init_bytes(p, a0, 0x00, v2, width)
    init_bytes(p, a0, 0x20, v1, width)
    init_bytes(p, a0, 0x40, vend, width)
    emit(FENCE_IORW)
    set_vl(p, n, SEW_L2[width], 0, ta=0, ma=0)
    emit(vle(width, 8, a0))
    li(p, t1, 0x2420)
    emit(vle(width, 9, t1))
    li(p, t1, 0x2440)
    emit(vle(width, 10, t1))
    set_vl(p, target_vl, SEW_L2[width], 0, ta=0, ma=0)
    emit(vv(0x00, 10, 8, 9))             # vadd.vv, tail undisturbed
    set_vl(p, n, SEW_L2[width], 0, ta=0, ma=0)
    li(p, t1, 0x2800)
    emit(vse(width, 10, t1))
    emit(FENCE_IORW)
    for i in range(4):
        emit(lw(t3, a1, 4 * i))
        emit(sw(t3, a2, 4 * i))
    finish(p)
    return p

# ---------------------------------------------------------------------------
# vstart: mid execution skip and vstart >= vl no-op
# ---------------------------------------------------------------------------

def prog_vstart(mid):
    p = []
    emit = p.append
    start(p)
    init_bytes(p, a0, 0x00, [1, 2, 3, 4], 32)
    init_bytes(p, a0, 0x20, [10, 20, 30, 40], 32)
    init_bytes(p, a0, 0x40, [0xaaaaaaaa] * 4, 32)
    emit(FENCE_IORW)
    set_vl(p, 4, SEW_L2[32], 0, ta=0, ma=0)
    emit(vle32(8, a0))
    li(p, t1, 0x2420)
    emit(vle32(9, t1))
    li(p, t1, 0x2440)
    emit(vle32(10, t1))
    li(p, t0, 2 if mid else 4)
    emit(csrw(VSTART, t0))
    emit(vv(0x00, 10, 8, 9))
    li(p, t1, 0x2800)
    emit(vse32(10, t1))
    emit(FENCE_IORW)
    for i in range(4):
        emit(lw(t3, a1, 4 * i))
        emit(sw(t3, a2, 4 * i))
    # clear vstart for safety on the RTL path
    emit(csrw(VSTART, x0))
    finish(p)
    return p

# ---------------------------------------------------------------------------
# FP rounding mode and flags paths
# ---------------------------------------------------------------------------

def prog_fp_rm():
    p = []
    emit = p.append
    start(p)
    vals = [0x40200000, 0x40600000, 0xc0200000, 0x40900000]  # 2.5,3.5,-2.5,4.5
    init_bytes(p, a0, 0x00, vals, 32)
    emit(FENCE_IORW)
    set_vl(p, 4, SEW_L2[32], 0, ta=0, ma=0)
    emit(vle32(8, a0))
    emit(fsrmi(x0, 0))                # RNE
    emit(vfp_unary(0x01, 10, 8))      # vfcvt.x.f.v
    li(p, t1, 0x2800)
    emit(vse32(10, t1))
    emit(fsrmi(x0, 1))                # RTZ
    emit(vfp_unary(0x01, 11, 8))
    li(p, t1, 0x2810)
    emit(vse32(11, t1))
    emit(fsrmi(x0, 0))                # restore RNE
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0));    emit(sw(t3, a2, 0))    # RNE elem0
    emit(lw(t3, a1, 4));    emit(sw(t3, a2, 4))    # RNE elem1
    emit(lw(t3, a1, 16));   emit(sw(t3, a2, 8))    # RTZ elem0
    emit(lw(t3, a1, 20));   emit(sw(t3, a2, 12))   # RTZ elem1
    finish(p)
    return p

def prog_fp_flags():
    p = []
    emit = p.append
    start(p)
    vs2 = [0x7f7fffff, 0x3f800000, 0x3f800000, 0x40400000]
    vs1 = [0x40000000, 0x40000000, 0x3dcccccd, 0x3dcccccd]
    init_bytes(p, a0, 0x00, vs2, 32)
    init_bytes(p, a0, 0x20, vs1, 32)
    emit(FENCE_IORW)
    set_vl(p, 4, SEW_L2[32], 0, ta=0, ma=0)
    emit(vle32(8, a0))
    li(p, t1, 0x2420)
    emit(vle32(9, t1))
    emit(csrrw(x0, FFLAGS, x0))
    emit(vfp_vv(0x24, 10, 8, 9))      # vfmul: overflow + inexact
    emit(csrrw(s0, FFLAGS, x0))
    emit(csrrw(x0, FFLAGS, x0))
    emit(vfp_unary(0x01, 11, 8))      # vfcvt.x.f.v: maxnorm out of int32 range
    emit(csrrw(s1, FFLAGS, x0))
    li(p, t1, 0x2800)
    emit(vse32(10, t1))
    li(p, t1, 0x2810)
    emit(vse32(11, t1))
    emit(FENCE_IORW)
    emit(lw(t3, a1, 0));  emit(sw(t3, a2, 0))   # product (inf)
    emit(sw(s0, a2, 4))                          # fflags after vfmul
    emit(lw(t3, a1, 16)); emit(sw(t3, a2, 8))   # conversion result
    emit(sw(s1, a2, 12))                         # fflags after vfcvt
    finish(p)
    return p

# ---------------------------------------------------------------------------
# M-mode trap modes (compared against qemu-system-riscv64, base-relative)
# ---------------------------------------------------------------------------

def _emit_trap_handler(p):
    """Handler at s0 signature: word0=mcause, word1=(mepc & 0xfff), skip op."""
    p.append(csrr(t0, MCAUSE))
    p.append(sw(t0, s0, 0))
    p.append(csrr(t0, MEPC))
    p.append(slli(t0, t0, 52))
    p.append(srli(t0, t0, 52))
    p.append(sw(t0, s0, 4))
    p.append(csrr(t0, MEPC))
    p.append(addi(t0, t0, 4))
    p.append(csrw(MEPC, t0))
    p.append(MRET)

def prog_trap(kind):
    p = []
    emit = p.append
    li(p, t0, 0x6200)                 # FS=3, VS=Initial
    emit(csrw(MSTATUS, t0))
    emit_base_li(p, s0, 0x3000)       # signature base+0x3000
    emit_base_li(p, s1, 0x2400)       # data base+0x2400
    for i, w in enumerate([0x11223344, 0x55667788, 0x99aabbcc, 0xddeeff00]):
        li(p, t0, w)
        emit(sw(t0, s1, 4 * i))
    emit(FENCE_IORW)
    mtvec_slot = len(p)
    p.extend([0, 0])                  # auipc t3 / addi t3 -> handler
    emit(csrw(MTVEC, t3))
    if kind == "illegal_funct6":
        set_vl(p, 4, SEW_L2[32], 0, ta=0, ma=0)
        emit(vle32(8, s1))
        emit(vv(0x3f, 8, 8, 9))       # reserved OPIVV funct6 -> illegal
        set_vl(p, 1, SEW_L2[32], 0, ta=0, ma=0)
        emit(addi(t1, s0, 8))
        emit(vse32(8, t1))            # v8 elem0 unchanged == 0x11223344
        li(p, t0, 0x7ac0)
        emit(sw(t0, s0, 12))
    elif kind == "fp_e8":
        set_vl(p, 16, SEW_L2[8], 0, ta=0, ma=0)
        emit(vle8(8, s1))
        emit(vfp_vv(0x24, 8, 8, 9))   # vfmul.vv at SEW=8 -> illegal
        set_vl(p, 1, SEW_L2[32], 0, ta=0, ma=0)
        emit(addi(t1, s0, 8))
        emit(vse32(8, t1))            # first 4 bytes unchanged
        li(p, t0, 0x7ac0)
        emit(sw(t0, s0, 12))
    elif kind == "vec_csr_vsoff":
        set_vl(p, 16, SEW_L2[8], 0, ta=0, ma=0)  # legal vset, sets VS Dirty
        li(p, t0, 0x6000)                        # VS=Off, FS=3
        emit(csrw(MSTATUS, t0))
        li(p, t1, 0x13572468)
        emit(csrr(t1, VLENB))                    # trap; t1 must remain sentinel
        emit(sw(t1, s0, 8))
        li(p, t0, 0x7ac0)
        emit(sw(t0, s0, 12))
    elif kind == "vec_csr_ro":
        set_vl(p, 16, SEW_L2[8], 0, ta=0, ma=0)
        li(p, t1, 16)
        emit(csrw(VLENB, t1))                    # write RO vlenb -> trap
        emit(csrr(t0, VLENB))                    # vlenb unchanged (16)
        emit(sw(t0, s0, 8))
        li(p, t0, 0x7ac0)
        emit(sw(t0, s0, 12))
    else:
        raise SystemExit("unknown trap kind %s" % kind)
    emit(PARK)
    handler_idx = len(p)
    _emit_trap_handler(p)
    patch_base_li(p, mtvec_slot, t3, handler_idx)
    return p

# ---------------------------------------------------------------------------
# Mode table / dispatch
# ---------------------------------------------------------------------------

MODES = (
    "isa_int_e8", "isa_int_e16", "isa_int_e32", "isa_int_e64",
    "isa_fp_e16", "isa_fp_e32", "isa_fp_e64",
    "isa_lmul1", "isa_lmul2", "isa_lmul4", "isa_lmul8",
    "isa_emul_widen", "isa_emul_narrow",
    "isa_overlap_vd_vs1", "isa_overlap_vd_vs2",
    "isa_mask_masked", "isa_mask_unmasked",
    "isa_tail_e8", "isa_tail_e32",
    "isa_vstart_mid", "isa_vstart_gevl",
    "isa_fp_rm", "isa_fp_flags",
    "isa_trap_illegal_funct6", "isa_trap_fp_e8",
    "isa_trap_vec_csr_vsoff", "isa_trap_vec_csr_ro",
)

TRAP_MODES = {
    "isa_trap_illegal_funct6", "isa_trap_fp_e8",
    "isa_trap_vec_csr_vsoff", "isa_trap_vec_csr_ro",
}

def build_mode(mode):
    if mode == "isa_int_e8":   return prog_int_sew(8)
    if mode == "isa_int_e16":  return prog_int_sew(16)
    if mode == "isa_int_e32":  return prog_int_sew(32)
    if mode == "isa_int_e64":  return prog_int_sew(64)
    if mode == "isa_fp_e16":   return prog_fp_sew(16)
    if mode == "isa_fp_e32":   return prog_fp_sew(32)
    if mode == "isa_fp_e64":   return prog_fp_sew(64)
    if mode == "isa_lmul1":    return prog_lmul(LMUL_CODE["m1"], 1)
    if mode == "isa_lmul2":    return prog_lmul(LMUL_CODE["m2"], 2)
    if mode == "isa_lmul4":    return prog_lmul(LMUL_CODE["m4"], 4)
    if mode == "isa_lmul8":    return prog_lmul(LMUL_CODE["m8"], 8)
    if mode == "isa_emul_widen":  return prog_emul_widen()
    if mode == "isa_emul_narrow": return prog_emul_narrow()
    if mode == "isa_overlap_vd_vs1": return prog_overlap("vd_vs1")
    if mode == "isa_overlap_vd_vs2": return prog_overlap("vd_vs2")
    if mode == "isa_mask_masked":   return prog_mask(True)
    if mode == "isa_mask_unmasked": return prog_mask(False)
    if mode == "isa_tail_e8":  return prog_tail(8)
    if mode == "isa_tail_e32": return prog_tail(32)
    if mode == "isa_vstart_mid":  return prog_vstart(True)
    if mode == "isa_vstart_gevl": return prog_vstart(False)
    if mode == "isa_fp_rm":    return prog_fp_rm()
    if mode == "isa_fp_flags": return prog_fp_flags()
    if mode == "isa_trap_illegal_funct6": return prog_trap("illegal_funct6")
    if mode == "isa_trap_fp_e8":          return prog_trap("fp_e8")
    if mode == "isa_trap_vec_csr_vsoff":  return prog_trap("vec_csr_vsoff")
    if mode == "isa_trap_vec_csr_ro":     return prog_trap("vec_csr_ro")
    raise SystemExit("unknown mode %s" % mode)

def main():
    if len(sys.argv) != 3:
        raise SystemExit("usage: mk_isa_compliance.py <out.pat> <mode>")
    out, mode = sys.argv[1], sys.argv[2]
    words = build_mode(mode)
    txt = "\n".join("".join("%02x" % b for b in w.to_bytes(4, "little"))
                    for w in words) + "\n"
    io.open(out, "w").write(txt)
    print("wrote %s: %d words mode=%s" % (out, len(words), mode))

if __name__ == "__main__":
    main()
