import io
p = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/rvv/tb/tb_aq_rvv_lsu_seq.v"
s = io.open(p).read()
old = "stage_tag    <= beat_tag;"
assert s.count(old) == 1
io.open(p, "w").write(s.replace(old, "stage_tag    <= beat_tag ^ 8'h01;"))
print("neg applied")
