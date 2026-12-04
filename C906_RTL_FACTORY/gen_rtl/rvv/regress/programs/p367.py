p='/grid/openc906/smart_run/logical/tb/tb.v'
s=open(p).read()
probe = r'''
// The store's walk waits in S_WAITENG for the vector engine to go idle and the
// engine never does.  Per-cycle, both ends of that handshake.  +RVV_DBG62
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG62") && $time >= 17550000 && $time <= 18500000)
    $display("%0t W6 st=%0d engidle=%b ubusy=%b membusy=%b instready=%b | iss=%b ready=%b lsusel=%b istall=%b commit=%b inst=%h",
      $time, `VSEQ.state, `VSEQ.eng_idle, `VCORE.rvv_unit_busy,
      `VCORE.rvv_mem_busy, `VCORE.rvv_unit_inst_ready, `VCORE.idu_rvv_issue,
      `VCORE.idu_rvv_ready, `VCORE.idu_lsu_ex1_sel, `VCTRL.ctrl_ex1_internal_stall,
      `VCTRL.rtu_idu_commit, `VCORE.rvv_idu_ex1_inst);
end

'''
anchor='\n// Opt-in with +RVV_DBG.\n'
assert s.count(anchor)==1
s=s.replace(anchor, probe+anchor, 1)
open(p,'w').write(s)
print("OK")
