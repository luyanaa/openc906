#!/usr/bin/env python3
# The vector store's data has to land in the cycle *after* its access is created:
# the DC clears dc_wdata_vld on every create (aq_lsu_dc.v:1592, "<= !ag_vfls"),
# so data taken in the create cycle is thrown away -- measured: a vse32.v whose
# first beat was created and taken in the same cycle wedged, dc_wdata_vld=0 for
# ever, dc_st_reply=1 in a two-state loop and the stage holding pa=2000.
# So the create is reported to the sequencer and it waits a cycle for it.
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
    (r"^  dc_vlsu_stage_tag,\n", "  dc_vlsu_stage_tag,\n  dc_vlsu_beat_create,\n"),
    (r"^output  \[7  :0\]  dc_vlsu_stage_tag;\n",
     "output  [7  :0]  dc_vlsu_stage_tag;\noutput           dc_vlsu_beat_create;\n"),
    (r"^assign dc_vlsu_stage_tag  = dc_stage_tag;\n",
     "assign dc_vlsu_stage_tag  = dc_stage_tag;\n"
     "// An access is being created this cycle: the cycle in which dc_wdata_vld is\n"
     "// cleared, so the vector store must not offer its data in it.\n"
     "assign dc_vlsu_beat_create = ag_dc_create_vld;\n"),
])

patch("lsu/rtl/aq_lsu_top.v", [
    (r"^  vlsu_stage_tag,\n", "  vlsu_stage_tag,\n  vlsu_beat_create,\n"),
    (r"^output  \[7  :0\]  vlsu_stage_tag;             // identity of the access in the stage\n",
     "output  [7  :0]  vlsu_stage_tag;             // identity of the access in the stage\n"
     "output           vlsu_beat_create;           // an access is being created this cycle\n"),
    (r"^wire    \[7  :0\]  dc_vlsu_stage_tag;\n",
     "wire    [7  :0]  dc_vlsu_stage_tag;\nwire             dc_vlsu_beat_create;\n"),
    (r"^assign vlsu_stage_tag      = dc_vlsu_stage_tag;\n",
     "assign vlsu_stage_tag      = dc_vlsu_stage_tag;\n"
     "assign vlsu_beat_create    = dc_vlsu_beat_create;\n"),
    (r"^  \.dc_vlsu_stage_tag           \(dc_vlsu_stage_tag          \),\n",
     "  .dc_vlsu_stage_tag           (dc_vlsu_stage_tag          ),\n"
     "  .dc_vlsu_beat_create         (dc_vlsu_beat_create        ),\n"),
])

patch("cpu/rtl/aq_core.v", [
    (r"^wire    \[7  :0\]  rvv_seq_stage_tag;\n",
     "wire    [7  :0]  rvv_seq_stage_tag;\nwire             rvv_seq_beat_create;\n"),
    (r"^  \.vlsu_stage_tag               \(rvv_seq_stage_tag           \),\n",
     "  .vlsu_stage_tag               (rvv_seq_stage_tag           ),\n"
     "  .vlsu_beat_create             (rvv_seq_beat_create         ),\n"),
    (r"^    \.stage_tag            \(rvv_seq_stage_tag   \),\n",
     "    .stage_tag            (rvv_seq_stage_tag   ),\n"
     "    .beat_create          (rvv_seq_beat_create  ),\n"),
])

patch("rvv/rtl/aq_rvv_lsu_seq.v", [
    (r"^    //   stage_tag  \.\.\. and this is which one it is\n",
     "    //   stage_tag  ... and this is which one it is\n"
     "    //   beat_create an access is being created this cycle\n"),
    (r"^    input      \[7:0\]  stage_tag,\n",
     "    input      [7:0]  stage_tag,\n    input             beat_create,\n"),
    (r"^    assign st_vld     = store_r && data_seen && \(!stage_busy \|\| stage_mine\);\n",
     "    // ... and not in a create cycle either: the DC clears dc_wdata_vld when it\n"
     "    // creates an access (it will take a vector store's data afterwards), so\n"
     "    // data offered then is dropped on the floor.\n"
     "    assign st_vld     = store_r && data_seen && stage_mine && !beat_create;\n"),
])
print("done")
