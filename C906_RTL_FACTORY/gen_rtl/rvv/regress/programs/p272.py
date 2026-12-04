p = "/home/yanlu/rvv_tmp/mk_fp.py"
s = open(p).read()
a = """p.append(addi(t0, x0, 0x2000)); p.append(csrs(x0, 0x300, t0))     # mstatus.FS = Initial"""
assert s.count(a) == 1
b = """if not os.environ.get("NOFS"):
    p.append(addi(t0, x0, 0x2000)); p.append(csrs(x0, 0x300, t0))  # mstatus.FS = Initial"""
s = s.replace(a, b)
open(p, "w").write(s)
print("p272 ok")
