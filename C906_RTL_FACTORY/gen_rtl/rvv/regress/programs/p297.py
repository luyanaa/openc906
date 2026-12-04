import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
ANCH = "// Opt-in with +RVV_DBG.\n"
assert s.count(ANCH) == 1, "anchor %d" % s.count(ANCH)
NEW = """// Which term of idu_lsu_ex1_sel is false while the second vector load sits in EX1.
// Everything here is the term itself, not a proxy.  +RVV_DBG55
wire [22:0] dbg55_sig = {`VCTRL.ex1_eu_sel, `VCTRL.lsu_idu_full,
                         `VCTRL.rtu_idu_commit, `VCTRL.ctrl_ex1_internal_stall,
                         `VCTRL.ctrl_ex1_eu_full, `VCTRL.rvv_lsu_owns_ex1,
                         `VCTRL.idu_lsu_ex1_sel};
reg [22:0] dbg55_q;
always @(posedge clk) begin
  dbg55_q <= dbg55_sig;
  if ($test$plusargs("RVV_DBG55") && (dbg55_sig != dbg55_q))
    $display("%0t V5 eu=%b full=%b cmt=%b istall=%b eufull=%b owns=%b | lsu_sel=%b fvls=%b",
      $time, `VCTRL.ex1_eu_sel, `VCTRL.lsu_idu_full, `VCTRL.rtu_idu_commit,
      `VCTRL.ctrl_ex1_internal_stall, `VCTRL.ctrl_ex1_eu_full,
      `VCTRL.rvv_lsu_owns_ex1, `VCTRL.idu_lsu_ex1_sel,
      `VCTRL.dp_ctrl_dis_inst_func[11]);
end

""" + ANCH
s = s.replace(ANCH, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
