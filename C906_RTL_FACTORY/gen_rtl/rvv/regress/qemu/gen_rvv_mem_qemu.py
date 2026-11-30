#!/usr/bin/env python3
"""Cross-check the vector memory operand model against qemu-system-riscv64.

This is the second opinion the unit testbenches cannot give.  tb_aq_rvv_mem_sem
compares the decoder against a reference model that this tree wrote, so a shared
misunderstanding stays invisible; qemu is an independent implementation of the
same architecture, and it reports a rejected operand set as an illegal
instruction trap.

How it works: build a bare-metal RVV program with one case per (key, vtype,
register pattern), each case being raw .word encodings so the assembler cannot
quietly filter out what is being tested -- and it does try: llvm refuses a
masked load with vd = 0 and a misaligned whole-register group at assembly time.
A trap handler reads mcause: 2 (illegal instruction) means "rejected" and the
instruction is skipped; any other cause means the case was set up badly.  The
guest prints one character per case ('0' legal, '1' illegal, '?' other fault)
and compares against the model in run_qemu_sem.sh.

Two things had to be right before this measured anything at all:

  * `vsetvli rd, x0, vtypei` with rd != x0.  With rd = x0 the AVL is zero, so
    vl = 0 and every following vector instruction is a silent no-op; a sweep
    built on it agrees with every model for the wrong reason.
  * vtypes whose SEW/LMUL ratio exceeds 64 are reserved (qemu sets vill, the
    instruction traps because of vill, not because of its operands).  Those are
    excluded here and tested separately in tb_aq_rvv_csr.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ENC = os.path.abspath(os.path.join(HERE, os.pardir, os.pardir, "isa", "rvv_mem_legal.enc"))

UNIT, FF, STRIDED, INDEXED, WHOLE, MASKMEM = range(6)
UNIT_LUMOP = {0: UNIT, 8: WHOLE, 11: MASKMEM, 16: FF}
W_L2 = {0: 0, 5: 1, 6: 2, 7: 3}          # width field -> log2(EEW/8)

BASE_REG = 9        # s1, holds the memory buffer
STRIDE_REG = 20     # s4, holds the stride for strided forms
VL_SCRATCH_RD = 6   # t1
PATTERNS = [(0, 0), (1, 3), (24, 28), (31, 30)]


def family_of(mop, lumop):
    if mop == 0:
        return UNIT_LUMOP.get(lumop)
    if mop == 2:
        return STRIDED
    if mop in (1, 3):
        return INDEXED
    return None


def read_rows():
    rows = {}
    for line in open(ENC):
        if line.startswith("#") or not line.strip():
            continue
        f = line.split()
        rows[(int(f[0]), int(f[1], 0), int(f[2], 0), int(f[3], 0))] = (
            int(f[4], 0), int(f[6], 0), f[7])
    return rows


def keys(rows):
    """Same enumeration as tb_aq_rvv_mem_sem."""
    out = []
    for (store, mop, lumop, width), (nfm, vmm, mn) in sorted(rows.items()):
        if mop != 0 and lumop != 0:
            continue                      # folded: not a distinct instruction
        fam = family_of(mop, lumop)
        for nf in range(8):
            if not (nfm >> nf) & 1:
                continue
            for vm in range(2):
                if not (vmm >> vm) & 1:
                    continue
                out.append((store, mop, lumop, width, nf, vm, fam, mn))
    return out


#--- reference model: a python port of tb_aq_rvv_mem_sem's expected_ill -------
def regs_of(l):
    return (1 << l) if l > 0 else 1


def align_ok(r, l):
    return l <= 0 or (r & ((1 << l) - 1)) == 0


def span_ok(r, l, n):
    span = regs_of(l) * n
    return span <= 8 and (r + span) <= 32


def l2_of_nreg(n):
    return {1: 0, 2: 1, 4: 2, 8: 3}[n]


def expected_ill(fam, sew_l2, eew_l2, lmul_l2, nf, rv, ri, vm, store):
    ok = True
    nfields = nf + 1
    if fam == INDEXED:
        d_log = lmul_l2
    elif fam == WHOLE:
        d_log = l2_of_nreg(nf + 1)
        nfields = 1
    elif fam == MASKMEM:
        d_log = 0
        nfields = 1
    else:
        d_log = lmul_l2 + eew_l2 - sew_l2
    ok = ok and (-3 <= d_log <= 3) and align_ok(rv, d_log) and span_ok(rv, d_log, nfields)
    if fam == WHOLE:
        ok = ok and (nf + 1) in (1, 2, 4, 8)
    if fam == INDEXED:
        i_log = lmul_l2 + eew_l2 - sew_l2
        ok = ok and (-3 <= i_log <= 3) and align_ok(ri, i_log) and span_ok(ri, i_log, 1)
        # The indexed overlap rule, measured one variable at a time against
        # spike and qemu:
        #   stores            -- no constraint at all; both operands are read.
        #                        spike agrees, qemu rejects them anyway.
        #   loads, nf > 0     -- no overlap with any field of the destination.
        #   loads, one field   -- the index may overlap one slot: vd when it
        #                        is at least as wide as the data group,
        #                        otherwise the top of that group.  A fractional
        #                        index EMUL may only overlap an equally
        #                        fractional destination, at the same register.
        #                        Measured over all 11,264 indexed loads: spike
        #                        and qemu agree with this rule on every case.
        if store == 0:
            d_end = rv + regs_of(d_log) * nfields - 1
            i_end = ri + regs_of(i_log) - 1
            if rv <= i_end and ri <= d_end:
                if nfields > 1:
                    ok = False
                elif i_log < d_log and i_log < 0:
                    # fractional index narrower than the data group: no slot
                    # exists, so any overlap is a conflict
                    ok = False
                else:
                    slot = rv if i_log >= d_log else rv + regs_of(d_log) - regs_of(i_log)
                    ok = ok and (ri == slot)
    if vm == 0 and store == 0 and rv == 0:
        ok = False
    return not ok


def vsetvli_word(vsew, vlmul, rd=VL_SCRATCH_RD):
    """vsetvli rd, x0, vtypei.

    rd must not be x0: `vsetvli x0, x0, ...` leaves vl = 0, which turns every
    following vector instruction into a no-op.
    """
    vtypei = 0xC0 | (vsew << 3) | vlmul       # vma = vta = 1, reserved bits zero
    return (vtypei << 20) | (7 << 12) | (rd << 7) | 0x57


def vtype_supported(vsew, vlmul):
    """SEW/LMUL <= 64, i.e. log2(SEW) - log2(LMUL) <= 6.

    qemu sets vill for exactly the combinations that break this, at VLEN = 128
    and at VLEN = 256 alike, so it is a ratio constraint and not a VLMAX one:
    e16/mf8 has VLMAX = 1 at VLEN = 128 and is still reserved.
    """
    lmul_l2 = (vlmul - 8) if vlmul >= 4 else vlmul
    return ((3 + vsew) - lmul_l2) <= 6


def mem_word(store, mop, field, width, nf, vm, vd):
    opc = 0x27 if store else 0x07
    return ((nf << 29) | (mop << 26) | (vm << 25) | (field << 20) |
            (BASE_REG << 15) | (width << 12) | (vd << 7) | opc)


def build(limit=None):
    rows = read_rows()
    cases = []
    for (store, mop, lumop, width, nf, vm, fam, mn) in keys(rows):
        for vsew in range(4):
            for vlmul in (0, 1, 2, 3, 5, 6, 7):
                if not vtype_supported(vsew, vlmul):
                    continue
                for (rv, ri) in PATTERNS:
                    field = lumop if mop == 0 else (STRIDE_REG if mop == 2 else ri)
                    exp = expected_ill(fam, 3 + vsew, 3 + W_L2[width],
                                       (vlmul - 8) if vlmul >= 4 else vlmul,
                                       nf, rv, ri, vm, store)
                    cases.append(dict(store=store, mop=mop, lumop=lumop, width=width,
                                      nf=nf, vm=vm, fam=fam, mn=mn, vsew=vsew,
                                      vlmul=vlmul, rv=rv, ri=ri, field=field,
                                      exp=exp))
                    if limit and len(cases) >= limit:
                        return cases
    return cases


PREAMBLE = """\
// GENERATED by gen_rvv_mem_qemu.py -- do not edit
    .section .text.init
    .globl _start
