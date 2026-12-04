import io
p = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = io.open(p, encoding="utf-8").read()
OLD = "  else if (vlsu_vs_start && !vsplit_busy)\n    vs_base_r[63:0] <= ag_src0_data[63:0];"
assert s.count(OLD) == 1, "anchor %d" % s.count(OLD)
s = s.replace(OLD, """  else if (vlsu_vs_start && !vec_acc_vld)
    vs_base_r[63:0] <= ag_src0_data[63:0];""", 1)
OLD2 = """// cycle.  Measured (Step 2bj): with a per-cycle condition on vsplit_busy/vec_rb the
// first beat was right and the second lost; with vec_acc_vld both beats take the
// same path."""
assert s.count(OLD2) == 1, "anchor2 %d" % s.count(OLD2)
s = s.replace(OLD2, """// cycle.  Measured (Step 2bj): with a per-cycle condition on vsplit_busy/vec_rb the
// first beat was right and the second lost; with vec_acc_vld both beats take the
// same path.  The latch itself must load once per access, on the first cycle the
// slot owns one (!vec_acc_vld): keyed on !vsplit_busy instead it is overwritten by
// the *next* access while this walk is still running, which put the first store's
// data at 0x2010.""", 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
