p='/grid/openc906/smart_run/logical/tb/tb.v'
s=open(p).read()
old = '''always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG62") && $time >= 17550000 && $time <= 18500000)
    $display("%0t W6 st=%0d engidle=%b ubusy=%b membusy=%b instready=%b | iss=%b ready=%b lsusel=%b istall=%b commit=%b inst=%h",
      $time, `VSEQ.state, `VSEQ.eng_idle, `VCORE.rvv_unit_busy,
      `VCORE.rvv_mem_busy, `VCORE.rvv_unit_inst_ready, `VCORE.idu_rvv_issue,
      `VCORE.idu_rvv_ready, `VCORE.idu_lsu_ex1_sel, `VCTRL.ctrl_ex1_internal_stall,
      `VCTRL.rtu_idu_commit, `VCORE.rvv_idu_ex1_inst);
end'''
assert s.count(old)==1
new = '''// A $time window prints nothing in this tb (the plusarg-gated windows of
// +RVV_DBG47/51 were silent for the same reason), so the window here is
// "the first cycles the sequencer spends in S_WAITENG".
reg [9:0] dbg62_cnt;
always @(posedge clk) begin
  if (`VSEQ.state == 3'd5) begin
    if (dbg62_cnt != 10'h3ff) dbg62_cnt <= dbg62_cnt + 10'd1;
    if ($test$plusargs("RVV_DBG62") && dbg62_cnt < 10'd400)
      $display("%0t W6 n=%0d engidle=%b ubusy=%b membusy=%b instready=%b | iss=%b ready=%b lsusel=%b istall=%b commit=%b ex1inst=%h",
        $time, dbg62_cnt, `VSEQ.eng_idle, `VCORE.rvv_unit_busy,
        `VCORE.rvv_mem_busy, `VCORE.rvv_unit_inst_ready, `VCORE.idu_rvv_issue,
        `VCORE.idu_rvv_ready, `VCORE.idu_lsu_ex1_sel, `VCTRL.ctrl_ex1_internal_stall,
        `VCTRL.rtu_idu_commit, `VCORE.rvv_idu_ex1_inst);
  end
end'''
s=s.replace(old,new,1)
open(p,'w').write(s)
print("OK")
