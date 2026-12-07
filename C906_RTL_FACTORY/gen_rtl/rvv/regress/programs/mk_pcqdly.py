#!/usr/bin/env python3
"""Worklist item 2: the bju_pcgen_pc / bju_pcgen_pc_q redirect window, measured.

The landed mux (aq_iu_bju.v:488-492) selects bju_pcgen_pc_q for a conditional
branch's AG base only when the redirect fires with rtu_iu_ex1_cmplt low, on the
theory that the branch's own counter tick has already folded by then.  Two
questions the recon (r2b_investigation_map.md, status after 2dm) left open and
this generator measures per flavor x delay x vec:

  1. which redirect shapes actually reach the cmplt=0 arm and what pc/pc_q hold
     there.  pc_q is one raw clock behind pc (aq_iu_bju.v:482-486), and tb.v
     +RVV_DBG84 prints pc every cycle, so pc_q at any probe line is the pc on
     the previous P8 line; +RVV_DBG88 prints the redirect itself.
  2. the paths the mux does not cover: AUIPC's adder (bju_ag_use_pc with the
     mux condition false), the jal/jalr link value (bju_inc_pc_wb_data), and
     the EPC/mtval source (iu_cp0_ex1_cur_pc / iu_rtu_ex1_cur_pc), all of
     which read the raw counter.

The signature window is the r2b dump (tb.v "R2B sig 3000"), 16 bytes at
0x3000.  The mux-covered flavors store the landing bitmask at 0x3004
(15 = nothing skipped = exact landing); the uncovered flavors store the
measured value there instead.  Every completing path also stores 0x5a5a at
0x3000 (or, for epc, the mcause) so "did not redirect" stays distinguishable.

usage: mk_pcqdly.py <out.pat> <flavor> [delay] [vec]
  flavor: br | rvc | auipc | jal | jalr | epc
  delay : 0|1|2|4|8 ticks immediately before the redirect instruction
          (br/auipc/jal/jalr/epc: addi t5; rvc: c.addi t5 -- odd rvc delays
          get one c.nop so the 32-bit words stay 4-aligned, so the effective
          2-byte tick count is the delay rounded up to even)
  vec   : 0 no vector traffic
          1 vle8/vadd.vi/vse8 + FENCE (ordered; the fence forces the store to
            complete before the redirect issues)
          2 vle8/vadd.vi/vse8 with no fence -- the 2cb drift shape: the store
            completes while the redirect instruction sits in EX1, folding the
            counter past it
"""
import io
import sys


