import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
ANCH = "// Opt-in with +RVV_DBG.\n"
assert s.count(ANCH) == 1, "anchor %d" % s.count(ANCH)
NEW = """// The three fill-buffer rings, printed whenever any of them moves.  A ring
// pointer can only serve the entry it names, so a pointer that names an entry
// with nothing to do freezes the buffer with everything else still in it.
// +RVV_DBG48
wire [36:0] dbg48_sig = {`VLFB.lfb_rdl_ptr, `VLFB.lfb_bus_ptr,
                         `VLFB.lfb_create_ptr, `VLFB.lfb_pop_ptr,
                         `VLFB.lfb_entry_rdl_req, `VLFB.lfb_entry_vld,
                         `VLFB.x_aq_lsu_lfb_entry_3.lfb_cur_state,
                         `VLFB.x_aq_lsu_lfb_entry_2.lfb_cur_state,
                         `VLFB.x_aq_lsu_lfb_entry_1.lfb_cur_state};
reg [36:0] dbg48_sig_q;
reg [15:0] dbg48_cnt;
always @(posedge clk) begin
  dbg48_sig_q <= dbg48_sig;
  if (dbg48_cnt != 16'hffff) dbg48_cnt <= dbg48_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG48") && (dbg48_sig != dbg48_sig_q) &&
      dbg48_cnt > 16'd1200 && dbg48_cnt < 16'd1600)
    $display("%0t V rdlp=%0d bsp=%0d cp=%0d pp=%0d rdlreq=%b rgnt=%b rcpl=%b arv=%b evld=%b st1..3=%0d%0d%0d",
      $time, `VLFB.lfb_rdl_ptr, `VLFB.lfb_bus_ptr, `VLFB.lfb_create_ptr,
      `VLFB.lfb_pop_ptr, `VLFB.lfb_entry_rdl_req, `VLFB.rdl_lfb_grant,
      `VLFB.rdl_lfb_cmplt, `VLFB.lfb_entry_arvalid, `VLFB.lfb_entry_vld,
      `VLFB.x_aq_lsu_lfb_entry_1.lfb_cur_state,
      `VLFB.x_aq_lsu_lfb_entry_2.lfb_cur_state,
      `VLFB.x_aq_lsu_lfb_entry_3.lfb_cur_state);
end

""" + ANCH
s = s.replace(ANCH, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
