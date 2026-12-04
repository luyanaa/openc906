#!/usr/bin/env python3
# D's create gate (measured in Step 2af) plus a probe on the address installation,
# so the wait condition for beat_req is chosen from the trace rather than guessed.
import io, re
AG = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = io.open(AG, encoding="utf-8").read()

subs = [
    (r"^assign vsplit_no_inst = 1'b0;\n",
     "assign vsplit_no_inst = 1'b0;\n"
     "// One explicit fact about the pipe slot: it holds a vector access, from its\n"
     "// dispatch until its request-buffer entry is gone after the walk completed.\n"
     "reg vec_acc_vld;\n"
     "always @(posedge ag_pipe_clk or negedge cpurst_b) begin\n"
     "    if (!cpurst_b)\n"
     "        vec_acc_vld <= 1'b0;\n"
     "    else if (vlsu_vs_start)\n"
     "        vec_acc_vld <= 1'b1;\n"
     "    else if (vec_acc_vld && (rtu_yy_xx_flush ||\n"
     "                             (vsplit_done && !vsplit_busy && !ag_req_buffer_vld)))\n"
     "        vec_acc_vld <= 1'b0;\n"
     "end\n"),
    (r"^assign ag_dc_inst_vld_dp         = ag_pipe_dp_sel\n"
     r"^                                   && !vsplit_no_inst\n"
     r"^                                   && \(!\(vsplit_busy \|\| vec_rb\) \|\| vlsu_beat_req\);\n",
     "assign ag_dc_inst_vld_dp         = ag_pipe_dp_sel\n"
     "                                   && !vsplit_no_inst\n"
     "                                   // a vector access is created only when the\n"
     "                                   // sequencer asks for that beat, and not in the\n"
     "                                   // dispatch cycle itself (vec_acc_vld rises at that\n"
     "                                   // edge)\n"
     "                                   && (!(vec_acc_vld || vlsu_vs_start) || vlsu_beat_req);\n"),
]
for old, new in subs:
    n = len(re.findall(old, s, re.M))
    assert n == 1, "%d matches for %r" % (n, old[:70])
    s = re.sub(old, new, s, count=1, flags=re.M)
io.open(AG, "w", encoding="utf-8").write(s)
print("AG: D's gate applied")

TB = "/grid/openc906/smart_run/logical/tb/tb.v"
t = io.open(TB, encoding="utf-8").read()
anchor = "// The AG's request buffer while a vector walk runs.  +RVV_DBG24\n"
assert t.count(anchor) == 1
probe = (
"// TEMPORARY: when does the beat's address get installed?  +RVV_DBG32\n"
"always @(posedge clk)\n"
"  if ($test$plusargs(\"RVV_DBG32\") && `VSEQ.busy && $time >= 17100 && $time <= 17600)\n"
"    $display(\"%0t P stt=%0h bn=%0h breq=%b ack=%b | dp=%b rbv2=%b off=%0h addr=%0h | up=%b bup=%b upof=%0h | cr=%b pa=%0h\",\n"
"      $time, `VSEQ.state, `VSEQ.beat_no, `VSEQ.beat_req, `VSEQ.seq_ack,\n"
"      `VAG.ag_pipe_dp_sel, `VAG.ag_req_buffer_vld_rep2,\n"
"      `VAG.ag_req_buffer_src1_data[15:0], `VAG.ag_pipe_addr[15:0],\n"
"      `VAG.vsplit_offset_up, `VAG.vsplit_base_up, `VAG.vsplit_up_offset[15:0],\n"
"      `VDC.ag_dc_create_vld, `VDC.dc_pa[15:0]);\n\n")
t = t.replace(anchor, probe + anchor)
io.open(TB, "w", encoding="utf-8").write(t)
print("tb: DBG32 probe added")
