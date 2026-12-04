#!/usr/bin/env python3
"""Step 2bv: does the data cache ever take the scalar load?

DBG73 prints, on any change of the tuple below, the retire PC (so the last
committed instruction is identifiable), the cache's accept strobe and its
request-valid register, and the store buffer's occupancy (the STB entry that
the previous step found blocking the load).
"""
TB = "/grid/openc906/smart_run/logical/tb/tb.v"

DEFS_ANCHOR = "`define VAG   `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag\n"
DEF_ADD = "`define VSTB  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_stb\n"

ANCHOR = "// Opt-in with +RVV_DBG."

block = r'''
// Who committed last, and did the cache take the access.  A scalar load that
// the AG presents and the cache never accepts retires with no data, which is
// what a wait-for-operand branch behind it looks like from the IDU side.
// +RVV_DBG73
wire [26:0] dbg73_sig = {`VCORE.rtu_hpcp_retire_inst_vld, `VCORE.rtu_hpcp_retire_pc[15:0],
                         `VDC.dc_inst_vld, `VDC.ag_dc_create_vld,
                         `VAG.ag_dc_inst_vld_dp, `VAG.ag_pipe_dp_sel,
                         `VAG.ag_req_buffer_vld,
                         `VSTB.stb_xx_idle, `VSTB.stb_entry_vld[3:0]};
reg [26:0] dbg73_q;
reg [15:0] dbg73_cnt;
always @(posedge clk) begin
  dbg73_q <= dbg73_sig;
  if (dbg73_cnt != 16'hffff) dbg73_cnt <= dbg73_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG73") && (dbg73_sig != dbg73_q) && dbg73_cnt < 16'd30000)
    $display("%0t P3 retire=%b pc=%h | dcinst=%b create=%b | agdp=%b pdp=%b rbv=%b | stbidle=%b stbvld=%b",
      $time, `VCORE.rtu_hpcp_retire_inst_vld, `VCORE.rtu_hpcp_retire_pc[15:0],
      `VDC.dc_inst_vld, `VDC.ag_dc_create_vld, `VAG.ag_dc_inst_vld_dp,
      `VAG.ag_pipe_dp_sel, `VAG.ag_req_buffer_vld, `VSTB.stb_xx_idle,
      `VSTB.stb_entry_vld[3:0]);
end


'''

src = open(TB).read()
assert src.count(DEFS_ANCHOR) == 1, "define anchor"
assert "define VSTB" not in src.replace("`define VSTB  `CPU",""), "VSTB already defined"
assert src.count(ANCHOR) == 1, "probe anchor"
assert "RVV_DBG73" not in src, "probe already present"
src = src.replace(DEFS_ANCHOR, DEFS_ANCHOR + DEF_ADD, 1)
src = src.replace(ANCHOR, block.lstrip("\n") + ANCHOR, 1)
open(TB, "w").write(src)
print("patched tb.v with DBG73")
