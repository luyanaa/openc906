p='/grid/openc906/smart_run/logical/tb/tb.v'
s=open(p).read()
probe = r'''
// What the DC hands to the STB for a vector store, and when.  The data take is
// printed by +RVV_DBG58 with the store's own pa; this is the other end of the
// same beat, so an address that changes in between is visible.  +RVV_DBG59
reg [15:0] dbg59_cnt;
wire [68:0] dbg59_sig = {`VDC.dc_stb_req, `VDC.dc_stb_data, `VDC.dc_stb_pa[15:0],
                          `VDC.dc_stb_bytes_vld, `VDC.dc_stb_data_shift};
reg [68:0] dbg59_q;
always @(posedge clk) begin
  dbg59_q <= dbg59_sig;
  if (dbg59_cnt != 16'hffff) dbg59_cnt <= dbg59_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG59") && dbg59_cnt < 16'd2000 &&
      (dbg59_sig != dbg59_q))
    $display("%0t S9 STB req=%b pa=%h data=%h bytes=%b shift=%0d | dcpa=%h stagev=%b vfls=%b wdv=%b",
      $time, `VDC.dc_stb_req, `VDC.dc_stb_pa[15:0], `VDC.dc_stb_data,
      `VDC.dc_stb_bytes_vld, `VDC.dc_stb_data_shift,
      `VDC.dc_pa[15:0], `VDC.dc_stage_vld, `VDC.dc_vfls, `VDC.dc_wdata_vld);
end

'''
anchor='\n// Opt-in with +RVV_DBG.\n'
assert s.count(anchor)==1
s=s.replace(anchor, probe+anchor, 1)
open(p,'w').write(s)
print("OK")