_start:
    la   sp, stack_top
    la   t0, trap
    csrw mtvec, t0
    li   t0, (3 << 9)                // mstatus.VS = Dirty
    csrs mstatus, t0
    la   s1, buf
    la   t5, res
    li   t6, %(res_space)d
zloop:
    sb   zero, 0(t5)
    addi t5, t5, 1
    addi t6, t6, -1
    bnez t6, zloop
// zero every vector register so indexed offsets are 0 and nothing faults
    .word %(vs_m8_e8)s
    vmv.v.i v0, 0
    vmv.v.i v8, 0
    vmv.v.i v16, 0
    vmv.v.i v24, 0
    li   s4, 8                       // stride for strided forms
    li   s3, -1
"""

EPILOGUE = """\
    addi s3, s3, 1                   // s3 is now the case count
    li   s5, 0
ploop:
    la   t0, res
    add  t0, t0, s5
    lbu  t1, 0(t0)
    li   t2, 48
    beqz t1, pstore
    li   t2, 49
    li   t3, 2
    bne  t1, t3, pstore
    li   t2, 63
pstore:
    li   t0, 0x10000000
    sb   t2, 0(t0)
    andi t3, s5, 127
    li   t4, 127
    bne  t3, t4, pnext
    li   t2, 10
    sb   t2, 0(t0)
