import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
ANCH = "// Opt-in with +RVV_DBG.\n"
assert s.count(ANCH) == 1, "anchor %d" % s.count(ANCH)
NEW = """// The three rings of the fill buffer, once the machine has stopped: an entry
// can only be served when the ring pointer names it, so a pointer that names an
// entry with nothing to do freezes the whole buffer.  +RVV_DBG47
reg [15:0] dbg47_cnt;
always @(posedge clk) begin
  if ($time < 17900000) dbg47_cnt <= 16'd0;
  else if (dbg47_cnt != 16'hffff) dbg47_cnt <= dbg47_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG47") && $time >= 17900000 && dbg47_cnt < 16'd12)
    $display("%0t U rdlp=%0d rdlreq=%b rgnt=%b rcpl=%b | bsp=%0d cp=%0d pp=%0d arv=%b | st=%0d%0d%0d%0d%0d%0d%0d%0d | evld=%b wbstall=%b",
      $time, `VLFB.lfb_rdl_ptr, `VLFB.lfb_entry_rdl_req, `VLFB.rdl_lfb_grant,
      `VLFB.rdl_lfb_cmplt, `VLFB.lfb_bus_ptr, `VLFB.lfb_create_ptr,
      `VLFB.lfb_pop_ptr, `VLFB.lfb_entry_arvalid,
      `VLFB.x_aq_lsu_lfb_entry_0.lfb_cur_state, `VLFB.x_aq_lsu_lfb_entry_1.lfb_cur_state,
      `VLFB.x_aq_lsu_lfb_entry_2.lfb_cur_state, `VLFB.x_aq_lsu_lfb_entry_3.lfb_cur_state,
      `VLFB.x_aq_lsu_lfb_entry_4.lfb_cur_state, `VLFB.x_aq_lsu_lfb_entry_5.lfb_cur_state,
      `VLFB.x_aq_lsu_lfb_entry_6.lfb_cur_state, `VLFB.x_aq_lsu_lfb_entry_7.lfb_cur_state,
      `VLFB.lfb_entry_vld, `VLFB.lfb_entry_ld_wo_stall);
end

""" + ANCH
s = s.replace(ANCH, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
