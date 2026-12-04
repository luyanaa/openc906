p = "smart_run/logical/tb/tb.v"
s = open(p).read()
anchor = "// What the STB is actually handed, at the create that feeds it.  +RVV_DBG12"
assert s.count(anchor) == 1, s.count(anchor)
probe = '''// +RVV_DBG43  why the scalar load behind the vector store never returns
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG43") && $time >= 17000 && $time <= 18200)
    $display("%0t B pa=%0h hit=%b rep=%b | sent=%b sidx=%b multi=%b | full=%b evld=%b pop=%0h crt=%0h",
      $time, `VDC.dc_pa[15:0], `VDC.dc_cache_hit, `VDC.dc_ld_reply,
      `VDC.stb_dc_hit_not_ready, `VDC.stb_dc_hit_idx, `VDC.stb_dc_multi_or_part_hit,
      `VLFB.lfb_dc_full, `VLFB.lfb_entry_vld, `VLFB.lfb_pop_ptr, `VLFB.lfb_create_ptr);
end

'''
s = s.replace(anchor, probe + anchor)
open(p, "w").write(s)
print("p265 ok")
