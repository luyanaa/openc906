p = "smart_run/logical/tb/tb.v"
s = open(p).read()
anchor = "// What the STB is actually handed, at the create that feeds it.  +RVV_DBG12"
assert s.count(anchor) == 1, s.count(anchor)
probe = '''// +RVV_DBG38  one line per sequencer state change: what the walk thinks it is doing
reg [2:0] d38_q;
always @(posedge clk) begin
  d38_q <= `VSEQ.state;
  if ($test$passRVV_DBG38mark) begin end
  if ($test$plusargs("RVV_DBG38") && (`VSEQ.state != d38_q))
    $display("%0t Q stt=%0d ele=%0h bn=%0h n_b=%0h vl_r=%0h sew_r=%0h perb=%0h store=%b start=%b done=%b busy=%b vd=%0h",
      $time, `VSEQ.state, `VSEQ.ele, `VSEQ.beat_no, `VSEQ.n_b, `VSEQ.vl_r,
      `VSEQ.sew_r, `VSEQ.perb, `VSEQ.store_r, `VSEQ.start, `VSEQ.done,
      `VSEQ.busy, `VSEQ.vd_r);
end

'''
probe = probe.replace('  if ($test$passRVV_DBG38mark) begin end\n', '')
s = s.replace(anchor, probe + anchor)
open(p, "w").write(s)
print("p246 ok")
