p = "smart_run/logical/tb/tb.v"
s = open(p).read()
anchor = "// What the STB is actually handed, at the create that feeds it.  +RVV_DBG12"
assert s.count(anchor) == 1, s.count(anchor)
probe = '''// +RVV_DBG37  who answers a load: the LFB response, the DC's own access, both sides
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG37") && $time >= 14800 && $time <= 17800 &&
      (`VLFB.rvalid || `VLFB.arb_rvalid || `VDC.lfb_dc_data_vld || `VDC.dc_ld_reply))
    $display("%0t L arv=%b rv=%b ridf=%h cmpl=%h ldbus=%h dcpa=%0h hit=%b vls=%b drp=%b ddv=%b | rlo=%h rhi=%h arblo=%h",
      $time, `VLFB.arb_rvalid, `VLFB.rvalid, `VLFB.rid_final, `VLFB.bus_cmplt,
      `VLFB.ldbus, `VDC.dc_pa[15:0], `VDC.dc_cache_hit, `VDC.dc_vls,
      `VDC.dc_ld_reply, `VDC.lfb_dc_data_vld,
      `VLFB.rdata[63:0], `VLFB.rdata[127:64], `VLFB.arb_rdata[63:0]);
end

'''
s = s.replace(anchor, probe + anchor)
open(p, "w").write(s)
print("p245 ok")
