import io, os, sys

def enc_i(op, rd, f3, rs1, imm):
    return ((imm & 0xfff) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op
def enc_s(op, f3, rs1, rs2, imm):
    hi = (imm >> 5) & 0x7f
    lo = imm & 0x1f
    return (hi << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (lo << 7) | op
def enc_fp(rd, rs1, rs2, f7, rm=0):
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (rm << 12) | (rd << 7) | 0x53

x0 = 0; t0 = 5; t1 = 6; a0 = 10; a2 = 12
addi = lambda rd, rs1, imm: enc_i(0x13, rd, 0, rs1, imm)
lui  = lambda rd, imm20: ((imm20 & 0xfffff) << 12) | (rd << 7) | 0x37
csrs = lambda rd, csr, rs1: ((csr & 0xfff) << 20) | (rs1 << 15) | (2 << 12) | (rd << 7) | 0x73
sw   = lambda rs2, base, off: enc_s(0x23, 2, base, rs2, off)
sd   = lambda rs2, base, off: enc_s(0x23, 3, base, rs2, off)
ld   = lambda rd, base, off: enc_i(0x03, rd, 3, base, off)
fld  = lambda fr, base, off: enc_i(0x07, fr, 3, base, off)
fsd  = lambda fr, base, off: enc_s(0x27, 3, base, fr, off)
FADD_D, FSUB_D = 0x05, 0x05   # funct7[31:25] = 0000001 with fmt=01 -> 0000101
jal  = lambda rd, off: (((off >> 20) & 1) << 31) | (((off >> 1) & 0x3ff) << 21) | (1 << 20) \
                      | (((off >> 11) & 1) << 20) | (((off >> 12) & 0xff) << 12) | (rd << 7) | 0x6f

p = []
p.append(addi(t0, x0, 0x200)); p.append(csrs(x0, 0x300, t0))      # mstatus.VS = Initial
if not os.environ.get("NOFS"):
    p.append(addi(t0, x0, 0x2000)); p.append(csrs(x0, 0x300, t0))  # mstatus.FS = Initial
p.append(lui(a0, 1))          # 0x1000: the source doubles
p.append(lui(a2, 3))          # 0x3000: the tb's signature window
# 1.0 at 0x1000 (high word 0x3ff00000, low 0) and 2.0 at 0x1008 (0x40000000, 0)
p.append(lui(t1, 0x3ff00)); p.append(sw(t1, a0, 4)); p.append(sw(x0, a0, 0))
p.append(lui(t1, 0x40000)); p.append(sw(t1, a0, 12)); p.append(sw(x0, a0, 8))
# The tb checks an RVV vset retirement in its own smoke guard, so the program has to carry
# one; it is irrelevant to the float path.  It sits after the stores because that is where
# the working R2b program has it.
p.append(addi(t0, x0, 4)); p.append(0x0d02f057)   # vsetvli zero,t0,e32,m1,ta,ma
if os.environ.get("NOFP"):
    # Encoder/smoke check only: same stores, no floating point at all.
    p.append(sw(x0, a2, 0)); p.append(sw(x0, a2, 4))
else:
    p.append(fld(0, a0, 0))       # fld f0, 0(a0)
    p.append(fld(1, a0, 8))       # fld f1, 8(a0)
    p.append(enc_fp(2, 0, 1, FADD_D))   # fadd.d f2, f0, f1   -> 3.0
    p.append(fsd(2, a2, 0))       # fsd f2, 0(a2)          -> 0x4008000000000000
p.append(ld(t0, a0, 16))      # ld t0, 16(a0)          -> the ld after FP stores
p.append(sd(t0, a2, 16))      # keep it observable-ish
p.append(jal(x0, 0))          # park

print("words: %d" % len(p))
for w in p:
    print("%08x" % w)
out = "\n".join("".join("%02x" % b for b in w.to_bytes(4, "little")) for w in p) + "\n"
io.open(sys.argv[1], "w").write(out)
print("wrote", sys.argv[1])
