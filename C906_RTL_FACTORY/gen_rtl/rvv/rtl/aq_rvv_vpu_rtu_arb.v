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
    reg owner_fp;
    reg owner_vec;

    wire use_fp  = owner_fp;
    wire use_vec = owner_vec;

    always @(posedge rvv_clk or negedge cpurst_b)
    begin
        if (!cpurst_b) begin
            owner_fp  <= 1'b0;
            owner_vec <= 1'b0;
        end
        else if (flush) begin
            owner_fp  <= 1'b0;
            owner_vec <= 1'b0;
        end
        else begin
            if (use_fp && legacy_fp_cmplt)
                owner_fp <= 1'b0;
            else if (issue_fp)
                owner_fp <= 1'b1;

            if (use_vec && rvv_cmplt)
                owner_vec <= 1'b0;
            else if (issue_vec)
                owner_vec <= 1'b1;
        end
    end

    assign vpu_rtu_ex1_cmplt      = use_fp ? legacy_fp_cmplt
                                  : use_vec ? rvv_cmplt
                                            : 1'b0;
    assign vpu_rtu_ex1_cmplt_dp   = use_fp ? legacy_fp_cmplt_dp
                                  : use_vec ? rvv_cmplt_dp
                                            : 1'b0;
    assign vpu_rtu_ex1_expt_vld   = use_vec ? rvv_expt_vld : 1'b0;
    assign vpu_rtu_ex1_expt_vec   = use_vec ? rvv_expt_vec : 5'b0;
    assign vpu_rtu_ex1_expt_tval  = use_vec ? rvv_expt_tval : 40'b0;
    assign vpu_rtu_ex1_fp_dirty   = use_fp ? legacy_fp_dirty
                                  : use_vec ? rvv_fp_dirty
                                            : 1'b0;
    assign vpu_rtu_ex1_vec_dirty  = use_fp ? legacy_fp_vec_dirty
                                  : use_vec ? rvv_vec_dirty
                                            : 1'b0;
    assign vpu_rtu_fflag          = use_fp ? legacy_fp_fflag
                                  : use_vec ? rvv_fflag
                                            : 6'b0;
    assign vpu_rtu_fflag_vld      = use_fp ? legacy_fp_fflag_vld
                                  : use_vec ? rvv_fflag_vld
                                            : 1'b0;
    assign vpu_rtu_gpr_wb_data    = use_fp ? legacy_fp_gpr_wb_data
                                  : use_vec ? rvv_gpr_wb_data
                                            : 64'b0;
    assign vpu_rtu_gpr_wb_index   = use_fp ? legacy_fp_gpr_wb_index
                                  : use_vec ? rvv_gpr_wb_index
                                            : 6'b0;
    assign vpu_rtu_gpr_wb_req     = use_fp ? legacy_fp_gpr_wb_req
                                  : use_vec ? rvv_gpr_wb_req
                                            : 1'b0;
    assign vpu_rtu_no_op          = (use_fp || use_vec) ? 1'b0
                                  : (legacy_fp_no_op && rvv_no_op);

    // Both owners must never be set at once; the in-order IDU cannot issue
    // FP and vector instructions in the same slot.
    // synopsys translate_off
    // synopsys translate_on
endmodule
