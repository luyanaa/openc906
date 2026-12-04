import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
ANCH = "// Opt-in with +RVV_DBG.\n"
assert s.count(ANCH) == 1, "anchor %d" % s.count(ANCH)
NEW = """// Same question as +RVV_DBG51 but change-triggered, which is the pattern that has
// worked: the start qualification of every vector access, as it changes.  +RVV_DBG52
wire [30:0] dbg52_sig = {`VCORE.idu_lsu_ex1_sel, `VCORE.idu_rvv_lsu_owns_ex1,
                         `VCORE.rvv_vec_score_ok, `VCORE.rvv_lsu_seq_busy,
                         `VCORE.rvv_lsu_seq_req, `VCORE.rvv_mem_inst,
                         `VCORE.rvv_idu_ex1_inst[6:0], `VSEQ.state,
                         `VSEQ.vd_r};
reg [30:0] dbg52_q;
always @(posedge clk) begin
  dbg52_q <= dbg52_sig;
  if ($test$plusargs("RVV_DBG52") && (dbg52_sig != dbg52_q))
    $display("%0t W2 sel=%b owns=%b score=%b busy=%b req=%b meminst=%b op=%h st=%0d vd=%0d",
      $time, `VCORE.idu_lsu_ex1_sel, `VCORE.idu_rvv_lsu_owns_ex1,
      `VCORE.rvv_vec_score_ok, `VCORE.rvv_lsu_seq_busy, `VCORE.rvv_lsu_seq_req,
      `VCORE.rvv_mem_inst, `VCORE.rvv_idu_ex1_inst[6:0], `VSEQ.state, `VSEQ.vd_r);
end

""" + ANCH
s = s.replace(ANCH, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
