#!/usr/bin/env python3
# 4.4: give the beat handshake an identity.  The DC tags the access it holds in
# its stage with the beat number that created it, and the sequencer asks
# "is the stage mine?", not "is the stage occupied?".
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

# ---------------------------------------------------------------- aq_lsu_dc.v
patch("lsu/rtl/aq_lsu_dc.v", [
    (r"^  dc_ag_create_vld,\n",
     "  dc_vlsu_beat_tag,\n  dc_vlsu_stage_tag,\n"),
    (r"^output           dc_ag_create_vld;[ \t]*\n",
     "input   [7  :0]  dc_vlsu_beat_tag;\n"
     "output  [7  :0]  dc_vlsu_stage_tag;\n"),
    (r"^wire             dc_ag_create_vld;[ \t]*\n",
     "reg     [7  :0]  dc_stage_tag;\n"),
    (r"^    dc_virt_idx\[1:0\] +<= ag_ptw_virt_idx\[1:0\];[ \t]*\n",
     "    dc_virt_idx[1:0]        <= ag_ptw_virt_idx[1:0];\n"
     "    // The identity of the access now in the stage: the beat number from the\n"
     "    // vector sequencer, or a value no beat can hold for a warm-up access\n"
     "    // (beat numbers in flight are 0..254, one per element at most).\n"
     "    dc_stage_tag[7:0]       <= ag_dc_create_vld ? dc_vlsu_beat_tag[7:0]\n"
     "                                                : 8'hff;\n"),
    (r"^// The three things the vector sequencer needs from this block\.\n"
     r"^//\n"
     r"^// dc_ag_create_vld  an access is being created this cycle\.  A LEVEL: it is high\n"
     r"^//                   for every cycle the DC spends idle with a beat presented\.\n",
     "// The two things the vector sequencer needs from this block.\n"
     "//\n"
     "// dc_vlsu_stage_tag the identity of the access occupying the stage.  The\n"
     "//                   sequencer's own create level was never a usable answer to\n"
     "//                   \"is that my access?\": it stayed high whenever the stage\n"
     "//                   was free with a beat presented, so it cannot tell the\n"
     "//                   previous beat's access from this one's.\n"),
    (r"^assign dc_vlsu_wdata_take = vlsu_create_wdata_en;\n",
     "assign dc_vlsu_wdata_take = vlsu_create_wdata_en;\n"
     "assign dc_vlsu_stage_tag  = dc_stage_tag;\n"),
])

# --------------------------------------------------------------- aq_lsu_top.v
patch("lsu/rtl/aq_lsu_top.v", [
    (r"^  lsu_vlsu_beat_disp,\n",
     "  vlsu_beat_tag,\n  vlsu_stage_tag,\n"),
    (r"^output           lsu_vlsu_beat_disp;[ \t]*\n",
     "input   [7  :0]  vlsu_beat_tag;              // this beat's identity\n"
     "output  [7  :0]  vlsu_stage_tag;             // identity of the access in the stage\n"),
    (r"^wire             dc_ag_create_vld;[ \t]*\n",
     "wire    [7  :0]  dc_vlsu_stage_tag;\n"),
    (r"^wire             lsu_vlsu_beat_disp;[ \t]*\n"
     r"^assign lsu_vlsu_beat_disp  = dc_ag_create_vld;\n",
     "assign vlsu_stage_tag      = dc_vlsu_stage_tag;\n"),
    (r"^  \.dc_ag_create_vld            \(dc_ag_create_vld           \),\n",
     "  .dc_vlsu_beat_tag            (vlsu_beat_tag              ),\n"
     "  .dc_vlsu_stage_tag           (dc_vlsu_stage_tag          ),\n"),
])

# ----------------------------------------------------------------- aq_core.v
patch("cpu/rtl/aq_core.v", [
    (r"^wire             rvv_seq_beat_disp;[ \t]*\n",
     "wire    [7  :0]  rvv_seq_beat_tag;\n"
     "wire    [7  :0]  rvv_seq_stage_tag;\n"),
    (r"^  \.lsu_vlsu_beat_disp           \(rvv_seq_beat_disp           \),\n",
     "  .vlsu_beat_tag                (rvv_seq_beat_tag            ),\n"
     "  .vlsu_stage_tag               (rvv_seq_stage_tag           ),\n"),
    (r"^    \.beat_disp            \(rvv_seq_beat_disp   \),\n",
     "    .beat_tag             (rvv_seq_beat_tag    ),\n"
     "    .stage_tag            (rvv_seq_stage_tag   ),\n"),
])

