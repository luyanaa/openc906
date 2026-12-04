#!/usr/bin/env python3
"""Step 2bx: replace the DBG76 probe with one that watches the cp0 fence FSM.

The first version watched `lsu_cp0_fence_ack`, which turned out to be a *level*
("the LSU is quiet, so a fence may be acknowledged"), not an event: it goes high
in every idle window, including between two scalar stores.  What actually
identifies a fence is the cp0's own fence FSM: state 1 (FNC_FENC) is the state
in which it waits for that ack.
"""
TB = "/grid/openc906/smart_run/logical/tb/tb.v"

START = "// The fence's acknowledgement against the vector store's last beat.  +RVV_DBG76"
END = "// Opt-in with +RVV_DBG."

block = r'''// The cp0 fence FSM against the vector store's last beat.  State 1 is FNC_FENC,
// the state in which cp0 waits for lsu_cp0_fence_ack.  +RVV_DBG76
reg [31:0] dbg76_last_create;
reg [2:0]  dbg76_fs_q;
reg [15:0] dbg76_cnt;
initial begin
  dbg76_last_create = 32'd0;
  dbg76_fs_q        = 3'b0;
  dbg76_cnt         = 16'd0;
end
always @(posedge clk) begin
  if (`VDC.ag_dc_create_vld)
    dbg76_last_create <= $time;
  dbg76_fs_q <= `VCORE.x_aq_cp0_top.fence_top_cur_state;
  if ($test$plusargs("RVV_DBG76")
      && `VCORE.x_aq_cp0_top.fence_top_cur_state != dbg76_fs_q
      && dbg76_cnt != 16'hffff) begin
    dbg76_cnt = dbg76_cnt + 16'd1;
    $display("%0t P4 fence_fsm=%0d (from %0d) last_vls_create=%0t delta_cycles=%0d | quiet=%b ack=%b rbv=%b acc=%b vsb=%b seqbusy=%b pend=%b",
      $time, `VCORE.x_aq_cp0_top.fence_top_cur_state, dbg76_fs_q, dbg76_last_create,
      ($time - dbg76_last_create) / 1000,
      `VCORE.x_aq_lsu_top.lsu_fence_quiet, `VCORE.lsu_cp0_fence_ack,
      `VAG.ag_req_buffer_vld, `VAG.vec_acc_vld, `VAG.vsplit_busy,
      `VCORE.rvv_lsu_seq_busy, `VCORE.rvv_lsu_seq_pend);
  end
end


'''

src = open(TB).read()
i = src.find(START)
assert i >= 0, "old probe not found"
j = src.find(END, i)
assert j > i, "end marker not found"
src = src[:i] + block + src[j:]
open(TB, "w").write(src)
print("replaced DBG76 probe with the cp0 fence FSM version")
