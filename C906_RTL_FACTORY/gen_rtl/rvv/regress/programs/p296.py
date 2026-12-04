import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
ANCH = "// Opt-in with +RVV_DBG.\n"
assert s.count(ANCH) == 1, "anchor %d" % s.count(ANCH)
NEW = """// Both ends of the EU field at every pipedown, plus the raw vector instruction the
// ID stage registered: is the VEC-only pipedown a vector load with a wrong EU
// field, or a different instruction because the load was never piped down?
// +RVV_DBG54
`define VDP `VCORE.x_aq_idu_top.x_aq_idu_id_dp
reg [15:0] dbg54_cnt;
always @(posedge clk) begin
  if (dbg54_cnt != 16'hffff) dbg54_cnt <= dbg54_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG54") && `VCTRL.ctrl_pipedown_inst_vld &&
      dbg54_cnt < 16'd2000)
    $display("%0t V4 eupre=%b eupost=%b vecinst=%h split=%b",
      $time, `VCTRL.dp_ctrl_dis_inst_eu, `VCTRL.ctrl_dis_inst_eu,
      `VDP.ex1_vec_raw_inst, `VDP.dp_id_inst_data[`IDU_VEC_SPLIT_TYPE]);
end

""" + ANCH
s = s.replace(ANCH, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
