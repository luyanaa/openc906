//======================================================================
// aq_fp_ld_wb_arb.v -- the scalar FP load response, presented on the
// FP writeback ports by the fork's side of the arbitration
//
// F5 (2du).  The legacy chain that used to present the FLD/FLW
// response is lsu_if -> VTB -> rbus: if_vlsu_fls_wb_vld
// (aq_vlsu_lsu_if.v:1122) wires straight through to the result bus
// (aq_vlsu_vtb.v:1631-1633) as its top-priority source sel[5]
// (aq_vpu_fwd_wb_rbus.v:414), and the rbus derives the whole
// presentation from that one request cycle T: fwd and the WBT slot
// wb1 combinationally in T, the registered FPR write and its
// lsu_lsu_fwd mirror in T+1 (:459-517).  Under the switch the FLS
// pulse never reaches that chain -- aq_core.v gates func[10] out of
// the VPU's lsu_vlsu_data_vld -- so this module is the presenter
// instead, and F7 can delete the VTB/SSEG resources behind it.
//
// Why this side holds, and only this side.  The legacy VPU's FPR
// write is a register capture one cycle after its own combinational
// forward (fpr_wb_vld <= |fpr_wb_sel, :487): once its forward has
// fired the write is committed and cannot be retracted.  The LSU's
// response is push-only -- lsu_vlsu_data_vld is a DA-stage pulse
// (aq_lsu_dc.v:2566) with no ready, and vlsu_buf_stall is tied off
// in switch-ON builds (aq_core.v) -- so when a compute result and a
// load response contend for the one FPR write port, the load side
// is the only one that can wait.  While the legacy forward is high
// this module holds; the exclusivity is by construction, not by
// grant: it presents only in cycles where the legacy side presents
// nothing, so the legacy registered write is idle in exactly the
// cycles this side's registered write fires.
//
// The timing it keeps.  When the skid is empty and the legacy side
// is idle, the response presents in the DA cycle itself -- the same
// 0-cycle latency the legacy chain had -- and wb1 is the presented
// {vld, reg}, so the VIDU's WBT contract (the VLSU-type entry
// created at dispatch clears on the presentation cycle, and the
// register reads clean in that same cycle, aq_vidu_vid_wbt_entry.v)
// is the legacy one.  The registered wb carries the identical value
// one cycle later, for the FPR write and the vlsu_lsu_fwd mirror
// that the DC's dc_fwd_fpu and the STB's stb_fwd_vld capture.
//
// Depth: four slots.  Only same-cycle contention with a legacy
// compute presentation fills the skid, and only distinct registers
// can pile up -- a second FLD to a pending register is WAW-stalled
// at dispatch (aq_vidu_vid_ctrl_fp.v:325-332) -- so each entry is an
// independent load whose response arrived during a legacy-present
// cycle.  hold_busy is OR'd into vpu_vidu_vex1_fp_stall in
// aq_core.v, freezing FP dispatch from the first held response, so
// the pool that can still arrive is what is already past dispatch.
// Five concurrent held responses would take five independent loads
// returning across a five-cycle compute drain; the structural
// ceiling is eleven in flight (two in the create window, eight LFB,
// one DC), and no workload the fork runs or plans constructs the
// interleave.  The fifth is a $fatal tripwire, the same remedy
// aq_rvv_vpu_rtu_arb took for its protocol exclusions: loud in
// every future sim, not a silent drop.
//
// No flush.  A held response is a committed load's data: the load
// has been to memory and back, its instruction has retired from the
// LSU's point of view, and the value must land in the FPR whatever
// flushed behind it.  The legacy rbus's fpr_wb registers are
// equally unflushed.  (The store-side adapter is different: what it
// queues are pre-capture operands of squashed stores.)
//
// The switch stays in aq_core.v: resp_vld arrives pre-gated
// (rvv_mem_via_lsu & lsu_vlsu_data_vld & func[10] & !expt_vld, the
// FLS bit per aq_vlsu_lsu_if.v:490 and the same-cycle exception
// suppression per :1122), so with the switch off every arm here is
// dead.  The bundle's second reader can make the elaborator
// materialize model fields (the 2ds lesson, aq_fp_lsu_adapter.v
// header): the ON pin moves with this step regardless, and the OFF
// pin is measured and, if it moves, re-pinned with full fresh OFF
// gates -- the 2dn/2dt remedy.
//======================================================================
`timescale 1ns/1ps
module aq_fp_ld_wb_arb(
    input             forever_cpuclk,
    input             cpurst_b,
    // the LSU's scalar FP load response (the DA pulse), switch-gated
    // in aq_core.v; data is the pass-through payload (FLW/FLH
    // NaN-boxing is already inside the LSU, data_align_fls_ext)
    input             resp_vld,
    input      [63:0] resp_data,
    input      [4:0]  resp_reg,
    // the legacy VPU's own forward (pre-merge): the hold condition
    input             vpu_fwd_vld,
    // the presented response, cycle T: fwd, and wb1 is {fwd_vld,
    // fwd_reg}
    output            fwd_vld,
    output     [63:0] fwd_data,
    output     [4:0]  fwd_reg,
    // the registered writeback, cycle T+1: the FPR write and the
    // vlsu_lsu_fwd mirror
    output            wb_vld,
    output     [63:0] wb_data,
    output     [4:0]  wb_reg,
    // high while a response is held: OR'd into vpu_vidu_vex1_fp_stall
    output            hold_busy
);

// One slot is {the FPR index, the 64 bits}.  q0 is the head; fills
// land at the tail, the head shifts out when it presents.
reg [68:0] q0;
reg [68:0] q1;
reg [68:0] q2;
reg [68:0] q3;
reg [2:0]  cnt;

reg        wb_vld_r;
reg [63:0] wb_data_r;
reg [4:0]  wb_reg_r;

// Present when the legacy side is idle: the head when one is held,
// the pulse itself when the skid is empty (the legacy 0-cycle
// latency).  Both terms need ~vpu_fwd_vld, so nothing presents
// under contention and the exclusivity holds by construction.
wire       head_present = (cnt != 3'd0) & ~vpu_fwd_vld;
wire       pass         = resp_vld & ~vpu_fwd_vld & (cnt == 3'd0);
// A pulse that does not pass through queues behind the skid, in
// order: no reordering across the head, same-register or not.
wire       enq          = resp_vld & ~pass;
wire       deq          = head_present;
wire       accept       = enq & (deq | cnt != 3'd4);
wire [2:0] wr_idx       = cnt - {2'b0, deq};
wire [68:0] wr_val      = {resp_reg, resp_data};

always @(posedge forever_cpuclk or negedge cpurst_b) begin
    if (!cpurst_b) begin
        q0        <= 69'b0;
        q1        <= 69'b0;
        q2        <= 69'b0;
        q3        <= 69'b0;
        cnt       <= 3'd0;
        wb_vld_r  <= 1'b0;
        wb_data_r <= 64'b0;
        wb_reg_r  <= 5'b0;
    end
    else begin
        if (deq) begin
            q0 <= q1;
            q1 <= q2;
            q2 <= q3;
        end
        if (accept) begin
            case (wr_idx)
                3'd0: q0 <= wr_val;
                3'd1: q1 <= wr_val;
                3'd2: q2 <= wr_val;
                default: q3 <= wr_val;
            endcase
        end
        cnt <= cnt + {2'b0, accept} - {2'b0, deq};
        // the registered half of the presentation: whatever fwd
        // presented this cycle, one cycle later
        wb_vld_r  <= fwd_vld;
        wb_data_r <= fwd_data;
        wb_reg_r  <= fwd_reg;
    end
end

assign fwd_vld    = pass | head_present;
assign fwd_data   = (cnt != 3'd0) ? q0[63:0]  : resp_data;
assign fwd_reg    = (cnt != 3'd0) ? q0[68:64] : resp_reg;
assign wb_vld     = wb_vld_r;
assign wb_data    = wb_data_r;
assign wb_reg     = wb_reg_r;
assign hold_busy  = (cnt != 3'd0);

// The tripwire: a fifth concurrent held response.  Not exercised by
// the unit bench on purpose -- it fires, the sim dies, and the run
// fails; it is the safety net, not a tested behaviour.
always @(posedge forever_cpuclk) begin
    if (enq & ~deq & (cnt == 3'd4)) begin
        $fatal(1, "aq_fp_ld_wb_arb: skid overflow, five concurrent held FLD responses");
    end
end

// The second tripwire: the exclusivity the aq_core.v merge relies on.
// fwd_vld is built from ~vpu_fwd_vld terms only, so this cannot fire as
// written; it is here so a future edit that breaks the construction dies
// loudly instead of double-driving the merged forward -- the same
// assert-the-exclusion remedy aq_rvv_vpu_rtu_arb took.
always @(posedge forever_cpuclk) begin
    if (fwd_vld && vpu_fwd_vld) begin
        $fatal(1, "aq_fp_ld_wb_arb: presented into the VPU's own forward");
    end
end

endmodule
