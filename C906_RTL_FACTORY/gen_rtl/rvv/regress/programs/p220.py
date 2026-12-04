import io
P = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/rvv/tb/tb_aq_rvv_lsu_seq.v"
s = io.open(P, encoding="utf-8").read()
for old, new in [
    ("            stage_busy = 1'b0; stage_cnt = 2'd0; take_q = 1'b0; beat_disp = 1'b0;\n",
     "            stage_busy = 1'b0; stage_cnt = 2'd0; take_q = 1'b0; create_pulse = 1'b0;\n"
     "            stage_tag = 8'hff;\n"),
    ("        stage_busy = 0; stage_cnt = 0; take_q = 0; beat_disp = 0;\n",
     "        stage_busy = 0; stage_cnt = 0; take_q = 0; create_pulse = 0; stage_tag = 8'hff;\n"),
]:
    assert s.count(old) == 1, old
    s = s.replace(old, new)
io.open(P, "w", encoding="utf-8").write(s)
print("ok")
