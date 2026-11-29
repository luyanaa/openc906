//======================================================================
// aq_rvv_vpu_rtu_bridge.v -- P2g-3d-2b-3c-b-2a RTU completion bridge
//
// Maps the clean vector unit completion/exception status onto the legacy
// VPU->RTU completion interface.  This is the bridge the core needs once
// scalar vector-trap suppression and architectural writeback are enabled;
// it is intentionally not an architectural writeback engine itself.
//======================================================================
module aq_rvv_vpu_rtu_bridge (
    input             inst_done,
    input             trap_valid,
    input      [3:0]  trap_cause,
    input      [63:0] trap_tval,
    input             busy,
    input             vec_dirty,
    input             fp_dirty,
    input             fflag_vld,
    input      [5:0]  fflag,
    input             gpr_wb_req,
    input      [5:0]  gpr_wb_index,
    input      [63:0] gpr_wb_data,
    input             no_op,
    output            vpu_rtu_ex1_cmplt,
    output            vpu_rtu_ex1_cmplt_dp,
    output     [39:0] vpu_rtu_ex1_expt_tval,
    output     [4:0]  vpu_rtu_ex1_expt_vec,
    output            vpu_rtu_ex1_expt_vld,
    output            vpu_rtu_ex1_fp_dirty,
    output            vpu_rtu_ex1_vec_dirty,
    output            vpu_rtu_fflag_vld,
    output     [5:0]  vpu_rtu_fflag,
    output            vpu_rtu_gpr_wb_req,
    output     [5:0]  vpu_rtu_gpr_wb_index,
    output     [63:0] vpu_rtu_gpr_wb_data,
    output            vpu_rtu_no_op
);
    // A trapped instruction also completes the RTU ex1 slot.  The trap and
    // completion are presented on the same edge so the RTU captures the
    // instruction PC as the precise EPC.
    assign vpu_rtu_ex1_cmplt      = inst_done || trap_valid;
    assign vpu_rtu_ex1_cmplt_dp   = inst_done || trap_valid;
    assign vpu_rtu_ex1_expt_vld   = trap_valid;
    assign vpu_rtu_ex1_expt_vec   = {1'b0, trap_cause[3:0]};
    assign vpu_rtu_ex1_expt_tval  = trap_tval[39:0];
    assign vpu_rtu_ex1_fp_dirty   = fp_dirty;
    assign vpu_rtu_ex1_vec_dirty  = vec_dirty;
    assign vpu_rtu_fflag_vld      = fflag_vld;
    assign vpu_rtu_fflag          = fflag;
    assign vpu_rtu_gpr_wb_req     = gpr_wb_req;
    assign vpu_rtu_gpr_wb_index   = gpr_wb_index;
    assign vpu_rtu_gpr_wb_data    = gpr_wb_data;
    assign vpu_rtu_no_op          = no_op;
    // busy is consumed by the core scoreboard/scoreboard completion, not by
    // the legacy RTU completion interface.
endmodule
