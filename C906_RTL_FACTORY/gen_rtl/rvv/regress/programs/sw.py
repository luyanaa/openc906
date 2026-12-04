import io, sys
p = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/cpu/rtl/aq_core.v"
s = io.open(p).read()
on  = "assign rvv_mem_via_lsu = 1'b1; // LOCAL EXPERIMENT"
off = "assign rvv_mem_via_lsu = 1'b0;"
if sys.argv[1] == "on":
    assert s.count(off) == 1
    s = s.replace(off, on)
else:
    assert s.count(on) == 1
    s = s.replace(on, off)
io.open(p, "w").write(s)
print("switch", sys.argv[1])
