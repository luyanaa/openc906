//======================================================================
// aq_fp_lsu_adapter.v -- the scalar FP store's operand, held for the LSU
//
// F2 (2dr) exported the dispatching FP store's operand presentation
// from the vidu dp: vidu_fp_st_operand_vld is the one-cycle pipedown
// event, data the operand's final FPR content, reg its FPR index, rdy
// the finality contract.  vld only fires once the dep-stall has
// cleared, so the data is final in the vld cycle -- one firing per
// store, every rdy=1, measured by the transient +DBGF2 probe build
// (r2b_beat_delivery.md, step 2dr).
//
// The payload input (vidu_fp_st_operand_data) is the one input not
// wired live at 2ds.  The dp presents the operand bits through a
// single combinational expression that the FP-inst srcf2 bus and the
// export's data port both mirror (aq_vidu_vid_dp_fp.v:369, :393),
// and its only architectural reader -- the VIQ0 ex1 capture -- gets
// it inlined.  A second reader, this adapter on either mirror,
// makes the elaborator materialize the expression as a model field
// with a random-reset instead, which shifts both pinned binaries
// (measured both ways in step 2ds: ON f35d621c -> d32d5776 either
// way, the model delta being exactly one field plus one reset).  So
// the 2ds instantiation ties the payload off and 2dt wires it live
// together with the DC, where the fresh pin is expected anyway.
// The vld/reg/rdy reads are footprint-free: their dp-side chains
// have no second live consumer, so they die with the adapter's dead
// logic and the image stays byte-identical.
//
// The pipedown is the only cycle the dp presents the operand, but it is
// not the cycle the LSU can take it.  The FSD's fls entry reaches the
// DC stage on its own schedule -- the request is issued when the
// integer address operand is ready, not when the FPR operand is -- and
// the DC takes side-port data only when the entry is in the stage:
//
//   vlsu_create_wdata_en = dc_stage_vld & dc_vfls & !dc_wdata_vld
//                          & vlsu_lsu_data_vld;        (aq_lsu_dc.v:1583)
//
// So this queue captures the operand at the pipedown and presents the
// oldest uncaptured store's data until the DC takes it.  The consume
// condition is the same conjunction the DC's capture evaluates:
// fp_lsu_data_grant mirrors lsu_vlsu_data_grant (aq_lsu_dc.v:1673),
// qualified by this queue being non-empty, so both sides count the same
// event and no separate accept pulse is needed.
//
// Depth: four slots.  Every queued operand belongs to a distinct fls
// entry whose wdata the DC has not captured, and the LSU pipe holds at
// most three of those (the EX1 slot, the AG and the DC stage), so the
// queue cannot hold more than three live operands; the fourth slot is
// margin.
//
// Flush (rtu_yy_xx_flush) drops everything unconsumed.  A store whose
// operand is still queued has not had its wdata captured, so it has
// not created its STB entry (dc_st_reply needs dc_wdata_vld_final,
// aq_lsu_dc.v:1772) and has not completed; every instruction a flush
// kills is younger than the trapping one, and no store older than the
// trap can still be uncaptured or it could not have retired.  Only
// squashed stores' operands are ever queued at a flush.
//
// F4 (2dt) wires the DC's fls capture to these outputs; until then
// they dangle, the grant is tied off, and the legacy vpu_vlsu path
// keeps serving the stores.  With the grant tied low the queue fills
// and drops newest on overflow -- the head stays the oldest store's
// operand, which is the invariant F4's in-order capture relies on.
//======================================================================
`timescale 1ns/1ps
module aq_fp_lsu_adapter(
    input             forever_cpuclk,
    input             cpurst_b,
    input             flush,
    // the F2 export: the dispatching FP store's operand (step 2dr).
    // The payload port is tied off at the 2ds instantiation; 2dt
    // wires it live (see the header note).
    input             vidu_fp_st_operand_vld,
    input      [63:0] vidu_fp_st_operand_data,
    input      [4:0]  vidu_fp_st_operand_reg,
    input             vidu_fp_st_operand_rdy,
    // the LSU-facing presentation; F4 (2dt) wires the DC to these
    output            fp_lsu_data_vld,
    output     [63:0] fp_lsu_wdata,
    output     [4:0]  fp_lsu_src2_reg,
    input             fp_lsu_data_grant,
    // P0: queue full -- fed into vpu_vidu_vex1_fp_stall in aq_core.v so the
    // VIDU cannot dispatch a fifth FP store while the adapter cannot accept it.
    output            fp_lsu_full
);

// One queue slot is {the operand's FPR index, its 64 bits}.  The head
// (q0) is what the LSU sees; fills land at the tail.
reg [68:0] q0;
reg [68:0] q1;
reg [68:0] q2;
reg [68:0] q3;
reg [2:0]  cnt;

// vld implies rdy structurally -- the pipedown only fires once the
// dep-stall clears, and rdy is that clear bit -- so the capture keys on
// vld alone; rdy stays on the interface as the documented contract.
wire        fill    = vidu_fp_st_operand_vld;
wire        full    = cnt == 3'd4;
wire        present = cnt != 3'd0;
wire        consume = fp_lsu_data_grant & present;
// a fill lands in the slot the consume frees in the same cycle.  P0: the
// full flag is exported to the VIDU pipedown stall, so a fifth fill cannot
// arrive while the queue is full -- the legal case is a simultaneous
// consume and fill; the old silent drop is now an unreachable corner and
// keeps its tripwire below.
wire        accept  = fill & (~full | consume);
wire [2:0]  wr_idx  = cnt - {2'b0, consume};
wire [68:0] wr_val  = {vidu_fp_st_operand_reg, vidu_fp_st_operand_data};

always @(posedge forever_cpuclk or negedge cpurst_b) begin
    if (!cpurst_b) begin
        q0 <= 69'b0;
        q1 <= 69'b0;
        q2 <= 69'b0;
        q3 <= 69'b0;
        cnt <= 3'd0;
    end
    else if (flush) begin
        cnt <= 3'd0;
    end
    else begin
        if (consume) begin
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
        cnt <= cnt + {2'b0, accept} - {2'b0, consume};
    end
end

assign fp_lsu_data_vld = present;
assign fp_lsu_wdata    = q0[63:0];
assign fp_lsu_src2_reg = q0[68:64];
assign fp_lsu_full     = full;

// The tripwire: with the VIDU stalled on full, fill & full & !consume cannot
// happen in the integrated core.  Kept as a loud safety net.
always @(posedge forever_cpuclk) begin
    if (fill & full & ~consume) begin
        $fatal(1, "aq_fp_lsu_adapter: full-drop, store operand arrived while full");
    end
end

endmodule
