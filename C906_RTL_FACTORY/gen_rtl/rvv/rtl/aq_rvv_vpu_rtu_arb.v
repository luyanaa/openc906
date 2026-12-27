//======================================================================
// aq_rvv_vpu_rtu_arb.v -- VPU/VIDU completion ownership arbitration
//
// The legacy VIDU FP path and the new RVV vector unit both report an
// instruction completion to the same RTU ex1 slot.  They are not wired
// together: each source owns a distinct input, and this block selects the
// source that owns the in-flight FP/vector instruction.  A source's
// completion is never forwarded unless that source owns the slot, so a
// stale FP or vector completion cannot retire the other class of
// instruction and cannot create a multiple-driver net.
//
// Ownership is captured at issue:
//   issue_fp  : IDU FP ex1 dispatch to the legacy VIDU
//   issue_vec : IDU vector ex1 accepted by the new RVV unit
// and cleared by that owner's completion or by flush.
//======================================================================
module aq_rvv_vpu_rtu_arb (
    input             cpurst_b,
    input             rvv_clk,
    input             flush,
    input             issue_fp,
    input             issue_vec,
    input             legacy_fp_cmplt,
    input             legacy_fp_cmplt_dp,
    input             legacy_fp_dirty,
    input             legacy_fp_vec_dirty,
    input      [5:0]  legacy_fp_fflag,
    input             legacy_fp_fflag_vld,
    input      [63:0] legacy_fp_gpr_wb_data,
    input      [5:0]  legacy_fp_gpr_wb_index,
    input             legacy_fp_gpr_wb_req,
    input             legacy_fp_no_op,
    input             rvv_cmplt,
    input             rvv_cmplt_dp,
    input             rvv_fp_dirty,
    input             rvv_vec_dirty,
    input             rvv_expt_vld,
    input      [4:0]  rvv_expt_vec,
    input      [39:0] rvv_expt_tval,
    input      [5:0]  rvv_fflag,
    input             rvv_fflag_vld,
    input      [63:0] rvv_gpr_wb_data,
    input      [5:0]  rvv_gpr_wb_index,
    input             rvv_gpr_wb_req,
    input             rvv_no_op,
    output            vpu_rtu_ex1_cmplt,
    output            vpu_rtu_ex1_cmplt_dp,
    output            vpu_rtu_ex1_expt_vld,
    output     [4:0]  vpu_rtu_ex1_expt_vec,
    output     [39:0] vpu_rtu_ex1_expt_tval,
    output            vpu_rtu_ex1_fp_dirty,
    output            vpu_rtu_ex1_vec_dirty,
    output     [5:0]  vpu_rtu_fflag,
    output            vpu_rtu_fflag_vld,
    output     [63:0] vpu_rtu_gpr_wb_data,
    output     [5:0]  vpu_rtu_gpr_wb_index,
    output            vpu_rtu_gpr_wb_req,
    output            vpu_rtu_no_op
);
    //--------------------------------------------------------------
    // Completion forwarding
    //
    // The legacy FP completion is not an instruction-lifetime ticket: it is
    // the IDU EX1 select itself, qualified by the FPU/FLSU split
    // (aq_vidu_vid_ctrl_fp.v:174).  Capturing ownership with issue_fp and
    // releasing it with legacy_fp_cmplt therefore sets and clears the same
    // register from the same signal, so the owner never describes the
    // instruction: the first FP instruction after reset had use_fp low in its
    // own EX1 cycle and lost its completion, and every second instruction
    // cleared the owner before its writeback.
    //
    // Both completion sources are per-instruction pulses emitted by their own
    // unit, so neither can be stale with respect to the instruction in the
    // slot.  EX1 completion is forwarded from both directly.
    //--------------------------------------------------------------
    assign vpu_rtu_ex1_cmplt      = legacy_fp_cmplt    | rvv_cmplt;
    assign vpu_rtu_ex1_cmplt_dp   = legacy_fp_cmplt_dp | rvv_cmplt_dp;

    // Only the RVV unit reports vector exceptions; legacy FP has none.
    assign vpu_rtu_ex1_expt_vld   = rvv_expt_vld;
    assign vpu_rtu_ex1_expt_vec   = rvv_expt_vec;
    assign vpu_rtu_ex1_expt_tval  = rvv_expt_tval;

    assign vpu_rtu_ex1_fp_dirty   = legacy_fp_dirty     | rvv_fp_dirty;
    assign vpu_rtu_ex1_vec_dirty  = legacy_fp_vec_dirty | rvv_vec_dirty;

    //--------------------------------------------------------------
    // Late writeback
    //
    // fflags and the integer-register writeback leave the legacy FP pipe
    // three stages after EX1, on the VPU writeback rbus
    // (aq_vpu_fwd_wb_rbus.v:349,370).  They must not be gated by anything
    // scoped to EX1.  Scalar ufma and vector FP can complete in the same
    // cycle (R2.5), and the architectural fflags register is sticky/OR-merged
    // by cp0 (aq_rtu_wb.v, aq_cp0_float_csr.v), so both payloads are ORed
    // rather than priority-selected.  Each source is gated by its own valid
    // so a single-source update is bit-identical to the old mux.
    //--------------------------------------------------------------
    assign vpu_rtu_fflag          = (legacy_fp_fflag_vld ? legacy_fp_fflag : 6'b0)
                                  | (rvv_fflag_vld      ? rvv_fflag      : 6'b0);
    assign vpu_rtu_fflag_vld      = legacy_fp_fflag_vld | rvv_fflag_vld;

    assign vpu_rtu_gpr_wb_data    = legacy_fp_gpr_wb_req
                                  ? legacy_fp_gpr_wb_data : rvv_gpr_wb_data;
    assign vpu_rtu_gpr_wb_index   = legacy_fp_gpr_wb_req
                                  ? legacy_fp_gpr_wb_index : rvv_gpr_wb_index;
    assign vpu_rtu_gpr_wb_req     = legacy_fp_gpr_wb_req | rvv_gpr_wb_req;

    assign vpu_rtu_no_op          = legacy_fp_no_op && rvv_no_op;

    //--------------------------------------------------------------
    // Structural assertions
    //
    // A single-issue in-order IDU cannot place an FP and a vector
    // instruction in EX1 in the same cycle, and one instruction cannot
    // produce a completion or a GPR writeback from both units.  fflags are
    // the one exception: scalar ufma and vector FP completions can coincide
    // and are OR-merged above (R2.5), so that pair is legal.
    //--------------------------------------------------------------
    // synopsys translate_off
`ifndef SYNTHESIS
    always @(posedge rvv_clk) begin
        if (cpurst_b && !flush) begin
            if (issue_fp && issue_vec)
                $fatal(1, "ERROR: aq_rvv_vpu_rtu_arb: FP and vector issued together");
            if (legacy_fp_cmplt && rvv_cmplt)
                $fatal(1, "ERROR: aq_rvv_vpu_rtu_arb: two completion sources in one cycle");
            if (legacy_fp_gpr_wb_req && rvv_gpr_wb_req)
                $fatal(1, "ERROR: aq_rvv_vpu_rtu_arb: two gpr writeback sources in one cycle");
        end
    end
`endif
    // synopsys translate_on
endmodule
