import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p).read()
old = """  if ($test$plusargs("RVV_DBG30") && $time >= 12490000 && $time <= 12640000)"""
new = """  if ($test$plusargs("RVV_DBG30") && $time >= 12300 && $time <= 13300)"""
assert s.count(old) == 1
s = s.replace(old, new)
old2 = """      `VDC.dc_cache_hit, `VDC.dc_cache_miss, `VDC.lfb_dc_hit_addr,
      `VDC.dc_pa[15:0]);"""
new2 = """      `VDC.dc_cache_hit, `VDC.dc_cache_miss, `VDC.lfb_dc_hit_addr,
      `VDC.dc_pa[15:0]);
always @(posedge clk)
  if ($test$plusargs("RVV_DBG30") && $time >= 12300 && $time <= 13300)
    $display("%0t Y stt=%0h bn=%0h bcr=%b stag=%0h dtag=%0h sv=%b stv=%b stake=%b breq=%b | pa=%0h addr=%0h",
      $time, `VSEQ.state, `VSEQ.beat_no, `VSEQ.beat_created, `VSEQ.stage_tag,
      `VDC.dc_stage_tag, `VDC.dc_stage_vld, `VSEQ.st_vld, `VSEQ.st_ack,
      `VSEQ.beat_req, `VDC.dc_pa[15:0], `VAG.ag_addr[15:0]);"""
assert s.count(old2) == 1
s = s.replace(old2, new2)
io.open(p, "w").write(s)
print("probe window+fields fixed")
