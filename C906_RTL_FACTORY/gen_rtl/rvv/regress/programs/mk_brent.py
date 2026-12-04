#!/usr/bin/env python3
"""Exercise the saved-branch entry path, which no passing case reached (Step 2cj).

`mk_brskip.py` is the only program in the set that makes the BJU save a branch and
replay it (`bju_entry_vld`), and it is also the only one that fails on the target.
This generator makes the path reachable under control and observable through a
marker instead of through vector data.

  usage: mk_brent.py <out.pat> [gap] [warm] [vec] [ld]

  gap  -- independent instructions between the load and the dependent branch
  warm -- 1: loop the branch a few times first, so the BHT predicts taken and the
              entry pops without a redirect (guard case: the block head must still
              execute).
          0: single execution, direction predicted untaken, so the entry redirects
              and the saved target decides where fetch resumes.
  vec  -- 1: vector traffic (vle8/vadd/vse8 + fence) before the branch, to hold it
              longer; this is the shape mk_brskip.py has
  ld   -- 1: the dependent load reads the vector *destination* (0x2000), as
              mk_brskip.py does, instead of the vector source (0x1000)

Layout (labels; addresses are assigned by the count of emitted words):

    a0 = 0x1000 known word, a1 = 0x2000 vector dst, a2 = 0x3000 signature
    t4 = 0xdead (never equal)
  W: lw t3, 0(a0 or a1)           <- the branch depends on this
     [gap x addi]
     bne t3, t4, L1               <- taken
     li t2,0xbad ; sw t2,4(a2)    <- not-taken path, must never run
  L1: addi t0,t0,-1               <- block head: if it is skipped the loop cannot end
     bne t0, x0, W
     li t1,0x5a5a ; sw t1,0(a2)   <- success marker, after the loop
     jal x0, 0

Expected signature: 0x3000 = 0x00005a5a, 0x3004 = 0 (never written).  The harness
still ends in `RVV_R2B_FAIL dest=00 ...` because these programs do no vector store
into the compared destination; read the signature word, as for `br2`.
"""
import io
import sys

def enc_i(op, rd, f3, rs1, imm):  return ((imm & 0xfff) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op
def addi(rd, rs1, imm):           return enc_i(0x13, rd, 0, rs1, imm)
def lw(rd, rs1, imm):             return enc_i(0x03, rd, 2, rs1, imm)
def lui(rd, imm20):               return ((imm20 & 0xfffff) << 12) | (rd << 7) | 0x37
def sw(rs2, rs1, imm):            return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x23
def bne(rs1, rs2, off):
    o = off & 0x1fff
    return (((o >> 12) & 1) << 31) | (((o >> 5) & 0x3f) << 25) | (rs2 << 20) | (rs1 << 15) | (1 << 12) | (((o >> 1) & 0xf) << 8) | (((o >> 11) & 1) << 7) | 0x63
def jal(rd, off=0):
    o = off & 0x1fffff
    return (((o >> 20) & 1) << 31) | (((o >> 1) & 0x3ff) << 21) | (((o >> 11) & 1) << 20) | (((o >> 12) & 0xff) << 12) | (rd << 7) | 0x6f
def vle8(vd, rs1):                return (1 << 25) | (rs1 << 15) | (0 << 12) | (vd << 7) | 0x07
def vse8(vs3, rs1):               return (1 << 25) | (rs1 << 15) | (0 << 12) | (vs3 << 7) | 0x27
def vadd_vi(vd, vs2, imm):        return (1 << 25) | (vs2 << 20) | ((imm & 0x1f) << 15) | (3 << 12) | (vd << 7) | 0x57
def vsetvli(rd, rs1, vtype):      return ((vtype & 0x7ff) << 20) | (rs1 << 15) | (7 << 12) | (rd << 7) | 0x57

# RVV 1.0 vtype immediates: {vma, vta, vsew[1:0], -, vlmul[2:0]} in imm[7:0]
def vt(sew_l2, lmul=0, ta=1, ma=1):
    return (ma << 7) | (ta << 6) | ((sew_l2 & 3) << 3) | (lmul & 7)

FENCE_IORW = 0x0ff0000f
x0, t0, t1, t2, t3, t4, t5 = 0, 5, 6, 7, 28, 29, 30
a0, a1, a2 = 10, 11, 12


def li(p, rd, val):
    """lui + addi, with the usual 0x800 rounding on the low half."""
    hi = ((val + 0x800) >> 12) & 0xfffff
    lo = val - (hi << 12)
    p.append(lui(rd, hi))
    p.append(addi(rd, rd, lo))


def program(gap, warm, vec, ld):
    p = []
    emit = p.append
    emit(addi(t0, x0, 0x200))       # VS Initial
    emit(0x3002a073)                # csrs mstatus, t0
    emit(lui(a0, 1))                # 0x1000, known word
    emit(lui(a1, 2))                # 0x2000, vector destination
    emit(lui(a2, 3))                # 0x3000, signature
    emit(addi(t5, x0, 16))          # AVL = VLMAX for e8/m1
    emit(vsetvli(x0, t5, vt(0, 0))) # e8, m1, ta, ma
    li(p, t1, 0x03020100)
    emit(sw(t1, a0, 0))
    if vec:
        emit(vsetvli(x0, t5, vt(0, 0)))
        emit(vle8(8, a0))
        emit(vadd_vi(8, 8, 1))
        emit(vse8(8, a1))
        emit(FENCE_IORW)
    li(p, t4, 0x00000dead)          # compare value: never equal, so always taken
    li(p, t0, 4 if warm else 1)     # loop count

    w = len(p)
    emit(lw(t3, a1 if ld else a0, 0))
    for _ in range(gap):
        emit(addi(t5, t5, 1))
    f1 = len(p)
    emit(0)                         # bne t3, t4 -> L1
    li(p, t2, 0x00000bad)
    emit(sw(t2, a2, 4))             # not-taken path, must never run
    l1 = len(p)
    emit(addi(t0, t0, -1))          # block head
    f2 = len(p)
    emit(0)                         # bne t0, x0 -> W
    li(p, t1, 0x00005a5a)
    emit(sw(t1, a2, 0))             # success marker
    emit(jal(x0, 0))

    p[f1] = bne(t3, t4, (l1 - f1) * 4)
    p[f2] = bne(t0, x0, (w - f2) * 4)
    return p, w, l1


def arg(i, dflt):
    return int(sys.argv[i]) if len(sys.argv) > i else dflt


words, w, l1 = program(arg(2, 0), arg(3, 1), arg(4, 0), arg(5, 0))
out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in x.to_bytes(4, "little")) for x in words) + "\n")
print("wrote %s: %d words, W=0x%03x L1=0x%03x gap=%d warm=%d vec=%d ld=%d"
      % (out, len(words), w * 4, l1 * 4, arg(2, 0), arg(3, 1), arg(4, 0), arg(5, 0)))
