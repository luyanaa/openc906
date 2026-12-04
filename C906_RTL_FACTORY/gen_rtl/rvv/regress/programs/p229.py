import io
P = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/rvv/tb/tb_aq_rvv_lsu_seq.v"
s = io.open(P).read()
for old, new in [
    ("    reg  [7:0] stage_tag;\n", "    reg  [7:0] stage_tag;\n    reg  beat_create_q;\n"),
    ("        .beat_create (create_pulse),\n", "        .beat_create (beat_create_q),\n"),
    ("        st_vld_d <= st_vld;\n", "        beat_create_q <= create_pulse;\n        st_vld_d <= st_vld;\n"),
]:
    assert s.count(old) == 1, old
    s = s.replace(old, new)
io.open(P, "w").write(s)
print("tb patched")
