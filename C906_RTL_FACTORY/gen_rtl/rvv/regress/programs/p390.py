#!/usr/bin/env python3
"""Step 2bw: the cycle the scalar load stops being an instruction the LSU will run.

The previous step left one question: the IDU presents the scalar `lw` to the AG
and the cache is never asked to accept it, because `ag_dc_create_vld` needs
`ag_pipe_dp_sel = ag_dp_sel || ag_req_buffer_vld` and `ag_dp_sel` is the IDU's
`idu_lsu_ex1_dp_sel`.  This probe arms once (the AG holding 0x2000, or the branch
unit going global-full, whichever comes first) and then prints every cycle for a
fixed window, so the handshake is visible beat by beat rather than on change.
"""
TB = "/grid/openc906/smart_run/logical/tb/tb.v"

ANCHOR = "// Opt-in with +RVV_DBG."

block = r'''
// The IDU-to-AG handshake, cycle by cycle, from the moment the scalar read-back
// starts to the moment the core stops.  +RVV_DBG75
reg        dbg75_on;
reg [7:0]  dbg75_n;
always @(posedge clk) begin
  if (!dbg75_on) begin
    if ($test$plusargs("RVV_DBG75")
        && ((`VAG.ag_pipe_addr[15:0] == 16'h2000 && `VAG.ag_pipe_inst_vld)
            || `VCORE.iu_idu_bju_global_full)) begin
      dbg75_on <= 1'b1;
      dbg75_n  <= 8'd0;
    end
  end else if (dbg75_n != 8'hff) begin
    dbg75_n <= dbg75_n + 8'd1;
    $display("%0t P5 sel=%b dp=%b gck=%b | psel=%b pdp=%b piv=%b addr=%h | dcinst=%b create=%b | st=%b bjug=%b lsug=%b stbidle=%b",
      $time, `VAG.idu_lsu_ex1_sel, `VAG.idu_lsu_ex1_dp_sel, `VAG.idu_lsu_ex1_gateclk_sel,
      `VAG.ag_pipe_sel, `VAG.ag_pipe_dp_sel, `VAG.ag_pipe_inst_vld, `VAG.ag_pipe_addr[15:0],
      `VDC.dc_inst_vld, `VDC.ag_dc_create_vld, `VAG.ag_stall,
      `VCORE.iu_idu_bju_global_full, `VCORE.lsu_idu_global_full, `VSTB.stb_xx_idle);
  end
end


'''

src = open(TB).read()
assert src.count(ANCHOR) == 1
assert "RVV_DBG75" not in src
src = src.replace(ANCHOR, block.lstrip("\n") + ANCHOR, 1)
open(TB, "w").write(src)
print("patched tb.v with DBG75")
