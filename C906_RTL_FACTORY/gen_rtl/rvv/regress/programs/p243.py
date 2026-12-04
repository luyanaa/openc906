p = "smart_run/logical/tb/tb.v"
s = open(p).read()
anchor = "// What the STB is actually handed, at the create that feeds it.  +RVV_DBG12"
assert s.count(anchor) == 1, s.count(anchor)
probe = '''// +RVV_DBG36  each LSU delivery the seq sees, and what the seq writes to the RF
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG36")) begin
    if (`VSEQ.lsu_data_vld && !`VSEQ.lsu_data_vld_q)
      $display("%0t D deliv=%0h data=%h dcpa=%0h bv=%0h shift=%0h",
        $time, `VSEQ.deliv_cnt, `VSEQ.lsu_data, `VDC.dc_pa[15:0],
        `VDC.dc_bytes_vld[7:0], `VDC.vlsu_lsu_data_shift[3:0]);
    if (`VCORE.rvv_seq_we)
      $display("%0t W2 ele=%0h wbank=%b wrow=%0h dw=%h deliv=%0h bidx=%0h bok=%b dwr=%h",
        $time, `VSEQ.ele, `VCORE.rvv_seq_wr_bank, `VCORE.rvv_seq_wr_row,
        `VCORE.rvv_seq_wr_dw, `VSEQ.deliv_cnt, `VSEQ.beat_idx_r, `VSEQ.beat_ok_r,
        `VCORE.rvv_seq_wr_dw);
  end
end

'''
s = s.replace(anchor, probe + anchor)
open(p, "w").write(s)
print("p243 ok")
