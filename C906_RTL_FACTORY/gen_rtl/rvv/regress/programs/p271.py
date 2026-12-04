p = "/home/yanlu/rvv_tmp/mk_fp.py"
s = open(p).read()
a = """p.append(fld(0, a0, 0))       # fld f0, 0(a0)
p.append(fld(1, a0, 8))       # fld f1, 8(a0)
p.append(enc_fp(2, 0, 1, FADD_D))   # fadd.d f2, f0, f1   -> 3.0
p.append(fsd(2, a2, 0))       # fsd f2, 0(a2)          -> 0x4008000000000000"""
assert s.count(a) == 1
b = """if os.environ.get("NOFP"):
    # Encoder/smoke check only: same stores, no floating point at all.
    p.append(sw(x0, a2, 0)); p.append(sw(x0, a2, 4))
else:
    p.append(fld(0, a0, 0))       # fld f0, 0(a0)
    p.append(fld(1, a0, 8))       # fld f1, 8(a0)
    p.append(enc_fp(2, 0, 1, FADD_D))   # fadd.d f2, f0, f1   -> 3.0
    p.append(fsd(2, a2, 0))       # fsd f2, 0(a2)          -> 0x4008000000000000"""
s = s.replace(a, b)
if "import os" not in s:
    s = s.replace("import io, sys", "import io, os, sys", 1)
open(p, "w").write(s)
print("p271 ok")
