p = "/home/yanlu/rvv_tmp/mk_r2b.py"
s = open(p).read()
a = """old = io.open(sys.argv[1]).read()
selftest(old)"""
assert s.count(a) == 1, s.count(a)
b = """old = io.open(sys.argv[1]).read()
if not os.environ.get("NOSELFTEST"):
    selftest(old)"""
s = s.replace(a, b)
if "import os" not in s.split("def ")[0]:
    s = s.replace("import io", "import io\nimport os", 1)
open(p, "w").write(s)
print("p264 ok")
