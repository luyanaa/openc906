p = "smart_run/logical/tb/tb.v"
s = open(p).read()
anchor = "// What the STB is actually handed, at the create that feeds it.  +RVV_DBG12"
assert s.count(anchor) == 1, s.count(anchor)
probe = '''// +RVV_DBG40  every AG->DC create: the address and the lanes that go with it
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG40") && `VAG.ag_dc_inst_vld)
    $display("%0t C pa=%0h bv=%0h |pipe=%0h | dcpa=%0h dcbv=%0h dciv=%b vls=%b",
      $time, `VAG.ag_dc_addr[15:0], `VAG.ag_dc_bytes_vld[7:0],
      `VAG.ag_pipe_addr[15:0],
      `VDC.dc_pa[15:0], `VDC.dc_bytes_vld[7:0], `VDC.dc_inst_vld, `VDC.dc_vls);
end

'''
s = s.replace(anchor, probe + anchor)
open(p, "w").write(s)
print("p256 ok")