pnext:
    addi s5, s5, 1
    blt  s5, s3, ploop
    li   t0, 0x100000
    li   t1, 0x5555
    sw   t1, 0(t0)
1:  j 1b

    .align 2
trap:
    csrr t1, mcause
    la   t2, res
    add  t2, t2, s3
    li   t3, 2
    bne  t1, t3, tother
    li   t3, 1
    sb   t3, 0(t2)
    csrr t1, mepc
    addi t1, t1, 4
    csrw mepc, t1
    mret
tother:
    li   t3, 2
    sb   t3, 0(t2)
    csrr t1, mepc
    addi t1, t1, 4
    csrw mepc, t1
    mret

    .section .bss
    .align 4
res:        .space %(res_space)d
    .align 8
buf:        .space 65536
    .align 16
stack:      .space 8192
stack_top:
"""


def emit(cases, path):
    sub = {"res_space": max(1024, len(cases) + 1024)}
    sub["vs_m8_e8"] = "0x%08x" % vsetvli_word(0, 3)
    out = [PREAMBLE % sub]
    for c in cases:
        out.append("    addi s3, s3, 1\n")
        out.append("    .word 0x%08x\n" % vsetvli_word(c["vsew"], c["vlmul"]))
        out.append("    .word 0x%08x\n" % mem_word(c["store"], c["mop"], c["field"],
                                                   c["width"], c["nf"], c["vm"], c["rv"]))
    out.append(EPILOGUE % sub)
    open(path, "w").write("".join(out))


def main(argv):
    limit = None
    outdir = HERE
    for i, a in enumerate(argv):
        if a == "--limit":
            limit = int(argv[i + 1])
        if a == "--out":
            outdir = argv[i + 1]
    cases = build(limit)
    emit(cases, os.path.join(outdir, "sem.S"))
    with open(os.path.join(outdir, "expected.txt"), "w") as fh:
        fh.write("".join("1" if c["exp"] else "0" for c in cases))
    with open(os.path.join(outdir, "cases.txt"), "w") as fh:
        for c in cases:
            fh.write("%d %d %d %d %d %d %d %d %d %d %d %d\n" % (
                c["store"], c["mop"], c["lumop"], c["width"], c["nf"], c["vm"],
                c["fam"], c["vsew"], c["vlmul"], c["rv"], c["ri"], int(c["exp"])))
    sys.stderr.write("gen_rvv_mem_qemu: %d cases, %d expect a rejection\n" %
                     (len(cases), sum(1 for c in cases if c["exp"])))


if __name__ == "__main__":
    main(sys.argv[1:])