# --------------------------------------------------------- aq_rvv_lsu_seq.v
patch("rvv/rtl/aq_rvv_lsu_seq.v", [
    (r"^    // The beat handshake with the AG, and the two facts only the DC knows\.\n"
     r"^    //   beat_req   this beat's access may be created now\n"
     r"^    //   beat_disp  dc_ag_create_vld: an access is being created this cycle \(a\n"
     r"^    //              level -- see the note on stage_busy below\)\n"
     r"^    //   stage_busy the DC stage is occupied, so no store data can be taken\n"
     r"^    output            beat_req,\n"
     r"^    output            beat_store,\n"
     r"^    input             beat_disp,\n"
     r"^    input             stage_busy,\n",
     "    // The beat handshake with the AG and the DC.\n"
     "    //   beat_req   this beat's access may be created now\n"
     "    //   beat_tag   this beat's identity; the DC latches it with the access\n"
     "    //   stage_busy the DC stage is occupied by some access\n"
     "    //   stage_tag  ... and this is which one it is\n"
     "    output            beat_req,\n"
     "    output            beat_store,\n"
     "    output     [7:0]  beat_tag,\n"
     "    input      [7:0]  stage_tag,\n"
     "    input             stage_busy,\n"),
    (r"^    reg        disp_seen;    // this beat's access has been created\n"
     r"^    reg        data_seen;    // this beat's doubleword is out of the RF\n"
     r"^    reg        stage_busy_q;\n",
     "    reg        data_seen;    // this beat's doubleword is out of the RF\n"),
    (r"^    assign st_vld   = store_r && data_seen && \(!stage_busy \|\| disp_seen\);\n"
     r"^    assign beat_req = busy && !disp_seen && \(!store_r \|\| data_seen\);\n"
     r"^    assign beat_store = store_r;\n",
     "    // Occupancy is not identity.  Two vector accesses back to back hand the DC\n"
     "    // stage over without it ever emptying, so \"the stage is busy\" cannot say\n"
     "    // whether the access in it is this beat's: measured, the second vle32.v sat\n"
     "    // in the stage with pa unchanged, this walk never saw a free stage, and the\n"
     "    // store that followed never left.  The beat number travels into the DC with\n"
     "    // its access and comes back with the stage, so the question has an answer.\n"
     "    assign beat_tag   = beat_no;\n"
     "    wire   stage_mine = stage_busy && (stage_tag == beat_no);\n"
     "    assign st_vld     = store_r && data_seen && stage_mine;\n"
     "    assign beat_req   = busy && !stage_mine && (!store_r || data_seen);\n"
     "    assign beat_store = store_r;\n"),
    (r"^            pres_data <= 64'b0; disp_seen <= 1'b0; data_seen <= 1'b0;\n",
     "            pres_data <= 64'b0; data_seen <= 1'b0;\n"),
    (r"^            disp_seen <= 1'b0; data_seen <= 1'b0;\n        end\n",
     "            data_seen <= 1'b0;\n        end\n"),
    (r"^                stage_busy_q <= stage_busy;\n", ""),
    (r"^                // \"This beat's access now exists\" is the DC stage becoming\n"
     r"^                // occupied\.  dc_ag_create_vld is a level, so latching the\n"
     r"^                // dispatch from it closes the request before an access exists\.\n"
     r"^                if \(stage_busy && !stage_busy_q\)\n"
     r"^                    disp_seen <= 1'b1;\n", ""),
    (r"^                        deliv_cnt  <= 8'b0;\n"
     r"^                        disp_seen <= 1'b0;\n"
     r"^                        data_seen <= 1'b0;\n",
     "                        deliv_cnt  <= 8'b0;\n"
     "                        data_seen <= 1'b0;\n"),
    (r"^                    seq_ack   <= 1'b1;\n"
     r"^                    disp_seen <= 1'b0;\n"
     r"^                    data_seen <= 1'b0;\n",
     "                    seq_ack   <= 1'b1;\n"
     "                    data_seen <= 1'b0;\n"),
])

print("done")
