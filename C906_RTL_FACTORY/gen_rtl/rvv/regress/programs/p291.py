import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
ANCH = "// Opt-in with +RVV_DBG.\n"
assert s.count(ANCH) == 1, "anchor %d" % s.count(ANCH)
NEW = """// Why the second vector load never starts: print the whole start qualification
// every cycle of the window, not on change.  +RVV_DBG51
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG51") && $time >= 17250000 && $time <= 17620000)
    $display("%0t X sel=%b f11=%b owns=%b score=%b busy=%b req=%b | ex1inst=%h | st=%0d ele=%0d vd=%0d",
      $time, `VCORE.idu_lsu_ex1_sel, `VCORE.idu_lsu_ex1_func[11],
      `VCORE.idu_rvv_lsu_owns_ex1, `VCORE.rvv_vec_score_ok,
      `VCORE.rvv_lsu_seq_busy, `VCORE.rvv_lsu_seq_req,
      `VCORE.rvv_idu_ex1_inst, `VSEQ.state, `VSEQ.ele, `VSEQ.vd_r);
end

""" + ANCH
s = s.replace(ANCH, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
