p='/grid/openc906/smart_run/logical/tb/tb.v'
s=open(p).read()
old='''reg [15:0] dbg58_cnt;
always @(posedge clk) begin
  if (dbg58_cnt != 16'hffff) dbg58_cnt <= dbg58_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG58") && dbg58_cnt < 16'd2000) begin'''
assert s.count(old)==1
s=s.replace(old,'''reg [15:0] dbg58_cnt;
always @(posedge clk) begin
  if (dbg58_cnt != 16'hffff) dbg58_cnt <= dbg58_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG58") && dbg58_cnt < 16'd30000) begin''',1)
old2='''    if (`VSEQ.st_vld && `VSEQ.st_ack)
      $display("%0t S8 TAKE  vd_r=%0d data=%h bytes=%b beat=%0d dcpa=%h inst=%h",
        $time, `VSEQ.vd_r, `VSEQ.pres_data, `VSEQ.st_bytes, `VSEQ.beat_no,
        `VDC.dc_pa, `VCORE.rvv_idu_ex1_inst);'''
assert s.count(old2)==1
s=s.replace(old2,'''    if (`VSEQ.st_vld && `VSEQ.st_ack)
      $display("%0t S8 TAKE  vd_r=%0d data=%h bytes=%b beat=%0d dcpa=%h inst=%h",
        $time, `VSEQ.vd_r, `VSEQ.pres_data, `VSEQ.st_bytes, `VSEQ.beat_no,
        `VDC.dc_pa, `VCORE.rvv_idu_ex1_inst);
    // the load side: what came back and which beat it was attributed to
    if (`VSEQ.lsu_data_vld && !`VSEQ.lsu_data_vld_q)
      $display("%0t S8 DELIV data=%h bytes=%b cnt=%0d vd_r=%0d beat=%0d",
        $time, `VSEQ.lsu_data, `VSEQ.lsu_bytes_vld, `VSEQ.deliv_cnt,
        `VSEQ.vd_r, `VSEQ.beat_no);''',1)
open(p,'w').write(s)
print("OK")
