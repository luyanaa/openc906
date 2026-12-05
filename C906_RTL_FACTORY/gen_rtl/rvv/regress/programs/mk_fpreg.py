#!/usr/bin/env python3
"""Is the FP *register* path alive, separately from the FP memory path?

`mk_fpd.py` shows a scalar `flw` returning zero and a scalar `fsw`/`fsd` writing
nothing, with the switch off as well.  Before blaming memory, check that the FP
register file can carry a value at all: move a known constant into an FP
register with `fmv.w.x` and store it out with `fsw`.  If 0x3000 = 0x40600000 the
store path and the register file are fine and the load path is what is missing;
if it is 0, the register file or the store data port is not wired.

  usage: mk_fpreg.py <out.pat>
"""
import io
import sys

def enc_i(op, rd, f3, rs1, imm):  return ((imm & 0xfff) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op
def addi(rd, rs1, imm):           return enc_i(0x13, rd, 0, rs1, imm)
def lui(rd, imm20):               return ((imm20 & 0xfffff) << 12) | (rd << 7) | 0x37
def sw(rs2, rs1, imm):            return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x23
def jal(rd, off=0):
    o = off & 0x1fffff
    return (((o >> 20) & 1) << 31) | (((o >> 1) & 0x3ff) << 21) | (((o >> 11) & 1) << 20) | (((o >> 12) & 0xff) << 12) | (rd << 7) | 0x6f
def vsetvli(rd, rs1, vtype):      return ((vtype & 0x7ff) << 20) | (rs1 << 15) | (7 << 12) | (rd << 7) | 0x57
def vt(sew_l2, lmul=0, ta=1, ma=1):
    return (ma << 7) | (ta << 6) | ((sew_l2 & 3) << 3) | (lmul & 7)
def fsw(rs2, rs1, imm):           return (((imm & 0xfff) >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 0x1f) << 7) | 0x23
def fmv_w_x(fd, rs1):             return (0x78 << 25) | (0 << 20) | (rs1 << 15) | (0 << 12) | (fd << 7) | 0x53
def fmv_x_w(rd, fs1):             return (0x70 << 25) | (0 << 20) | (fs1 << 15) | (0 << 12) | (rd << 7) | 0x53

FENCE_IORW = 0x0ff0000f
x0, t0, t1, t3 = 0, 5, 6, 28
a2 = 12


def li(p, rd, val):
    hi = ((val + 0x800) >> 12) & 0xfffff
    lo = val - (hi << 12)
    p.append(lui(rd, hi))
    p.append(addi(rd, rd, lo))


p = []
emit = p.append
li(p, t0, 0x6200)
emit(0x3002a073)
emit(addi(t0, x0, 16))
emit(vsetvli(x0, t0, vt(0, 0)))
emit(lui(a2, 3))
li(p, t1, 0x40600000)            # 3.5f, as an integer bit pattern
mode = sys.argv[2] if len(sys.argv) > 2 else "mem"
emit(fmv_w_x(3, t1))             # f3 = 3.5f
if mode == "mem":
    emit(fsw(3, a2, 0))          # 0x3000 = 3.5f if the register and store path work
    emit(fmv_x_w(t3, 3))         # t3 = the same bits, back through the register file
    emit(sw(t3, a2, 4))          # 0x3004 = 0x40600000 too
else:
    # No FP memory access at all: the value only goes integer -> FP reg -> integer,
    # so the answer is about the register file and its byte lanes alone.
    emit(fmv_x_w(t3, 3))
    emit(sw(t3, a2, 0))
    li(p, t1, 0x00005a5a)
    emit(sw(t1, a2, 4))
emit(jal(x0, 0))

out = sys.argv[1]
io.open(out, "w").write("\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in p) + "\n")
print("wrote %s: %d words" % (out, len(p)))
