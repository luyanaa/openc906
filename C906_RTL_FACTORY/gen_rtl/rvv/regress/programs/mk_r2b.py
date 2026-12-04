#!/usr/bin/env python3
"""Assemble the RVV_R2b smoke program by hand (no RISC-V toolchain on the host).

Two things are being extended here:
  * the source is two 4-element groups (0x1000, 0x1010) and the destination too
    (0x2000, 0x2010), so the program has TWO CONSECUTIVE vector loads and two
    consecutive vector stores -- the case that used to wedge: the second access
    found the DC stage handed over without ever being empty, so it could not
    tell its own access from the previous one;
  * the checks read the second group as well.

The encoders are validated against the checked-in inst.pat before anything is
written (selftest), so a wrong encoding fails here and not in the simulation.
"""
import io
import os, sys

# ---- encoder -------------------------------------------------------------
def enc_i(op, rd, f3, rs1, imm):  return ((imm & 0xfff) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op
def addi(rd, rs1, imm):           return enc_i(0x13, rd, 0, rs1, imm)
def lw(rd, rs1, imm):             return enc_i(0x03, rd, 2, rs1, imm)
def lui(rd, imm20):               return ((imm20 & 0xfffff) << 12) | (rd << 7) | 0x37
def csrrs(rd, csr, rs1):          return (csr << 20) | (rs1 << 15) | (2 << 12) | (rd << 7) | 0x73
def sw(rs2, rs1, imm):            return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x23
def bne(rs1, rs2, off):
    o = off & 0x1fff
    return (((o >> 12) & 1) << 31) | (((o >> 5) & 0x3f) << 25) | (rs2 << 20) | (rs1 << 15) | (1 << 12) | (((o >> 1) & 0xf) << 8) | (((o >> 11) & 1) << 7) | 0x63
def jal(rd, off):                 # only "j ." (offset 0) is used
    return (((off & 0x1fffff) >> 1 & 0x3ff) << 21) | (((off >> 11) & 1) << 20) | (((off >> 12) & 0xff) << 12) | (rd << 7) | 0x6f
def vle32(vd, rs1):               # unit stride, mew=0, mop=00, vm=1, lumop=00000
    return (1 << 25) | (rs1 << 15) | (6 << 12) | (vd << 7) | 0x07
def vse32(vs3, rs1):
    return (1 << 25) | (rs1 << 15) | (6 << 12) | (vs3 << 7) | 0x27
def vadd_vi(vd, vs2, imm):        # OPIVI funct6=000000, vm=1
    return (1 << 25) | (vs2 << 20) | ((imm & 0x1f) << 15) | (3 << 12) | (vd << 7) | 0x57

VSETVLI_E32_M1 = 0x0d02f057        # vsetvli zero,t0,e32,m1,ta,ma (checked below)

x0, t0, t3, t4 = 0, 5, 28, 29
a0, a1, a2, a3, a4 = 10, 11, 12, 13, 14

def program():
    """Returns (words, labels) for the extended R2b program."""
    p = []
    def emit(w): p.append(w)
    emit(addi(t0, x0, 0x200))      # VS Initial
    emit(csrrs(x0, 0x300, t0))     # csrs mstatus, t0
    emit(lui(a0, 1))               # 0x1000  source group 0
    emit(lui(a1, 2))               # 0x2000  destination group 0
    emit(lui(a2, 3))               # 0x3000  signature
    emit(addi(a3, a0, 16))         # 0x1010  source group 1
    emit(addi(a4, a1, 16))         # 0x2010  destination group 1
    for i, v in enumerate([0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88]):
        emit(addi(t0, x0, v))
        emit(sw(t0, a0, 4 * i))
    emit(addi(t0, x0, 4))          # vl = 4
    emit(VSETVLI_E32_M1)
    emit(vle32(8, a0))             # vle32.v v8, (a0)
    emit(vle32(9, a3))             # vle32.v v9, (a3)   <- back to back
    emit(vadd_vi(8, 8, 1))
    emit(vadd_vi(9, 9, 1))
    emit(vse32(8, a1))             # vse32.v v8, (a1)
    # Progress markers: a scalar store right after each vector step says how far the
    # machine got.  sig word 0 = 0x0111 means the first vector store completed, word 1
    # = 0x0222 means the second one did, word 2 = the value a scalar load reads back
    # from the first destination.
    emit(addi(t4, x0, 0x111))
    emit(sw(t4, a2, 0))
    emit(lw(t3, a1, 0))
    emit(sw(t3, a2, 8))
    emit(vse32(9, a4))             # vse32.v v9, (a4)   <- back to back
    emit(addi(t4, x0, 0x222))
    emit(sw(t4, a2, 4))
    checks = [(a1, 0, 0x12), (a1, 4, 0x23), (a1, 8, 0x34), (a1, 12, 0x45),
              (a4, 0, 0x56), (a4, 4, 0x67), (a4, 8, 0x78), (a4, 12, 0x89)]
    # lw t3, off(base); li t4, value; bne t3, t4, fail
    fixups = []
    for base, off, val in checks:
        emit(lw(t3, base, off))
        emit(addi(t4, x0, val))
        fixups.append(len(p))
        emit(0)                    # bne t3, t4, fail
    # signature: every comparison passed.  0x5a5a does not fit in a 12-bit signed
    # immediate, so it has to be built as two instructions; emitting addi with it
    # silently sign-extends it into 0xfffffa5a and no run can ever match the tb.
    emit(lui(t4, 0x6))             # 0x5a5a = (0x6 << 12) + (-0x5a6)
    emit(addi(t4, t4, -0x5a6))
    emit(sw(t4, a2, 0))
    pass_at = len(p)
    emit(jal(x0, 0))               # pass: j .
    fail_at = len(p)
    emit(lui(t4, 0x1))             # 0x0bad = (0x1 << 12) + (-0x453)
    emit(addi(t4, t4, -0x453))
    emit(sw(t4, a2, 0))
    emit(jal(x0, 0))               # fail: j .
    for i in fixups:
        p[i] = bne(t3, t4, (fail_at - i) * 4)
    return p, pass_at, fail_at

def pat_bytes(words):
    return "\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in words) + "\n"

def selftest(old_pat):
    """Re-create the words this test file had before the extension and compare."""
    p = []
    p.append(addi(t0, x0, 0x200)); p.append(csrrs(x0, 0x300, t0))
    p.append(lui(a0, 1)); p.append(lui(a1, 2)); p.append(lui(a2, 3))
    for i, v in enumerate([0x11, 0x22, 0x33, 0x44]):
        p.append(addi(t0, x0, v)); p.append(sw(t0, a0, 4 * i))
    p.append(addi(t0, x0, 4)); p.append(VSETVLI_E32_M1)
    p.append(vle32(8, a0)); p.append(vadd_vi(8, 8, 1)); p.append(vse32(8, a1))
    old = [int.from_bytes(bytes.fromhex(s.strip()), "little") for s in old_pat.split("\n") if s.strip()]
    n = len(p)
    assert old[:n] == p, "encoder selftest failed:\n%s\n%s" % (
        "\n".join("%08x" % w for w in p), "\n".join("%08x" % w for w in old[:n]))
    # the checks and the tail were hand written before; compare the parts we model
    assert old[n] == lw(t3, a1, 0) and old[n + 1] == addi(t4, x0, 0x12), "check tail"
    # The checked-in program spells its failure branches as `bne t3,t4,.` -- a
    # self loop, offset 0, i.e. a hang rather than a signature -- so that is what
    # the encoder has to reproduce here.
    assert old[n + 2] == bne(t3, t4, 0), "branch encoding at word %d: %08x want %08x" % (
        n + 2, old[n + 2], bne(t3, t4, 0))
    # and a non-zero offset has to survive the round trip, since the new program
    # branches to its `fail` label
    for off in (4, 8, 20, 56, 128, -4, -64):
        w = bne(t3, t4, off)
        imm = (((w >> 31) & 1) << 12) | (((w >> 25) & 0x3f) << 5) | \
              (((w >> 8) & 0xf) << 1) | (((w >> 7) & 1) << 11)
        if imm & 0x1000:
            imm -= 0x2000
        assert imm == off, "bne offset %d decoded as %d" % (off, imm)
    print("selftest: %d words reproduced exactly, branch offsets round trip" % n)

old = io.open(sys.argv[1]).read()
if not os.environ.get("NOSELFTEST"):
    selftest(old)
words, pass_at, fail_at = program()
out = pat_bytes(words)
io.open(sys.argv[2], "w").write(out)
print("wrote %s: %d words (pass at %d, fail at %d)" % (sys.argv[2], len(words), pass_at, fail_at))
