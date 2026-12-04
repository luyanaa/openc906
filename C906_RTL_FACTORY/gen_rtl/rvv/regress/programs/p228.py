#!/usr/bin/env python3
# The create indication must be registered: taken combinationally from the DC it
# closes a loop (reply -> pipedown -> create -> st_vld -> vlsu_create_wdata_en ->
# dc_wdata_vld_final -> reply; Verilator: "Active region did not converge").
import io, re
ROOT = "/grid/openc906/C906_RTL_FACTORY/gen_rtl"

def patch(path, subs):
    p = ROOT + "/" + path
    s = io.open(p, encoding="utf-8").read()
    for old, new in subs:
        n = len(re.findall(old, s, re.M))
        assert n == 1, "%s: %d matches for %r" % (path, n, old[:80])
        s = re.sub(old, new, s, count=1, flags=re.M)
    io.open(p, "w", encoding="utf-8").write(s)
    print("patched", path, len(subs))

patch("lsu/rtl/aq_lsu_dc.v", [
    (r"^reg     \[7  :0\]  dc_stage_tag;\n",
     "reg     [7  :0]  dc_stage_tag;\nreg              dc_beat_create_q;\n"),
    (r"^assign dc_vlsu_beat_create = ag_dc_create_vld;\n",
     "assign dc_vlsu_beat_create = dc_beat_create_q;\n"
     "always@(posedge dc_dp_clk)\n"
     "  dc_beat_create_q <= ag_dc_create_vld;\n"),
])

patch("rvv/rtl/aq_rvv_lsu_seq.v", [
    (r"^    //   beat_create an access is being created this cycle\n",
     "    //   beat_create an access was created in the previous cycle\n"),
])

patch("rvv/tb/tb_aq_rvv_lsu_seq.v", [
    ("    reg  [7:0] stage_tag;\n",
     "    reg  [7:0] stage_tag;\n    reg  beat_create_q;\n"),
    ("        .beat_create (create_pulse),\n",
     "        .beat_create (beat_create_q),\n"),
    ("    always @(posedge clk) begin\n        st_vld_d <= st_vld;\n",
     "    always @(posedge clk) begin\n        beat_create_q <= create_pulse;\n        st_vld_d <= st_vld;\n"),
])
print("done")
