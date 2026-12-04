p = "smart_run/logical/tb/tb.v"
s = open(p).read()
anchor = "// What the STB is actually handed, at the create that feeds it.  +RVV_DBG12"
assert s.count(anchor) == 1, s.count(anchor)
probe = '''// +RVV_DBG39  the address a beat actually carries: AG base/offset installs and dc_pa
reg [2:0] d39_q;
always @(posedge clk) begin
  d39_q <= `VSEQ.state;
  if ($test$plusargs("RVV_DBG39") &&
      ((`VSEQ.state != d39_q) || `VAG.vsplit_base_up || `VAG.vsplit_offset_up))
    $display("%0t Y stt=%0d ele=%0h bn=%0h | bu=%b ou=%b upo=%0h cons=%0h | src0=%0h src1=%0h | pa=%0h bv=%0h",
      $time, `VSEQ.state, `VSEQ.ele, `VSEQ.beat_no,
      `VAG.vsplit_base_up, `VAG.vsplit_offset_up, `VAG.vsplit_up_offset,
      `VAG.x_aq_lsu_vsplit.cons,
      `VAG.ag_req_buffer_src0_data[15:0], `VAG.ag_req_buffer_src1_data[15:0],
      `VDC.dc_pa[15:0], `VDC.dc_bytes_vld[7:0]);
end

'''
s = s.replace(anchor, probe + anchor)
open(p, "w").write(s)
print("p249 ok")
