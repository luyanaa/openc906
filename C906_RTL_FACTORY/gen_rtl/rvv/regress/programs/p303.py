import io
p = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = io.open(p, encoding="utf-8").read()
OLD = """assign ag_pipe_src0_data[63:0]   = ag_req_buffer_vld_rep1
                                   ? ag_req_buffer_src0_data[63:0]
                                   : ag_src0_data[63:0];"""
assert s.count(OLD) == 1, "anchor %d" % s.count(OLD)
NEW = """// A vector walk takes its base from its own register, latched once when the walk
// starts -- not every cycle: `vlsu_vs_start` is a level, not a pulse
// (`ag_vsplit_start = vlsu_vs_start`, :1702), so an unqualified latch keeps
// following the slot and ends up holding the next instruction's base, which is
// how a beat was issued at 0x1018 (the second access's base 0x1010 with this
// walk's offset 0x0008) instead of 0x1008.
reg  [63:0] vs_base_r;
always @(posedge ag_pipe_clk or negedge cpurst_b)
begin
  if (!cpurst_b)
    vs_base_r[63:0] <= 64'b0;
  else if (ag_vsplit_start && !vsplit_busy)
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
