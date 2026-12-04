#!/usr/bin/env python3
"""Step 2bx: when does a fence get acknowledged, relative to the vector store's beats?

The claim to test is that `lsu_cp0_fence_ack` can come before the vector store
that precedes the fence has had its last beat created, because `ag_xx_no_op` is
only `!vsplit_busy`.  This probe latches the time of the last vector beat the
cache was asked to create and the time of each acknowledgement, and prints them
with the sequencer's busy/pend and the AG's ownership at that moment.
"""
TB = "/grid/openc906/smart_run/logical/tb/tb.v"

ANCHOR = "// Opt-in with +RVV_DBG."

block = r'''
// The fence's acknowledgement against the vector store's last beat.  +RVV_DBG76
reg [31:0] dbg76_last_create;
reg        dbg76_ack_q;
reg [15:0] dbg76_cnt;
initial begin
  dbg76_last_create = 32'd0;
  dbg76_ack_q       = 1'b0;
  dbg76_cnt         = 16'd0;
end
always @(posedge clk) begin
  if (`VDC.ag_dc_create_vld)
    dbg76_last_create <= $time;
  dbg76_ack_q <= `VCORE.lsu_cp0_fence_ack;
  if ($test$plusargs("RVV_DBG76")
      && `VCORE.lsu_cp0_fence_ack && !dbg76_ack_q && dbg76_cnt != 16'hffff) begin
    dbg76_cnt = dbg76_cnt + 16'd1;
    $display("%0t P4 fence_ack last_vls_create=%0t delta_cycles=%0d | seqbusy=%b pend=%b rbv=%b acc=%b vsb=%b own=%b",
      $time, dbg76_last_create, ($time - dbg76_last_create) / 1000,
      `VCORE.rvv_lsu_seq_busy, `VCORE.rvv_lsu_seq_pend, `VAG.ag_req_buffer_vld,
      `VAG.vec_acc_vld, `VAG.vsplit_busy, `VCORE.idu_rvv_lsu_owns_ex1);
  end
end


'''

src = open(TB).read()
assert src.count(ANCHOR) == 1
assert "RVV_DBG76" not in src
src = src.replace(ANCHOR, block.lstrip("\n") + ANCHOR, 1)
open(TB, "w").write(src)
print("patched tb.v with DBG76")
