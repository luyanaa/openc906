import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
ANCH = "// Opt-in with +RVV_DBG.\n"
assert s.count(ANCH) == 1, "anchor %d" % s.count(ANCH)
NEW = """// Who the fill buffer thinks a bus response belongs to.  A refill that comes
// back is routed by the rid FIFO, so a wrong owner silently drops it and the
// entry waits in REF_1 for ever.  +RVV_DBG46
reg [15:0] dbg46_cnt;
always @(posedge clk) begin
  if (dbg46_cnt != 16'hffff && ($time >= 15500)) dbg46_cnt <= dbg46_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG46") && $time >= 15500 && dbg46_cnt < 16'd300 &&
      (`VLFB.arb_rvalid || `VLFB.rid_fifo_create_en || `VLFB.rid_fifo_pop_en ||
       (|`VLFB.bus_cmplt)))
    $display("%0t T rv=%b arbv=%b arbid=%h biuv=%b biurid=%h sel=%0d fin=%b cm=%b | bp=%0d cfp=%0d rfp=%0d fifo=%0d%0d%0d%0d%0d%0d%0d%0d | evld=%b st1=%0d",
      $time, `VLFB.rvalid, `VLFB.arb_rvalid, `VLFB.arb_rid,
      `VLFB.biu_lsu_rvalid, `VLFB.biu_lsu_rid, `VLFB.rid_sel, `VLFB.rid_final,
      `VLFB.bus_cmplt, `VLFB.lfb_bus_ptr, `VLFB.rid_fifo_create_ptr,
      `VLFB.rid_fifo_pop_ptr,
      `VLFB.rid_fifo[0], `VLFB.rid_fifo[1], `VLFB.rid_fifo[2], `VLFB.rid_fifo[3],
      `VLFB.rid_fifo[4], `VLFB.rid_fifo[5], `VLFB.rid_fifo[6], `VLFB.rid_fifo[7],
      `VLFB.lfb_entry_vld, `VLFB.x_aq_lsu_lfb_entry_1.lfb_cur_state);
end

""" + ANCH
s = s.replace(ANCH, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
