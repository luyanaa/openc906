import io, os, sys
# A5 vector-FP enable experiment switch, parallel to swu.py.
# The committed default is OFF: vector FMUL/FMA uops trap illegal, exactly
# as before the A5 table rows existed.  "on" lets them enter the math
# engine for the differential battery.
p = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                 "..", "..", "..", "cpu", "rtl", "aq_core.v")
p = os.path.normpath(p)
s = io.open(p).read()
off = "assign rvv_vector_fp_ufma = 1'b0;"
on  = "assign rvv_vector_fp_ufma = 1'b1; // LOCAL EXPERIMENT"
if sys.argv[1] == "on":
    assert s.count(off) == 1
    s = s.replace(off, on)
else:
    assert s.count(on) == 1
    s = s.replace(on, off)
io.open(p, "w").write(s)
print("vector fp switch", sys.argv[1])
