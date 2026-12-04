import io, sys
P = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/rvv/rtl/aq_rvv_lsu_seq.v"
s = io.open(P).read()
good = "    wire   stage_mine = stage_busy && (stage_tag == beat_no);\n"
bad  = "    wire   stage_mine = stage_busy;  // NEGATIVE CONTROL: occupancy, not identity\n"
if sys.argv[1] == "bad":
    assert s.count(good) == 1
    s = s.replace(good, bad)
else:
    assert s.count(bad) == 1
    s = s.replace(bad, good)
io.open(P, "w").write(s)
print("stage_mine:", sys.argv[1])
