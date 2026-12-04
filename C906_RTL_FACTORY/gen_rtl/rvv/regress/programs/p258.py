p = "smart_run/logical/tb/tb.v"
s = open(p).read()
anchor = "// What the STB is actually handed, at the create that feeds it.  +RVV_DBG12"
assert s.count(anchor) == 1, s.count(anchor)
probe = '''// +RVV_DBG42  is there room in the LFB for the beat, and is a create asked for
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG42") && $time >= 15050 && $time <= 15300)
    $display("%0t F pa=%0h full=%b crtv=%b crtp=%0h pop=%0h evld=%b busp=%0h arv=%b",
      $time, `VDC.dc_pa[15:0], `VLFB.lfb_dc_full, `VLFB.lfb_create_vld,
      `VLFB.lfb_create_ptr, `VLFB.lfb_pop_ptr, `VLFB.lfb_entry_vld,
      `VLFB.lfb_bus_ptr, `VLFB.lfb_entry_arvalid);
end

'''
s = s.replace(anchor, probe + anchor)
open(p, "w").write(s)
print("p258 ok")
