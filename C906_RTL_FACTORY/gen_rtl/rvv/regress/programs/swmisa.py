import io, os, sys
# ISA capability switch, parallel to sw.py/swu.py/swv.py.
# The committed default is OFF: rvv_misa_vector = 1'b0, misa.V reads 0,
# all vector opcodes and vector CSRs trap, and mstatus/sstatus.VS is
# read-only Off.  "on" enables the experimental RVV subset and drives
# misa.V for the V-enabled Linux/context experiments.
p = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                 "..", "..", "..", "cpu", "rtl", "aq_core.v")
p = os.path.normpath(p)
s = io.open(p).read()
off = "assign rvv_misa_vector = 1'b0;"
on  = "assign rvv_misa_vector = 1'b1; // LOCAL EXPERIMENT"
if sys.argv[1] == "on":
    assert s.count(off) == 1
    s = s.replace(off, on)
else:
    assert s.count(on) == 1
    s = s.replace(on, off)
io.open(p, "w").write(s)
print("misa vector switch", sys.argv[1])
