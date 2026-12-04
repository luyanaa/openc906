import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
ANCH = "// Opt-in with +RVV_DBG.\n"
assert s.count(ANCH) == 1, "anchor %d" % s.count(ANCH)
NEW = """// The vector walk, one line per change: which beat it asks for, at which address,
// and whether a delivery actually arrived for that beat.  +RVV_DBG50
wire [78:0] dbg50_sig = {`VSEQ.ele, `VSEQ.state, `VSEQ.beat_no, `VSEQ.deliv_cnt,
                         `VSEQ.beat_ok_r, `VSEQ.beat_idx_r, `VSEQ.vd_r,
                         `VSEQ.store_r, `VSEQ.lsu_data_vld, `VSEQ.data_seen,
                         `VDC.dc_pa[15:0]};
reg [78:0] dbg50_q;
always @(posedge clk) begin
  dbg50_q <= dbg50_sig;
  if ($test$plusargs("RVV_DBG50") && (dbg50_sig != dbg50_q))
    $display("%0t Z st=%0d ele=%0d bp=%0d deliv=%0d ok=%b idx=%0d vd=%0d %s pa=%h dvld=%b seen=%b",
      $time, `VSEQ.state, `VSEQ.ele, `VSEQ.beat_no, `VSEQ.deliv_cnt,
      `VSEQ.beat_ok_r, `VSEQ.beat_idx_r, `VSEQ.vd_r,
      `VSEQ.store_r ? "st" : "ld", `VDC.dc_pa[15:0], `VSEQ.lsu_data_vld,
      `VSEQ.data_seen);
end

""" + ANCH
s = s.replace(ANCH, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
