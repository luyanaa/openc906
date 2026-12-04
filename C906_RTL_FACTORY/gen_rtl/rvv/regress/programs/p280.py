import io, sys
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
ANCH = "// Opt-in with +RVV_DBG.\n"
assert s.count(ANCH) == 1, "anchor count %d" % s.count(ANCH)
NEW = """// What each fill-buffer entry is waiting for, once the vector walk has handed it
// the beat.  The question this answers: an entry is valid but not asking for the
// bus -- which state is it in, and does the bus pointer ever name it?
// +RVV_DBG45
reg [15:0] dbg45_cnt;
always @(posedge clk) begin
  if (dbg45_cnt != 16'hffff) dbg45_cnt <= dbg45_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG45") && dbg45_cnt < 16'd400 &&
      (|`VLFB.lfb_entry_vld))
    $display("%0t S bp=%0d cp=%0d pp=%0d arv=%b rdy=%b ard=%b refd=%b | st0..3=%0d%0d%0d%0d | evld=%b",
      $time, `VLFB.lfb_bus_ptr, `VLFB.lfb_create_ptr, `VLFB.lfb_pop_ptr,
      `VLFB.lfb_entry_arvalid, `VLFB.lfb_entry_bus_rdy, `VLFB.arready,
      `VLFB.lfb_entry_ref_done,
      `VLFB.x_aq_lsu_lfb_entry_0.lfb_cur_state,
      `VLFB.x_aq_lsu_lfb_entry_1.lfb_cur_state,
      `VLFB.x_aq_lsu_lfb_entry_2.lfb_cur_state,
      `VLFB.x_aq_lsu_lfb_entry_3.lfb_cur_state,
      `VLFB.lfb_entry_vld);
end

""" + ANCH
s = s.replace(ANCH, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
