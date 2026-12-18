import io, os, sys
# Since 2dp the committed default is ON: rvv_mem_via_lsu = 1'b1, the vector
# sequencer owns the vector side of the LSU.  "off" flips the tree to the
# stock 0.7.1 VPU path for an experiment build; "on" restores the default.
# b.sh labels the build sw0/sw1 by grepping the assign line, comment aside.
p = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                 "..", "..", "..", "cpu", "rtl", "aq_core.v")
p = os.path.normpath(p)
s = io.open(p).read()
on  = "assign rvv_mem_via_lsu = 1'b1;"
off = "assign rvv_mem_via_lsu = 1'b0; // LOCAL EXPERIMENT"
if sys.argv[1] == "off":
    assert s.count(on) == 1
    s = s.replace(on, off)
else:
    assert s.count(off) == 1
    s = s.replace(off, on)
io.open(p, "w").write(s)
print("switch", sys.argv[1])