def enc_i(op, rd, f3, rs1, imm):
    return ((imm & 0xfff) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op
def addi(rd, rs1, imm):
    return enc_i(0x13, rd, 0, rs1, imm)
def lui(rd, imm20):
    return ((imm20 & 0xfffff) << 12) | (rd << 7) | 0x37
def auipc(rd, imm20):
    return ((imm20 & 0xfffff) << 12) | (rd << 7) | 0x17
def sw(rs2, rs1, imm):
    return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x23
def bne(rs1, rs2, off):
    o = off & 0x1fff
    return (((o >> 12) & 1) << 31) | (((o >> 5) & 0x3f) << 25) | (rs2 << 20) | (rs1 << 15) | (1 << 12) | (((o >> 1) & 0xf) << 8) | (((o >> 11) & 1) << 7) | 0x63
def jal(rd, off=0):
    o = off & 0x1fffff
    return (((o >> 20) & 1) << 31) | (((o >> 1) & 0x3ff) << 21) | (((o >> 11) & 1) << 20) | (((o >> 12) & 0xff) << 12) | (rd << 7) | 0x6f
def jalr(rd, rs1, imm=0):
    return enc_i(0x67, rd, 0, rs1, imm)
def csrr(rd, csr):
    return enc_i(0x73, rd, 2, 0, csr)
def csrw(csr, rs1):
    return enc_i(0x73, 0, 1, rs1, csr)
def vle8(vd, rs1):
    return (1 << 25) | (rs1 << 15) | (0 << 12) | (vd << 7) | 0x07
def vse8(vs3, rs1):
    return (1 << 25) | (rs1 << 15) | (0 << 12) | (vs3 << 7) | 0x27
def vadd_vi(vd, vs2, imm):
    return (1 << 25) | (vs2 << 20) | ((imm & 0x1f) << 15) | (3 << 12) | (vd << 7) | 0x57
def vsetvli(rd, rs1, vtype):
    return ((vtype & 0x7ff) << 20) | (rs1 << 15) | (7 << 12) | (rd << 7) | 0x57
def vt(sew_l2, lmul=0, ta=1, ma=1):
    return (ma << 7) | (ta << 6) | ((sew_l2 & 3) << 3) | (lmul & 7)

CSRS_MSTATUS_T0 = 0x3002a073     # csrs mstatus, t0 -- proven word, every mk_*
FENCE_IORW = 0x0ff0000f
MRET = 0x30200073
ILLEGAL = 0x00000000             # the zerobad1 convention: one word, mepc+4 returns clean
MSTATUS, MTVEC, MEPC, MCAUSE, MTVAL = 0x300, 0x305, 0x341, 0x342, 0x343

# RVC, CI format only -- no offset-scrambled CJ/CB encodings in this set, so
# every halfword here is verifiable by inspection against the ISA manual.
C_NOP = 0x0001
def c_addi(rd, imm):
    assert imm != 0 and -32 <= imm < 32
    i = imm & 0x3f
    return (((i >> 5) & 1) << 12) | (rd << 7) | ((i & 0x1f) << 2) | 0x1

# Encoder self-test (the 2dj lesson): pin every encoder this file adds against
# a canonical word before anything is emitted.
assert c_addi(2, 1) == 0x0105      # c.addi sp, 1
assert auipc(2, 0) == 0x0117       # auipc sp, 0
assert jalr(1, 10, 0) == 0x000500E7   # jalr ra, 0(a0)
assert csrr(5, 0x341) == 0x341022f3   # the 2dj pins
assert csrw(0x305, 28) == 0x305e1073

x0, t0, t1, t2, t3, t4, t5, t6 = 0, 5, 6, 7, 28, 29, 30, 31
a0, a1, a2 = 10, 11, 12
PAD = 28    # push the redirect past the +RVV_DBG84 arm (retire_pc >= 0x90)


class Prog:
    """Byte-accurate program image: 32-bit words and 2-byte RVC halfwords."""
    def __init__(self):
        self.buf = bytearray()
    def w(self, word):
        assert len(self.buf) % 4 == 0
        self.buf.extend(word.to_bytes(4, "little"))
    def h(self, half):
        assert len(self.buf) % 2 == 0
        self.buf.extend(half.to_bytes(2, "little"))
    def align(self):
        if len(self.buf) % 4:
            self.h(C_NOP)
    def patch(self, off, word):
        assert off % 4 == 0
        self.buf[off:off + 4] = word.to_bytes(4, "little")
    def pc(self):
        return len(self.buf)


def li(p, rd, val):
    hi = ((val + 0x800) >> 12) & 0xfffff
    lo = val - (hi << 12)
    p.w(lui(rd, hi))
    p.w(addi(rd, rd, lo))


def bitmask_tail(p):
    """The landing-precision probe: four weighted adds, the bitmask store,
    the 0x5a5a entry mark, and the park.  0x3004 = 15 when nothing skipped."""
    for b in (1, 2, 4, 8):
        p.w(addi(t2, t2, b))
    p.w(sw(t2, a2, 4))
    li(p, t4, 0x5a5a)
    p.w(sw(t4, a2, 0))
    p.w(jal(x0, 0))


def build(flavor, delay, vec):
    p = Prog()
    info = {"flavor": flavor, "delay": delay, "vec": vec}
    p.w(addi(t0, x0, 0x200))        # VS Initial
    p.w(CSRS_MSTATUS_T0)
    p.w(lui(a0, 1))                 # 0x1000
    p.w(lui(a1, 2))                 # 0x2000
    p.w(lui(a2, 3))                 # 0x3000
    p.w(addi(t0, x0, 16))
    p.w(vsetvli(x0, t0, vt(0, 0)))  # e8/m1 -- trips vset_dirty_seen
    li(p, t3, 0x111)                # preloaded compare sources, never equal
    li(p, t4, 0x222)
    p.w(addi(t2, x0, 0))            # accumulator
    if flavor == "jalr":
        info["t6_slot"] = p.pc()    # the jalr target register, patched below
        p.w(0)
        p.w(0)
    for _ in range(PAD):
        p.w(addi(t5, t5, 1))
    if flavor == "epc":
        li(p, t1, 0xbad0)
        p.w(sw(t1, a2, 0))          # sentinel: "did not trap" until proven
        info["mtvec_slot"] = p.pc()
        p.w(0)
        p.w(0)
        p.w(0)                      # lui/addi/csrw mtvec, patched below
    if vec:
        p.w(vle8(8, a0))
        p.w(vadd_vi(8, 8, 1))
        p.w(vse8(8, a1))
        if vec == 1:
            p.w(FENCE_IORW)
    for _ in range(delay):
        if flavor == "rvc":
            p.h(c_addi(t5, 1))
        else:
            p.w(addi(t5, t5, 1))
    p.align()

    if flavor in ("br", "rvc"):
        br_pc = p.pc()
        p.w(0)                              # bne t3,t4 -> target
        p.w(addi(t4, x0, 0xb1))             # fall-through marker
        p.w(sw(t4, a2, 4))
        p.w(jal(x0, 0))                     # park: not-taken path
        tgt = p.pc()
        bitmask_tail(p)
        p.patch(br_pc, bne(t3, t4, tgt - br_pc))
        info["redirect_pc"] = br_pc
        info["target_pc"] = tgt
        info["expect"] = "0x3000=00005a5a 0x3004=0000000f (exact landing)"
    elif flavor == "auipc":
        au_pc = p.pc()
        p.w(auipc(t3, 0))
        p.w(sw(t3, a2, 4))                  # the raw-counter adder's result
        li(p, t4, 0x5a5a)
        p.w(sw(t4, a2, 0))
        p.w(jal(x0, 0))
        info["redirect_pc"] = au_pc
        info["expect"] = "0x3000=00005a5a 0x3004=0x%03x (the auipc's own pc)" % au_pc
    elif flavor == "jal":
        j_pc = p.pc()
        p.w(0)                              # jal t3 -> target
        p.w(addi(t4, x0, 0xb2))             # dead zone: landing at +4 marks 0xb2
        p.w(sw(t4, a2, 4))
        p.w(jal(x0, 0))
        tgt = p.pc()
        p.w(sw(t3, a2, 8))                  # the link value = j_pc + 4
        bitmask_tail(p)
        p.patch(j_pc, jal(t3, tgt - j_pc))
        info["redirect_pc"] = j_pc
        info["target_pc"] = tgt
        info["expect"] = ("0x3000=00005a5a 0x3004=0000000f 0x3008=0x%03x "
                          "(the jal pc+4 link)" % (j_pc + 4))
    elif flavor == "jalr":
        jr_pc = p.pc()
        p.w(jalr(t3, t6, 0))                # register target: counter-immune
        p.w(addi(t4, x0, 0xb3))             # dead zone (target comes from t6)
        p.w(sw(t4, a2, 4))
        p.w(jal(x0, 0))
        tgt = p.pc()
        p.w(sw(t3, a2, 8))                  # the link value = jr_pc + 4
        bitmask_tail(p)
        hi = ((tgt + 0x800) >> 12) & 0xfffff
        lo = tgt - (hi << 12)
        p.patch(info["t6_slot"], lui(t6, hi))
        p.patch(info["t6_slot"] + 4, addi(t6, t6, lo))
        info["redirect_pc"] = jr_pc
        info["target_pc"] = tgt
        info["expect"] = ("0x3000=00005a5a 0x3004=0000000f 0x3008=0x%03x "
                          "(the jalr pc+4 link)" % (jr_pc + 4))
    elif flavor == "epc":
        ill_pc = p.pc()
        p.w(ILLEGAL)
        li(p, t4, 0x7ac0)                   # end marker on the completing path
        p.w(sw(t4, a2, 12))
        p.w(jal(x0, 0))
        handler = p.pc()
        p.w(csrr(t0, MCAUSE))
        p.w(sw(t0, a2, 0))
        p.w(csrr(t0, MEPC))
        p.w(sw(t0, a2, 4))
        p.w(csrr(t0, MTVAL))
        p.w(sw(t0, a2, 8))
        p.w(csrr(t0, MEPC))
        p.w(addi(t0, t0, 4))
        p.w(csrw(MEPC, t0))
        p.w(MRET)
        p.patch(info["mtvec_slot"], lui(t1, 0))
        p.patch(info["mtvec_slot"] + 4, addi(t1, x0, handler))
        p.patch(info["mtvec_slot"] + 8, csrw(MTVEC, t1))
        info["redirect_pc"] = ill_pc
        info["handler_pc"] = handler
        # mtval for the all-zero illegal is the word itself: 0 (measured at v0;
        # the ill_pc here was a guess the v0 run falsified).
        info["expect"] = ("0x3000=00000002 0x3004=0x%03x (mepc = the illegal's "
                          "own pc) 0x3008=00000000 (mtval = the illegal word) "
                          "0x300c=00007ac0" % ill_pc)
    else:
        raise SystemExit("unknown flavor %r" % flavor)
    return p, info


def main():
    out = sys.argv[1]
    flavor = sys.argv[2]
    delay = int(sys.argv[3]) if len(sys.argv) > 3 else 0
    vec = int(sys.argv[4]) if len(sys.argv) > 4 else 0
    p, info = build(flavor, delay, vec)
    assert len(p.buf) % 4 == 0
    io.open(out, "w").write(
        "\n".join(p.buf[i:i + 4].hex() for i in range(0, len(p.buf), 4)) + "\n")
    print("wrote %s: %s delay=%d vec=%d bytes=%d redirect_pc=0x%03x"
          % (out, flavor, delay, vec, len(p.buf), info["redirect_pc"]))
    print("EXPECT %s" % info["expect"])


main()
