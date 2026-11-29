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
    input             busy,
    input             vec_dirty,
    input             fp_dirty,
    input             fflag_vld,
    input      [4:0]  fflag,
    input             gpr_wb_req,
    input      [4:0]  gpr_wb_index,
    input      [63:0] gpr_wb_data,
    input             no_op,
    output            vpu_rtu_ex1_cmplt,
    output            vpu_rtu_ex1_cmplt_dp,
    output            vpu_rtu_ex1_fp_dirty,
    output            vpu_rtu_ex1_vec_dirty,
    output            vpu_rtu_fflag_vld,
    output     [4:0]  vpu_rtu_fflag,
    output            vpu_rtu_gpr_wb_req,
    output     [4:0]  vpu_rtu_gpr_wb_index,
    output     [63:0] vpu_rtu_gpr_wb_data,
    output            vpu_rtu_no_op
);
    assign vpu_rtu_ex1_cmplt      = inst_done;
    assign vpu_rtu_ex1_cmplt_dp   = 1'b0;
    assign vpu_rtu_ex1_fp_dirty   = fp_dirty;
    assign vpu_rtu_ex1_vec_dirty  = vec_dirty;
    assign vpu_rtu_fflag_vld      = fflag_vld;
    assign vpu_rtu_fflag          = fflag;
    assign vpu_rtu_gpr_wb_req     = gpr_wb_req;
    assign vpu_rtu_gpr_wb_index   = gpr_wb_index;
    assign vpu_rtu_gpr_wb_data    = gpr_wb_data;
    assign vpu_rtu_no_op          = no_op;
    // trap_valid/busy are inputs to the eventual scoreboard handshake; the
    // current legacy RTU interface has no sideband for them.
endmodule
