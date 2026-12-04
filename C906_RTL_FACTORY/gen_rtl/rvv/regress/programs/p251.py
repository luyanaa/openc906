p = "C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = open(p).read()

a = """  else if(ag_addr_create_ok || ag_warm_up)
     ag_req_buffer_src0_data[63:0]  <= ag_src0_data[63:0];"""
assert s.count(a) == 1
b = """  // Only the walk's first beat may take the base out of the instruction slot;
  // once the walk owns the buffer, a later create -- the beat's own, or the next
  // vector instruction's -- must not move it.
  else if((ag_req_buffer_create_dp && (!vsplit_busy || vsplit_first_beat)) || ag_warm_up)
     ag_req_buffer_src0_data[63:0]  <= ag_src0_data[63:0];"""
s = s.replace(a, b)

a2 = """  else if((ag_addr_create_ok && !vsplit_busy) || ag_warm_up)
     ag_req_buffer_src1_data[63:0]   <= ag_create_offset[63:0];"""
assert s.count(a2) == 1
b2 = """  // The offset is the sequencer's alone while it is busy: start_off on the
  // first beat, cons+8 afterwards.  A create in the beat's own cycle used to
  // overwrite it with ag_create_offset (0), which sent the second beat of the
  // load to 0x1000.
  else if((ag_req_buffer_create_dp && !vsplit_busy) || ag_warm_up)
     ag_req_buffer_src1_data[63:0]   <= ag_create_offset[63:0];"""
s = s.replace(a2, b2)

a3 = """wire   ag_addr_create_ok = ag_req_buffer_create_dp
                           && (!(vsplit_busy || vec_rb) || vlsu_beat_req);

"""
assert s.count(a3) == 1
s = s.replace(a3, "")
open(p, "w").write(s)
print("p251 ok")
