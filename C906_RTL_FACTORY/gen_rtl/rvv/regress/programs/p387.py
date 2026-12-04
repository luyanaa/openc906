#!/usr/bin/env python3
"""Step 2bv: two probes for where the second access of the tree's R2b program stops.

P6 (DBG71): the IDU's ex1 stall terms, the two global-full wires that make
            ctrl_ex1_internal_stall, and the AG's buffer/walk state.
P9 (DBG72): the DC's load-reply terms for whatever is presented to it.

Both are change-triggered with a line cap, like every other probe in the tb.
"""
import sys

TB = "/grid/openc906/smart_run/logical/tb/tb.v"
ANCHOR = "// Opt-in with +RVV_DBG."

block = r'''
// The IDU's ex1 stall, term by term, plus the two wires that make its internal
// half: a branch entry waiting for an operand, and the AG's request buffer.
// +RVV_DBG71
wire [9:0] dbg71_sig = {`VCORE.iu_idu_bju_global_full, `VCORE.lsu_idu_global_full,
                         `VCTRL.ctrl_ex1_internal_stall, `VCTRL.ctrl_ex1_issue_stall,
                         `VCTRL.ctrl_ex1_eu_full, `VCORE.idu_lsu_ex1_sel,
                         `VAG.ag_req_buffer_vld, `VAG.vsplit_busy,
                         `VAG.vec_acc_vld, `VAG.ag_req_buffer_pop_vld};
reg [9:0] dbg71_q;
reg [15:0] dbg71_cnt;
always @(posedge clk) begin
  dbg71_q <= dbg71_sig;
  if (dbg71_cnt != 16'hffff) dbg71_cnt <= dbg71_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG71") && (dbg71_sig != dbg71_q) && dbg71_cnt < 16'd30000)
    $display("%0t P6 bjug=%b lsug=%b istall=%b ist=%b eufull=%b lsusel=%b | rbv=%b vsb=%b vacc=%b pop=%b",
      $time, `VCORE.iu_idu_bju_global_full, `VCORE.lsu_idu_global_full,
      `VCTRL.ctrl_ex1_internal_stall, `VCTRL.ctrl_ex1_issue_stall,
      `VCTRL.ctrl_ex1_eu_full, `VCORE.idu_lsu_ex1_sel,
      `VAG.ag_req_buffer_vld, `VAG.vsplit_busy, `VAG.vec_acc_vld,
      `VAG.ag_req_buffer_pop_vld);
end


// What the data cache is being asked for, and which term of dc_ld_reply is
// holding the answer back.  +RVV_DBG72
wire [42:0] dbg72_sig = {`VDC.ag_dc_inst_vld, `VDC.ag_dc_inst_vld_dp,
                         `VDC.ag_dc_addr[15:0], `VDC.ag_dc_inst_pc[11:0],
                         `VDC.dc_ld_reply, `VDC.dc_cache_hit, `VDC.dc_cache_miss,
                         `VDC.dc_vls, `VDC.lfb_dc_full, `VDC.lfb_dc_hit_idx,
                         `VDC.lfb_dc_hit_preg, `VDC.lfb_dc_data_vld,
                         `VDC.lfb_dc_uncmplt_vreg, `VDC.stb_dc_hit_idx,
                         `VDC.stb_dc_hit_not_ready, `VDC.stb_dc_multi_or_part_hit,
                         `VLFB.lfb_xx_idle};
reg [42:0] dbg72_q;
reg [15:0] dbg72_cnt;
always @(posedge clk) begin
  dbg72_q <= dbg72_sig;
  if (dbg72_cnt != 16'hffff) dbg72_cnt <= dbg72_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG72") && (dbg72_sig != dbg72_q) && dbg72_cnt < 16'd30000)
    $display("%0t P9 vld=%b dp=%b addr=%h pc=%h rp=%b hit=%b miss=%b vls=%b | lfbfull=%b lfbidx=%b preg=%b lfbdat=%b unc=%b stbidx=%b stbntrdy=%b stbpart=%b lfbidle=%b",
      $time, `VDC.ag_dc_inst_vld, `VDC.ag_dc_inst_vld_dp, `VDC.ag_dc_addr[15:0],
      `VDC.ag_dc_inst_pc[11:0], `VDC.dc_ld_reply, `VDC.dc_cache_hit,
      `VDC.dc_cache_miss, `VDC.dc_vls, `VDC.lfb_dc_full, `VDC.lfb_dc_hit_idx,
      `VDC.lfb_dc_hit_preg, `VDC.lfb_dc_data_vld, `VDC.lfb_dc_uncmplt_vreg,
      `VDC.stb_dc_hit_idx, `VDC.stb_dc_hit_not_ready,
      `VDC.stb_dc_multi_or_part_hit, `VLFB.lfb_xx_idle);
end


'''

src = open(TB).read()
assert src.count(ANCHOR) == 1, "anchor must be unique"
assert "RVV_DBG71" not in src, "probe already present"
src = src.replace(ANCHOR, block.lstrip("\n") + ANCHOR, 1)
open(TB, "w").write(src)
print("patched tb.v with DBG71 + DBG72")
