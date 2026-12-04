import io
p = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = io.open(p, encoding="utf-8").read()

# 1. base: the walk owns it for every beat, keyed on the identity vec_acc_vld
OLD0 = """assign ag_pipe_src0_data[63:0]   = ag_req_buffer_vld_rep1
                                   ? ag_req_buffer_src0_data[63:0]
                                   : ag_src0_data[63:0];"""
assert s.count(OLD0) == 1, "a0 %d" % s.count(OLD0)
NEW0 = """// A vector walk owns its base and its first-beat offset, and "which cycles are the
// walk's" is an identity (vec_acc_vld: the pipe slot holds a vector access), not a
// level: `ag_pipe_vls` is `vsplit_busy`, which is still 0 on the first beat, and
// the request-buffer entry legitimately holds the *previous* access until the
// sequencer installs this one's offset, so reading it there put a beat at 0x1018
// (next base + old offset) and the first beat of a store at 0x2010 (old offset 16).
// Measured (Steps 2bg-2bk).
reg  [63:0] vs_base_r;
always @(posedge ag_pipe_clk or negedge cpurst_b)
begin
  if (!cpurst_b)
    vs_base_r[63:0] <= 64'b0;
  else if (vlsu_vs_start && !vec_acc_vld)
    vs_base_r[63:0] <= ag_src0_data[63:0];
end

assign ag_pipe_src0_data[63:0]   = vec_acc_vld
                                   ? vs_base_r[63:0]
                                   : ag_req_buffer_vld_rep1
                                     ? ag_req_buffer_src0_data[63:0]
                                     : ag_src0_data[63:0];"""
s = s.replace(OLD0, NEW0, 1)

# 2. offset: the same widening, so the first beat uses the access's start offset
OLD1 = """                                   : (ag_pipe_vls && vsplit_first_beat)"""
assert s.count(OLD1) == 1, "a1 %d" % s.count(OLD1)
s = s.replace(OLD1, """                                   : (vec_acc_vld && vsplit_first_beat)""", 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
