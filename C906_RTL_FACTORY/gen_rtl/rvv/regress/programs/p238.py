#!/usr/bin/env python3
# The stray access is the IDU slot presenting a vector load/store (Step 2ag).
# Suppress that presentation, keep one explicit "vector access in flight" state,
# and leave ag_dc_inst_vld alone (it feeds vec_pop_ok).
import io, re
AG = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = io.open(AG, encoding="utf-8").read()

subs = [
    (r"^assign vsplit_no_inst = 1'b0;\n",
     "assign vsplit_no_inst = 1'b0;\n"
     "// ---- who may present a vector access ---------------------------------\n"
     "// One explicit fact about the pipe slot: it holds a vector access, from its\n"
     "// dispatch until its request-buffer entry is gone after the walk completed.\n"
     "// An OR of windows (vsplit_busy, vec_rb, vec_last_acked) does not cover the\n"
     "// cycles between \"the walk finished\" and \"the entry is popped\".\n"
     "reg vec_acc_vld;\n"
     "always @(posedge ag_pipe_clk or negedge cpurst_b) begin\n"
     "    if (!cpurst_b)\n"
     "        vec_acc_vld <= 1'b0;\n"
     "    else if (vlsu_vs_start)\n"
     "        vec_acc_vld <= 1'b1;\n"
     "    else if (vec_acc_vld && (rtu_yy_xx_flush ||\n"
     "                             (vsplit_done && !vsplit_busy && !ag_req_buffer_vld)))\n"
     "        vec_acc_vld <= 1'b0;\n"
     "end\n"
     "// A vector load/store is still issued into this pipe's EX1 slot, and the\n"
     "// presentation mux falls back to the IDU's slot whenever the request-buffer\n"
     "// entry is not valid (ag_pipe_dp_sel = ag_dp_sel || ag_req_buffer_vld, :1063;\n"
     "// ag_pipe_inst_vld = ag_inst_vld || ag_req_buffer_vld, :1065).  Such a\n"
     "// presentation is an access for the *instruction* -- its own address, func and\n"
     "// a scalar-looking mask (ag_pipe_vls = vsplit_busy = 0) -- which no beat of any\n"
     "// walk owns.  Measured (Step 2ag): pa=0x1010 with rbv2=0 and ag_pipe_addr=0\n"
     "// while vsplit_up_offset already carried the right 8/10.\n"
     "// The func bit says so: FVLS/FFLS are the vector load/store markers (:1136,\n"
     "// ag_pipe_fls is bit 10 in the same field).  A vector access is presented only\n"
     "// by the sequencer's request, i.e. from the replay entry.\n"
     "wire idu_vls_present = ag_dp_sel && (ag_func[11] | ag_func[10]);\n"
     "wire vector_beat_only = vec_acc_vld || vlsu_vs_start || idu_vls_present;\n"),
    (r"^assign ag_dc_inst_vld_dp         = ag_pipe_dp_sel\n"
     r"^                                   && !vsplit_no_inst\n"
     r"^                                   && \(!\(vsplit_busy \|\| vec_rb\) \|\| vlsu_beat_req\);\n",
     "assign ag_dc_inst_vld_dp         = ag_pipe_dp_sel\n"
     "                                   && !vsplit_no_inst\n"
     "                                   // a vector access is created only when the\n"
     "                                   // sequencer asks for that beat\n"
     "                                   && (!vector_beat_only || vlsu_beat_req);\n"),
]
for old, new in subs:
    n = len(re.findall(old, s, re.M))
    assert n == 1, "%d matches for %r" % (n, old[:70])
    s = re.sub(old, new, s, count=1, flags=re.M)
io.open(AG, "w", encoding="utf-8").write(s)
print("AG: IDU-slot vector presentation suppressed")

TB = "/grid/openc906/smart_run/logical/tb/tb.v"
t = io.open(TB, encoding="utf-8").read()
anchor = "// The AG's request buffer while a vector walk runs.  +RVV_DBG24\n"
assert t.count(anchor) == 1
probe = (
"// TEMPORARY: who presents what.  +RVV_DBG33\n"
"always @(posedge clk)\n"
"  if ($test$plusargs(\"RVV_DBG33\") && (`VDC.ag_dc_create_vld || `VAG.vlsu_vs_start || `VAG.vlsu_vs_ack))\n"
"    $display(\"%0t Q vsst=%b ack=%b cr=%b pa=%0h stag=%0h | iduvls=%b dp=%b rbv=%b rbv2=%b vls=%b fb=%b so=%0h | addr=%0h | stt=%0h bn=%0h breq=%b\",\n"
"      $time, `VAG.vlsu_vs_start, `VAG.vlsu_vs_ack, `VDC.ag_dc_create_vld,\n"
"      `VDC.dc_pa[15:0], `VDC.dc_stage_tag,\n"
"      `VAG.idu_vls_present, `VAG.ag_pipe_dp_sel, `VAG.ag_req_buffer_vld,\n"
"      `VAG.ag_req_buffer_vld_rep2, `VAG.ag_pipe_vls, `VAG.vsplit_first_beat,\n"
"      `VAG.vsplit_start_off[15:0], `VAG.ag_pipe_addr[15:0],\n"
"      `VSEQ.state, `VSEQ.beat_no, `VSEQ.beat_req);\n\n")
t = t.replace(anchor, probe + anchor)
io.open(TB, "w", encoding="utf-8").write(t)
print("tb: DBG33 probe added")
