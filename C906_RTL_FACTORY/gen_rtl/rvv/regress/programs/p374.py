p='/grid/openc906/smart_run/logical/tb/tb.v'
s=open(p).read()
probe = r'''
// What the DC hands to DA for a vector load, at the transfer itself: the raw
// data, the aligned doubleword, the packed element layout, and the shift the
// alignment used.  A vector load's data path is data -> data_align (rotate) ->
// data_align_vls_ext (element packing) -> dc_da_data.  +RVV_DBG64
reg [15:0] dbg64_cnt;
always @(posedge clk) begin
  if (dbg64_cnt != 16'hffff) dbg64_cnt <= dbg64_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG64") && dbg64_cnt < 16'd30000 &&
      `VDC.dc_da_data_vld && `VDC.dc_da_vls)
    $display("%0t D4 pa=%h data=%h align=%h dada=%h shift=%0d esz=%0d dsh=%0d stag=%0d btag=%0d",
      $time, `VDC.dc_pa[15:0], `VDC.data, `VDC.data_align, `VDC.dc_da_data,
      `VDC.data_shift, `VDC.element_size, `VDC.dc_vlsu_data_shift,
      `VDC.dc_vlsu_stage_tag, `VDC.dc_vlsu_beat_tag);
end

'''
anchor='\n// Opt-in with +RVV_DBG.\n'
assert s.count(anchor)==1
s=s.replace(anchor, probe+anchor, 1)
open(p,'w').write(s)
print("OK")
