p = "/home/yanlu/rvv_tmp/mk_fp.py"
s = open(p).read()
# move the vset after the stores, exactly like the working R2b program does
a = """# The tb checks an RVV vset retirement in its own smoke guard, so the FP program has to
# carry one; it is irrelevant to the float path under test.
p.append(addi(t0, x0, 4)); p.append(0x0d02f057)   # vsetvli zero,t0,e32,m1,ta,ma
p.append(lui(a0, 1))          # 0x1000: the source doubles"""
assert s.count(a) == 1
b = """p.append(lui(a0, 1))          # 0x1000: the source doubles"""
s = s.replace(a, b)
a2 = """if os.environ.get("NOFP"):"""
assert s.count(a2) == 1
b2 = """# The tb checks an RVV vset retirement in its own smoke guard, so the program has to carry
# one; it is irrelevant to the float path.  It sits after the stores because that is where
# the working R2b program has it.
p.append(addi(t0, x0, 4)); p.append(0x0d02f057)   # vsetvli zero,t0,e32,m1,ta,ma
if os.environ.get("NOFP"):"""
s = s.replace(a2, b2)
open(p, "w").write(s)
print("p273 ok")
