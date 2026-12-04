p='/grid/openc906/smart_run/logical/tb/tb.v'
s=open(p).read()
probe = r'''
// Every access the DC hands to DA, and the terms that decide whether it is
// replayed: the vector load reply has no ack, so a replay shows up here as an
// extra presentation.  +RVV_DBG63
wire [39:0] dbg63_sig = {`VDC.da_inst_vld, `VDC.dc_da_data_vld, `VDC.dc_stage_vld,
                         `VDC.lfb_dc_uncmplt_vreg, `VDC.dc_vls, `VDC.dc_ld_reply,
                         `VDC.dc_vlsu_stage_tag, `VDC.dc_vlsu_beat_tag,
                         `VDC.dc_pa[15:0]};
reg [39:0] dbg63_q;
reg [15:0] dbg63_cnt;
always @(posedge clk) begin
  dbg63_q <= dbg63_sig;
  if (dbg63_cnt != 16'hffff) dbg63_cnt <= dbg63_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG63") && (dbg63_sig != dbg63_q) && dbg63_cnt < 16'd30000)
    $display("%0t D3 davld=%b dcda=%b stage=%b uncvreg=%b vls=%b ldreply=%b | stag=%0d btag=%0d pa=%h",
      $time, `VDC.da_inst_vld, `VDC.dc_da_data_vld, `VDC.dc_stage_vld,
      `VDC.lfb_dc_uncmplt_vreg, `VDC.dc_vls, `VDC.dc_ld_reply,
      `VDC.dc_vlsu_stage_tag, `VDC.dc_vlsu_beat_tag, `VDC.dc_pa[15:0]);
end

'''
anchor='\n// Opt-in with +RVV_DBG.\n'
assert s.count(anchor)==1
s=s.replace(anchor, probe+anchor, 1)
open(p,'w').write(s)
print("OK")
