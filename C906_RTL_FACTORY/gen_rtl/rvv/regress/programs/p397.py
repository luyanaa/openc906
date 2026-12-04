#!/usr/bin/env python3
"""Step 2bz, second probe: what target does the branch actually produce?

The failing program's branch lands such that the first two instructions of its
target block never run.  Two explanations are left: the target is computed 8 bytes
too high, or the fetch after the changeflow starts late.  `rtu_ifu_chgflw_pc` is
the RTU's own changeflow target, so it separates them.
"""
TB = "/grid/openc906/smart_run/logical/tb/tb.v"

ANCHOR = "// Opt-in with +RVV_DBG."

block = r'''
// Every changeflow target the RTU hands the IFU.  +RVV_DBG78
wire [16:0] dbg78_sig = {`VCORE.rtu_yy_xx_flush, `VCORE.rtu_ifu_chgflw_pc[15:0]};
reg [16:0] dbg78_q;
reg [15:0] dbg78_cnt;
initial dbg78_cnt = 16'd0;
always @(posedge clk) begin
  dbg78_q <= dbg78_sig;
  if ($test$plusargs("RVV_DBG78") && dbg78_sig != dbg78_q && dbg78_cnt != 16'hffff) begin
    dbg78_cnt = dbg78_cnt + 16'd1;
    $display("%0t P1 chgflw_pc=%h flush=%b", $time,
      `VCORE.rtu_ifu_chgflw_pc[15:0], `VCORE.rtu_yy_xx_flush);
  end
end


'''

src = open(TB).read()
assert src.count(ANCHOR) == 1
assert "RVV_DBG78" not in src
src = src.replace(ANCHOR, block.lstrip("\n") + ANCHOR, 1)
open(TB, "w").write(src)
print("patched tb.v with DBG78")
