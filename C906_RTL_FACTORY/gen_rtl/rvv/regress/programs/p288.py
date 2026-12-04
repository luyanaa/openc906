import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
ANCH = "// Opt-in with +RVV_DBG.\n"
assert s.count(ANCH) == 1, "anchor %d" % s.count(ANCH)
STB = "`CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_stb"
NEW = ("""// Does a scalar store that never reaches memory get as far as the store buffer?
// Printed whenever the buffer's occupancy or the handover changes.  +RVV_DBG49
wire [22:0] dbg49_sig = {%(s)s.stb_entry_vld, %(s)s.stb_create_ptr,
                         %(s)s.stb_pop_ptr, %(s)s.lfb_stb_done,
                         `VDC.dc_stb_req, `VDC.dc_pa[11:0]};
reg [22:0] dbg49_sig_q;
always @(posedge clk) begin
  dbg49_sig_q <= dbg49_sig;
  if ($test$plusargs("RVV_DBG49") && (dbg49_sig != dbg49_sig_q))
    $display("%%0t Y evld=%%b cp=%%0d pp=%%0d dcreq=%%b pa=%%h lfbdone=%%b full=%%b idle=%%b",
      $time, %(s)s.stb_entry_vld, %(s)s.stb_create_ptr, %(s)s.stb_pop_ptr,
      `VDC.dc_stb_req, `VDC.dc_pa[11:0], %(s)s.lfb_stb_done,
      %(s)s.stb_full, %(s)s.stb_xx_idle);
end

""" % {"s": STB}) + ANCH
s = s.replace(ANCH, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
