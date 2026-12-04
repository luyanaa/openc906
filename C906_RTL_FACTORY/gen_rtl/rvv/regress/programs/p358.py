import re, sys
p='/grid/openc906/smart_run/logical/tb/tb.v'
s=open(p).read()
probe = r'''
// What the sequencer is looking at the cycle it starts.  The vector EX1 payload
// register (`aq_rvv_idu_ex1_pack`) advances on !ctrl_dp_ex1_stall, while the LSU
// EX1 slot is held until the access is accepted -- so the two can name different
// instructions.  Every start, plus every store-data take, with both sides.
// +RVV_DBG58
reg [15:0] dbg58_cnt;
always @(posedge clk) begin
  if (dbg58_cnt != 16'hffff) dbg58_cnt <= dbg58_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG58") && dbg58_cnt < 16'd2000) begin
    if (`VSEQ.start && (`VSEQ.state == 3'd0))
      $display("%0t S8 START inst=%h vdin=%0d store=%b sew=%0d vl=%0d vst=%0d | ex1sel=%b owns=%b raw=%h",
        $time, `VCORE.rvv_idu_ex1_inst, `VCORE.rvv_idu_ex1_inst[11:7],
        `VCORE.rvv_lsu_seq_store, `VCORE.cp0_idu_vsew, `VCORE.cp0_idu_vl,
        `VCORE.cp0_idu_vstart, `VCORE.idu_lsu_ex1_sel,
        `VCORE.idu_rvv_lsu_owns_ex1, `VDP.ex1_vec_raw_inst);
    if (`VSEQ.st_vld && `VSEQ.st_ack)
      $display("%0t S8 TAKE  vd_r=%0d data=%h bytes=%b beat=%0d inst=%h",
        $time, `VSEQ.vd_r, `VSEQ.pres_data, `VSEQ.st_bytes, `VSEQ.beat_no,
        `VCORE.rvv_idu_ex1_inst);
  end
end

'''
anchor='\n// Opt-in with +RVV_DBG.\n'
assert s.count(anchor)==1
s=s.replace(anchor, probe+anchor, 1)
open(p,'w').write(s)
print("OK")
