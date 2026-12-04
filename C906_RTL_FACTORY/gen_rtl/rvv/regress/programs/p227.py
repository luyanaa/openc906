import io
P = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/rvv/tb/tb_aq_rvv_lsu_seq.v"
s = io.open(P).read()
subs = [
    ("    reg  create_pulse, stage_busy;\n    reg  [7:0] stage_tag;\n",
     "    reg  create_pulse, stage_busy;\n    reg  [7:0] stage_tag;\n"),
    ("        .beat_tag (beat_tag), .stage_tag (stage_tag),\n",
     "        .beat_tag (beat_tag), .stage_tag (stage_tag),\n"
     "        .beat_create (create_pulse),\n"),
    ("    wire      take = st_vld && stage_busy && !take_q;\n",
     "    wire      take = st_vld && stage_busy && !take_q;\n"),
]
for old, new in subs:
    assert s.count(old) == 1, old
    s = s.replace(old, new)
io.open(P, "w").write(s)
print("tb: beat_create tied to the tb's create pulse")
