#!/usr/bin/env python3
# One explicit fact replaces the OR of four windows: this AG pipe slot holds a
# vector access, from its dispatch until its request-buffer entry is gone after
# the walk completed.  Only the create is gated by it -- ag_dc_inst_vld is left
# alone, because it also feeds vec_pop_ok and gating it starves the pop
# (measured, Step 2ae).
import io, re
P = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = io.open(P, encoding="utf-8").read()

subs = [
    (r"^assign vsplit_no_inst = 1'b0;\n",
     "assign vsplit_no_inst = 1'b0;\n"
     "// One explicit fact about the pipe slot: it holds a vector access.  It was an\n"
     "// OR of four windows (vsplit_busy, vec_rb, vec_last_acked, vlsu_vs_start) and\n"
     "// no combination of them covers the cycles between \"the walk finished\" and\n"
     "// \"the entry is popped\" -- measured (DBG31): in the cycle the last element is\n"
     "// acknowledged all three of vsplit_busy, vec_rb and vlsu_beat_req are low\n"
     "// while the AG still presents the instruction, so an access was created at the\n"
     "// next instruction's address as a *scalar* access (ag_pipe_vls = vsplit_busy =\n"
     "// 0) that no beat of any walk owned.  The first walk of a program survives it\n"
     "// by luck -- the next instruction's create overwrites the stage -- the last\n"
     "// vector instruction has no next instruction and clogs it for good.\n"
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
     "                                   // sequencer asks for that beat; its beats are\n"
     "                                   // the only legitimate presentations\n"
     "                                   && (!vec_acc_vld || vlsu_beat_req);\n"),
]
for old, new in subs:
    n = len(re.findall(old, s, re.M))
    assert n == 1, "%d matches for %r" % (n, old[:70])
    s = re.sub(old, new, s, count=1, flags=re.M)
io.open(P, "w", encoding="utf-8").write(s)
print("vec_acc_vld added, create gated")
