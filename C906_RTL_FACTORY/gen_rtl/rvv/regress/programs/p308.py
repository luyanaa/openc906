import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
ANCH = "// Opt-in with +RVV_DBG.\n"
assert s.count(ANCH) == 1, "anchor %d" % s.count(ANCH)
NEW = """// The two gates beat_req depends on that nothing else prints: beat_created and the
// DC stage's tag.  Change-triggered.  +RVV_DBG57
wire [15:0] dbg57_sig = {`VSEQ.busy, `VSEQ.state, `VSEQ.store_r, `VSEQ.data_seen,
                         `VSEQ.beat_created, `VSEQ.beat_no, `VSEQ.stage_busy,
                         `VSEQ.stage_tag};
reg [15:0] dbg57_q;
always @(posedge clk) begin
  dbg57_q <= dbg57_sig;
  if ($test$plusargs("RVV_DBG57") && (dbg57_sig != dbg57_q))
    $display("%0t B7 busy=%b st=%0d %s seen=%b created=%b bp=%0d | stage=%b tag=%0d mine=%b",
      $time, `VSEQ.busy, `VSEQ.state, `VSEQ.store_r ? "st" : "ld",
      `VSEQ.data_seen, `VSEQ.beat_created, `VSEQ.beat_no, `VSEQ.stage_busy,
      `VSEQ.stage_tag, `VSEQ.stage_mine);
end

""" + ANCH
s = s.replace(ANCH, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
