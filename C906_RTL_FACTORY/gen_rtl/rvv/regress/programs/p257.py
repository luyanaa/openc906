p = "smart_run/logical/tb/tb.v"
s = open(p).read()
anchor = "// What the STB is actually handed, at the create that feeds it.  +RVV_DBG12"
assert s.count(anchor) == 1, s.count(anchor)
probe = '''// +RVV_DBG41  what answers the second beat: the cache, an LFB entry, or nothing
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG41") && $time >= 15050 && $time <= 15400)
    $display("%0t A2 pa=%0h hit=%b unv=%b ha=%b ddv=%b | rv=%b ldb=%h rlo=%h | vld=%b dw=%h",
      $time, `VDC.dc_pa[15:0], `VDC.dc_cache_hit, `VDC.lfb_dc_uncmplt_vreg,
      `VDC.lfb_dc_hit_addr, `VDC.lfb_dc_data_vld,
      `VLFB.rvalid, `VLFB.ldbus, `VLFB.rdata[63:0],
      `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.lsu_vlsu_data_vld,
      `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.lsu_vlsu_data[63:0]);
end

'''
s = s.replace(anchor, probe + anchor)
open(p, "w").write(s)
print("p257 ok")
