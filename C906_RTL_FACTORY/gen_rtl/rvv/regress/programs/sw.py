import io, os, sys
# Since 2dp the committed default is ON: rvv_mem_via_lsu = 1'b1, the vector
# sequencer owns the vector side of the LSU.  "off" flips the tree to the
# stock 0.7.1 VPU path for an experiment build; "on" restores the default.
# Builds can also override RVV_MEM_VIA_LSU without editing source via b.sh.
p = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                 "..", "..", "..", "cpu", "rtl", "aq_core.v")
p = os.path.normpath(p)
s = io.open(p).read()
on  = "`define RVV_MEM_VIA_LSU 1"
off = "`define RVV_MEM_VIA_LSU 0"
if sys.argv[1] == "off":
    assert s.count(on) == 1
    s = s.replace(on, off)
else:
    assert s.count(off) == 1
    s = s.replace(off, on)
io.open(p, "w").write(s)
print("switch", sys.argv[1])
