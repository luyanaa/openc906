import io
p = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = io.open(p, encoding="utf-8").read()
OLD = """assign ag_pipe_src0_data[63:0]   = ag_req_buffer_vld_rep1
                                   ? ag_req_buffer_src0_data[63:0]
                                   : ag_src0_data[63:0];"""
assert s.count(OLD) == 1, "anchor %d" % s.count(OLD)
NEW = """// A beat of a vector walk takes its OFFSET from the request-buffer entry one stage
// later than this mux (`ag_pipe_addr_offset` below samples `vld_rep2`), so a base
// sampled a stage earlier belongs to whichever instruction the slot happens to
// hold by then.  Measured (Step 2bg): the first vle32's beat 1 was issued at
// 0x1018 -- the buffer's own offset 0x0008 on top of the *second* access's base
// 0x1010 -- instead of 0x1008.  When the offset comes from the entry, the base has
// to come from the entry too, so the two always describe the same access.  Gated
// on ag_pipe_vls so a scalar replay keeps the stage relationship it has today.
assign ag_pipe_src0_data[63:0]   = (ag_req_buffer_vld_rep1
                                    || (ag_pipe_vls && ag_req_buffer_vld_rep2))
                                   ? ag_req_buffer_src0_data[63:0]
                                   : ag_src0_data[63:0];"""
s = s.replace(OLD, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
