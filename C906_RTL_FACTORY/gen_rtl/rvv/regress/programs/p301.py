import io
p = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = io.open(p, encoding="utf-8").read()
OLD = """assign ag_pipe_src0_data[63:0]   = ag_req_buffer_vld_rep1
                                   ? ag_req_buffer_src0_data[63:0]
                                   : ag_src0_data[63:0];"""
assert s.count(OLD) == 1, "anchor %d" % s.count(OLD)
NEW = """// A vector walk reads its base from its own register, latched when the walk
// starts.  The request-buffer entry cannot carry it: the entry is also written
// from the instruction staged in the slot (`ag_inst_vld && ag_stall`, one of the
// create sources at :867), so during a walk its src0 becomes the *next* access's
// base while its src1 keeps the walk's offset.  Measured (Step 2bg): the first
// vle32's beat 1 was issued at 0x1018 -- the second access's base 0x1010 with the
// walk's own offset 0x0008 -- instead of 0x1008.  Latching here keeps the walk's
// base private to the walk without touching the scalar replay path.
reg  [63:0] vs_base_r;
always @(posedge ag_pipe_clk or negedge cpurst_b)
begin
  if (!cpurst_b)
    vs_base_r[63:0] <= 64'b0;
  else if (ag_vsplit_start)
    vs_base_r[63:0] <= ag_src0_data[63:0];
end

assign ag_pipe_src0_data[63:0]   = ag_pipe_vls
                                   ? vs_base_r[63:0]
                                   : ag_req_buffer_vld_rep1
                                     ? ag_req_buffer_src0_data[63:0]
                                     : ag_src0_data[63:0];"""
s = s.replace(OLD, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
