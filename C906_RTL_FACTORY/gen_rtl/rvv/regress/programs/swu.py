import io, os, sys
# A4 scalar-FP cutover experiment switch, parallel to sw.py.
# The committed default is OFF: scalar single/double FMUL/FMA execute on
# the legacy vfmau pipe.  "on" routes them through the shared-kernel
# aq_rvv_scalar_fma unit (kernel client 1) for the equivalence battery.
p = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                 "..", "..", "..", "cpu", "rtl", "aq_core.v")
p = os.path.normpath(p)
s = io.open(p).read()
off = "assign rvv_scalar_fp_ufma = 1'b0;"
on  = "assign rvv_scalar_fp_ufma = 1'b1; // LOCAL EXPERIMENT"
if sys.argv[1] == "on":
    assert s.count(off) == 1
    s = s.replace(off, on)
else:
    assert s.count(on) == 1
    s = s.replace(on, off)
io.open(p, "w").write(s)
print("ufma switch", sys.argv[1])
