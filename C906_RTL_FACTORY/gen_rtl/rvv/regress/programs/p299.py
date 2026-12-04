import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
ANCH = "// Opt-in with +RVV_DBG.\n"
assert s.count(ANCH) == 1, "anchor %d" % s.count(ANCH)
NEW = """// Where a beat's address comes from.  Four candidates feed it, and only one of
// them is the beat's own.  Change-triggered.  +RVV_DBG56
wire [77:0] dbg56_sig = {`VAG.vlsu_beat_req, `VAG.vsplit_busy,
                         `VAG.ag_req_buffer_vld_rep2, `VAG.vsplit_first_beat,
                         `VAG.ag_pipe_addr[15:0], `VAG.ag_pipe_addr_offset[15:0],
                         `VAG.ag_pipe_src0_data[15:0],
                         `VAG.ag_req_buffer_src1_data[15:0],
                         `VAG.vsplit_start_off[15:0]};
reg [77:0] dbg56_q;
always @(posedge clk) begin
  dbg56_q <= dbg56_sig;
  if ($test$plusargs("RVV_DBG56") && (dbg56_sig != dbg56_q))
    $display("%0t A6 breq=%b vsb=%b rbv2=%b first=%b | addr=%h off=%h src0=%h bufs1=%h soff=%h",
      $time, `VAG.vlsu_beat_req, `VAG.vsplit_busy, `VAG.ag_req_buffer_vld_rep2,
      `VAG.vsplit_first_beat, `VAG.ag_pipe_addr[15:0],
      `VAG.ag_pipe_addr_offset[15:0], `VAG.ag_pipe_src0_data[15:0],
      `VAG.ag_req_buffer_src1_data[15:0], `VAG.vsplit_start_off[15:0]);
end

""" + ANCH
s = s.replace(ANCH, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
