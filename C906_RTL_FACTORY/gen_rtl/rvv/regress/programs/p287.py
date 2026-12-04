import io
p = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/cpu/rtl/aq_core.v"
s = io.open(p, encoding="utf-8").read()
OLD = "assign rvv_mem_via_lsu = 1'b1; // LOCAL EXPERIMENT\n"
assert s.count(OLD) == 1, "anchor %d" % s.count(OLD)
s = s.replace(OLD, "assign rvv_mem_via_lsu = 1'b0;\n", 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
