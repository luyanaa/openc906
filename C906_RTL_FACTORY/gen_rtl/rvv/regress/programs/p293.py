import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
ANCH = "// Opt-in with +RVV_DBG.\n"
assert s.count(ANCH) == 1, "anchor %d" % s.count(ANCH)
CTRL = "`VCORE.x_aq_idu_top.x_aq_idu_id_ctrl"
NEW = ("""// Every vector instruction as it is piped down to EX1, with the EU field the
// decoder produced.  A vector load/store must carry VEC *and* LSU here, so a
// second consecutive load that arrives without them was mis-decoded upstream.
// +RVV_DBG53
`define VCTRL `VCORE.x_aq_idu_top.x_aq_idu_id_ctrl
reg [15:0] dbg53_cnt;
always @(posedge clk) begin
  if (dbg53_cnt != 16'hffff) dbg53_cnt <= dbg53_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG53") && `VCTRL.ctrl_pipedown_inst_vld &&
      `VCTRL.ctrl_pipedown_eu_sel[7] && dbg53_cnt < 16'd2000)
    $display("%%0t V3 eu=%%b ex1inst=%%h lsuinst=%%h func=%%h | vecfull=%%b lsufull=%%b",
      $time, `VCTRL.ctrl_pipedown_eu_sel, `VCORE.rvv_idu_ex1_inst,
      `VCORE.idu_lsu_ex1_inst, `VCORE.idu_lsu_ex1_func,
      `VCORE.vidu_idu_vec_full, `VCORE.lsu_idu_full);
end

""" + ANCH)
s = s.replace(ANCH, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
