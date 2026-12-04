#!/usr/bin/env python3
"""Step 2bv, second probe: is the 0x2004 access a load or a store?

The trace so far says the instruction at 0x54 -- `lw t3, 4(a1)`, address 0x2004
-- never completes while the AG and the DC are both empty, and that an STB entry
appears at the same time.  A load that the cache classifies as a store would
never write a destination register, which is exactly what the branch unit's
wait-for-operand looks like from the IDU side.  This probe prints the function
bits the AG hands to the cache and the cache's own decode of them.
"""
TB = "/grid/openc906/smart_run/logical/tb/tb.v"

DEFS_ANCHOR = "`define VAG   `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag\n"
ANCHOR = "// Opt-in with +RVV_DBG."

block = r'''
// The AG's function bits for the access in the pipe, and the cache's decoded
// load/store from the same bits.  +RVV_DBG74
wire [31:0] dbg74_sig = {`VDC.ag_dc_create_vld, `VDC.ag_dc_addr[15:0],
                         `VDC.dc_func[3:0], `VDC.dc_ld_inst, `VDC.dc_st_inst,
                         `VDC.dc_vls, `VDC.dc_bytes_vld,
                         `VAG.ag_ptw_func[6:0], `VAG.ag_inst_store};
reg [31:0] dbg74_q;
reg [15:0] dbg74_cnt;
always @(posedge clk) begin
  dbg74_q <= dbg74_sig;
  if (dbg74_cnt != 16'hffff) dbg74_cnt <= dbg74_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG74") && (dbg74_sig != dbg74_q) && dbg74_cnt < 16'd30000)
    $display("%0t PA create=%b pa=%h func=%h ld=%b st=%b vls=%b be=%h | agfunc=%h agst=%b",
      $time, `VDC.ag_dc_create_vld, `VDC.ag_dc_addr[15:0], `VDC.dc_func[3:0],
      `VDC.dc_ld_inst, `VDC.dc_st_inst, `VDC.dc_vls, `VDC.dc_bytes_vld,
      `VAG.ag_ptw_func[6:0], `VAG.ag_inst_store);
end


'''

src = open(TB).read()
assert src.count(DEFS_ANCHOR) == 1
assert src.count(ANCHOR) == 1
assert "RVV_DBG74" not in src
src = src.replace(ANCHOR, block.lstrip("\n") + ANCHOR, 1)
open(TB, "w").write(src)
print("patched tb.v with DBG74")
