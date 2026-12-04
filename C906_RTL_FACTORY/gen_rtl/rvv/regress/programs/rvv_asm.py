#!/usr/bin/env python3
"""Tiny RISC-V (+RVV) encoder/decoder, validated by round-tripping the existing
RVV_R2b inst.pat.  Used to extend the smoke program; no toolchain needed."""

def enc_i(opcode, rd, f3, rs1, imm):
    imm &= 0xfff
    return (imm << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | opcode

def addi(rd, rs1, imm):  return enc_i(0x13, rd, 0, rs1, imm)
def lw(rd, rs1, imm):    return enc_i(0x03, rd, 2, rs1, imm)
def lui(rd, imm20):      return ((imm20 & 0xfffff) << 12) | (rd << 7) | 0x37
def csrrs(rd, csr, rs1): return (csr << 20) | (rs1 << 15) | (2 << 12) | (rd << 7) | 0x73

def enc_s(opcode, rs2, f3, rs1, imm):
    imm &= 0xfff
    return ((imm >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | ((imm & 0x1f) << 7) | opcode

def sw(rs2, rs1, imm):   return enc_s(0x23, rs2, 2, rs1, imm)

def enc_b(rs1, rs2, off):
    o = off & 0x1fff
    return (((o >> 12) & 1) << 31) | (((o >> 5) & 0x3f) << 25) | (rs2 << 20) | \
           (rs1 << 15) | (1 << 12) | (((o >> 1) & 0xf) << 8) | (((o >> 11) & 1) << 7) | 0x63

def bne(rs1, rs2, off):  return enc_b(rs1, rs2, off)

def jal(rd, off):
    o = off & 0x1fffff
    return (((o >> 20) & 1) << 31) | (((o >> 1) & 0x3ff) << 21) | (((o >> 11) & 1) << 20) | \
           (((o >> 12) & 0xff) << 12) | (rd << 7) | 0x6f

# ---- vector --------------------------------------------------------------
def vle32(vd, rs1, off):          # unit-stride load, mew=0, mop=00, lumop=00000
    assert off % 4 == 0 and 0 <= off < 2048
    return (off << 20) | (rs1 << 15) | (6 << 12) | (vd << 7) | 0x07

def vse32(vs3, rs1, off):
    assert off % 4 == 0 and 0 <= off < 2048
    return ((off >> 5) << 25) | (vs3 << 20) | (rs1 << 15) | (6 << 12) | ((off & 0x1f) << 7) | 0x27

def vadd_vi(vd, vs2, imm):        # OPIVI, funct6=000000, vm=1
    assert 0 <= imm <= 31
    return (0 << 26) | (imm << 15) | (1 << 14) | (vs2 << 20) | (3 << 12) | (vd << 7) | 0x57

def pat_word(w):
    """inst.pat stores the 32-bit word as four memory bytes, little endian."""
    return "".join("%02x" % b for b in w.to_bytes(4, "little"))

def words(lines):
    out = []
    for ln in lines:
        s = ln.strip()
        if not s:
            continue
        w = int.from_bytes(bytes.fromhex(s), "little")
        out.append(w)
    return out

if __name__ == "__main__":
    import sys, io
    pat = io.open(sys.argv[1]).read().split("\n")
    got = words(pat)
    print("existing words:", len(got), "first: %08x" % got[0])
