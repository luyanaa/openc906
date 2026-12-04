p = "smart_run/logical/tb/tb.v"
s = open(p).read()
anchor = "// What the STB is actually handed, at the create that feeds it.  +RVV_DBG12"
assert s.count(anchor) == 1, s.count(anchor)
probe = '''// +RVV_DBG44  why the pending LFB entry never pops
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG44") && $time >= 18000 && $time <= 18700)
    $display("%0t G pa=%0h | arv=%b popen=%b wben=%b refd=%b cmpl=%b refv=%b | evld=%b pop=%0h crt=%0h busp=%0h ardy=%b rv=%b",
      $time, `VDC.dc_pa[15:0],
      `VLFB.lfb_entry_arvalid, `VLFB.lfb_entry_pop_en, `VLFB.lfb_entry_wb_en,
      `VLFB.lfb_entry_ref_done, `VLFB.bus_cmplt, `VLFB.ref_vld,
      `VLFB.lfb_entry_vld, `VLFB.lfb_pop_ptr, `VLFB.lfb_create_ptr,
      `VLFB.lfb_bus_ptr, `VLFB.arready, `VLFB.rvalid);
end

'''
s = s.replace(anchor, probe + anchor)
open(p, "w").write(s)
print("p266 ok")
