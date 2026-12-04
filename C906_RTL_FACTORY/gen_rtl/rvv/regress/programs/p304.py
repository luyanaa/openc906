import io
p = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = io.open(p, encoding="utf-8").read()
OLD = """assign ag_pipe_src0_data[63:0]   = ag_req_buffer_vld_rep1
                                   ? ag_req_buffer_src0_data[63:0]
                                   : ag_src0_data[63:0];"""
assert s.count(OLD) == 1, "anchor %d" % s.count(OLD)
NEW = """// A vector walk takes its base from its own register, latched once when the walk
// is created, and uses it for EVERY beat including the first -- `ag_pipe_vls`
// (= vsplit_busy) is still 0 on the first beat, and the request-buffer entry
// cannot carry the base because the same entry is written from the instruction
// staged in the slot (ag_inst_vld && ag_stall, a create source at :867).  Measured
// (Step 2bj): without this, a beat is issued at 0x1018 -- the next access's base
// 0x1010 with this walk's offset 0x0008 -- and the first beat of every access is
// lost; with the base latched, the second beat lands at 0x2008 and only the first
// beat is left, which is the beat this mux now also covers.
reg  [63:0] vs_base_r;
always @(posedge ag_pipe_clk or negedge cpurst_b)
begin
  if (!cpurst_b)
    vs_base_r[63:0] <= 64'b0;
  else if (ag_vsplit_start && !vsplit_busy)
    vs_base_r[63:0] <= ag_src0_data[63:0];
end

wire vs_base_sel = vsplit_busy || vec_rb || ag_vsplit_start;

assign ag_pipe_src0_data[63:0]   = vs_base_sel
                                   ? vs_base_r[63:0]
                                   : ag_req_buffer_vld_rep1
                                     ? ag_req_buffer_src0_data[63:0]
                                     : ag_src0_data[63:0];"""
s = s.replace(OLD, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
