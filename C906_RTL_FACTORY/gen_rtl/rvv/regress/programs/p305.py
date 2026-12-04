import io
p = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = io.open(p, encoding="utf-8").read()
OLD = """assign ag_pipe_src0_data[63:0]   = ag_req_buffer_vld_rep1
                                   ? ag_req_buffer_src0_data[63:0]
                                   : ag_src0_data[63:0];"""
assert s.count(OLD) == 1, "anchor %d" % s.count(OLD)
NEW = """// A vector walk takes its base from its own register for EVERY beat, and which
// beats those are is decided by an identity (vec_acc_vld: the pipe slot holds a
// vector access), not by a level that may not have settled on the beat's create
// cycle.  Measured (Step 2bj): with a per-cycle condition on vsplit_busy/vec_rb the
// first beat was right and the second lost; with vec_acc_vld both beats take the
// same path.  The request-buffer entry cannot carry the base because the same
// entry is written from the instruction staged in the slot
// (ag_inst_vld && ag_stall, a create source at :867).
reg  [63:0] vs_base_r;
always @(posedge ag_pipe_clk or negedge cpurst_b)
begin
  if (!cpurst_b)
    vs_base_r[63:0] <= 64'b0;
  else if (vlsu_vs_start && !vsplit_busy)
    vs_base_r[63:0] <= ag_src0_data[63:0];
end

assign ag_pipe_src0_data[63:0]   = vec_acc_vld
                                   ? vs_base_r[63:0]
                                   : ag_req_buffer_vld_rep1
                                     ? ag_req_buffer_src0_data[63:0]
                                     : ag_src0_data[63:0];"""
s = s.replace(OLD, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
