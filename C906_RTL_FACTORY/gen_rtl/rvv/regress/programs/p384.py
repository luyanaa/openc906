p='/grid/openc906/smart_run/logical/tb/tb.v'
s=open(p).read()
probe = r'''
// The retirement side of a vector memory access: who is still busy and who is
// waiting for whom, as it changes.  +RVV_DBG68
wire [13:0] dbg68_sig = {`VCORE.rvv_mem_done, `VCORE.rvv_lsu_seq_done,
                         `VCORE.rvv_mem_busy, `VCORE.rvv_unit_busy,
                         `VCORE.rvv_rtu_cmplt, `VCORE.rvv_rtu_no_op,
                         `VCTRL.rtu_idu_commit, `VCORE.idu_lsu_ex1_sel,
                         `VCORE.idu_rvv_lsu_owns_ex1, `VCORE.lsu_idu_full,
                         `VCORE.rvv_vec_score_ok, `VCTRL.ctrl_ex1_internal_stall,
                         `VCTRL.ctrl_ex1_eu_full, `VCORE.rvv_rtu_expt_vld};
reg [13:0] dbg68_q;
reg [15:0] dbg68_cnt;
always @(posedge clk) begin
  dbg68_q <= dbg68_sig;
  if (dbg68_cnt != 16'hffff) dbg68_cnt <= dbg68_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG68") && (dbg68_sig != dbg68_q) && dbg68_cnt < 16'd30000)
    $display("%0t P8 done=%b seqdone=%b membusy=%b ubusy=%b cmplt=%b noop=%b | commit=%b lsusel=%b owns=%b lsufull=%b score=%b istall=%b eufull=%b expt=%b",
      $time, `VCORE.rvv_mem_done, `VCORE.rvv_lsu_seq_done, `VCORE.rvv_mem_busy,
      `VCORE.rvv_unit_busy, `VCORE.rvv_rtu_cmplt, `VCORE.rvv_rtu_no_op,
      `VCTRL.rtu_idu_commit, `VCORE.idu_lsu_ex1_sel, `VCORE.idu_rvv_lsu_owns_ex1,
      `VCORE.lsu_idu_full, `VCORE.rvv_vec_score_ok,
      `VCTRL.ctrl_ex1_internal_stall, `VCTRL.ctrl_ex1_eu_full, `VCORE.rvv_rtu_expt_vld);
end

'''
anchor='\n// Opt-in with +RVV_DBG.\n'
assert s.count(anchor)==1
s=s.replace(anchor, probe+anchor, 1)
open(p,'w').write(s)
print("OK")
