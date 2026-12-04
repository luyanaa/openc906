p = "C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = open(p).read()

a = """assign split_update_base_en            = unalign_src_up || vsplit_base_up;"""
assert s.count(a) == 1
b = """// While the element sequencer owns the request buffer, its base and offset ARE
// the beat's address, and a create must not overwrite them.  Two cases were
// measured: the beat's own create lands one cycle AFTER the offset install (the
// sequencer's ack stalls the create cycle, so the install and the create cannot
// coincide), and an unrelated instruction -- the next vector load -- reloads
// both halves out of its own slot while the beat is still in flight.  The
// former made the load's second beat read 0x1000 instead of 0x1008, the latter
// turned the same address into 0x1010.
wire   ag_addr_create_ok = ag_req_buffer_create_dp
                           && (!(vsplit_busy || vec_rb) || vlsu_beat_req);

assign split_update_base_en            = unalign_src_up || vsplit_base_up;"""
s = s.replace(a, b)

a2 = """always@(posedge ag_pipe_clk)
begin
  if(split_update_base_en)
     ag_req_buffer_src0_data[63:0]  <= split_update_base[63:0];
  else if(ag_req_buffer_create_dp || ag_warm_up)
     ag_req_buffer_src0_data[63:0]  <= ag_src0_data[63:0];
end"""
assert s.count(a2) == 1
b2 = """always@(posedge ag_pipe_clk)
begin
  if(split_update_base_en)
     ag_req_buffer_src0_data[63:0]  <= split_update_base[63:0];
  else if(ag_addr_create_ok || ag_warm_up)
     ag_req_buffer_src0_data[63:0]  <= ag_src0_data[63:0];
end"""
s = s.replace(a2, b2)

a3 = """always@(posedge ag_pipe_clk)
begin
  if(split_update_offset_en)
     ag_req_buffer_src1_data[63:0]   <= split_update_offset[63:0];
  else if(ag_req_buffer_create_dp || ag_warm_up) 
     ag_req_buffer_src1_data[63:0]   <= ag_create_offset[63:0];
end"""
assert s.count(a3) == 1
b3 = """always@(posedge ag_pipe_clk)
begin
  if(split_update_offset_en)
     ag_req_buffer_src1_data[63:0]   <= split_update_offset[63:0];
  else if((ag_addr_create_ok && !vsplit_busy) || ag_warm_up)
     ag_req_buffer_src1_data[63:0]   <= ag_create_offset[63:0];
end"""
s = s.replace(a3, b3)
open(p, "w").write(s)
print("p250 ok")
