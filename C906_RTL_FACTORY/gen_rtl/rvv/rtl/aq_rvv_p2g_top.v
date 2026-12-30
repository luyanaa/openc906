//======================================================================
// aq_rvv_p2g_top.v -- P2g-3c RVV decoder/CP0/engine front-end integration
//
// Integrates the new RVV decoder, CP0 vset handoff + aq_rvv_csr, the
// OPIVV->lane uop mapper, the one-uop dispatch shell and the integer
// math engine into one instruction-at-a-time vector front end.
//
// This is the clean P2g front end, not yet embedded in aq_idu_top /
// aq_cp0_float_csr.  It executes vsetvli/vsetvl/vsetivli through the
// real vector CSR, then arithmetic instructions through the engine.
// ======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_p2g_top #(
    parameter VLEN   = 128,
    parameter NBEATS = VLEN / 64,
    parameter ROW_W  = 6,
    parameter TAG_W  = 8,
    parameter EXTERNAL_MDU = 0
)(
    input                rvv_clk,
    input                cpurst_b,
    input                flush,
    input                inst_valid,
    output               inst_ready,
    input      [31:0]    inst,
    input      [63:0]    pc,
    input      [63:0]    rs1_data,
    // architectural f[rs1] value for OPFVF forms: the scalar pipe's own
    // dependency logic resolves/stalls pending FP writes before issue, so
    // this input is the final architectural value — no forwarding needed.
    input      [63:0]    fp_rs1_data,
    input                rs1_is_x0,
    input      [4:0]     uimm,
    input                use_cp0_state,
    input                cp0_vill,
    input      [2:0]     cp0_vsew,
    input      [2:0]     cp0_vlmul,
    input      [6:0]     cp0_vstart,
    input      [7:0]     cp0_vl,
    input      [1:0]     cp0_vxrm,
    input      [2:0]     cp0_frm,
    input      [1:0]     cp0_fs,
    // A5 vector-FP enable, constant at build time: FP uops
    // (RVV_FPU_MUL..RVV_FPU_WNMSAC and RVV_FPU_VFMV/VFMERGE) trap illegal
    // while it is 0, exactly as they did before the FP table rows existed.
    input                vector_fp_en,
    output               inst_done,
    output               vxsat_set,
    // Vector-FP architectural state/fflags sideband (P1 foundation; the P2
    // engine completion path will drive the fflag outputs, currently 0).
    output     [2:0]     p2g_frm,
    output               p2g_rtu_fflag_vld,
    output     [5:0]     p2g_rtu_fflag,
    output               scalar_wb_req,
    output               scalar_wb_fp,
    output     [4:0]     scalar_wb_reg,
    output     [63:0]    scalar_wb_data,
    input                scalar_wb_ready,
    output               inst_exc,
    output     [3:0]     exc_cause,
    output     [63:0]    exc_tval,
    output     [63:0]    exc_pc,
    output               busy,
    output               mdu_req_valid,
    input                mdu_req_ready,
    output     [3:0]     mdu_req_op,
    output     [2:0]     mdu_req_sew,
    output     [63:0]    mdu_req_a,
    output     [63:0]    mdu_req_b,
    output     [63:0]    mdu_req_c,
    input                mdu_resp_valid,
    output               mdu_resp_ready,
    input      [63:0]    mdu_resp_data,
    // vector FP raw significand product client (kernel c2)
    output               vf_req_valid,
    input                vf_req_ready,
    output     [2:0]     vf_req_mode,
    output     [63:0]    vf_req_a,
    output     [63:0]    vf_req_b,
    input                vf_resp_valid,
    output               vf_resp_ready,
    input      [127:0]   vf_resp_prod,
    // A6 unified RF vector port
    output     [3:0]     rf_rd_en,
    output     [4*ROW_W-1:0] rf_rd_row,
    input      [255:0]   rf_rd_data,
    output     [3:0]     rf_we,
    output     [4*ROW_W-1:0] rf_wr_row,
    output     [255:0]   rf_wr_data,
    // external RF/v0 load/inspect for the integration test
    input      [3:0]     ext_we,
    input      [4*ROW_W-1:0] ext_wr_row,
    input      [255:0]   ext_wr_data,
    input      [3:0]     ext_rd_en,
    input      [4*ROW_W-1:0] ext_rd_row,
    output     [255:0]   ext_rd_data,
    input                ext_v0_we,
    input      [1:0]     ext_v0_beat,
    input      [63:0]    ext_v0_data
);
    localparam [2:0] S_IDLE=3'd0, S_DECIDE=3'd1, S_VSET=3'd2,
                     S_ARITH=3'd3, S_WB=3'd4;
    reg [2:0] state;
    reg       arith_issued;
    reg       done_r, exc_r;
    reg       scalar_wb_req_r, scalar_wb_fp_r;
    reg [4:0] scalar_wb_reg_r;
    reg [63:0] scalar_wb_data_r;
    reg [3:0] cause_r;
    reg [63:0] tval_r, epc_r;
    reg [31:0] inst_r;
    wire [4:0] w_vd  = (inst_r >> 7)  & 5'h1f;
    wire [4:0] w_vs1 = (inst_r >> 15) & 5'h1f;
    wire [4:0] w_vs2 = (inst_r >> 20) & 5'h1f;
    wire       w_vm  = (inst_r >> 25) & 1'b1;
    wire [5:0] w_funct6 = (inst_r >> 26) & 6'h3f;
    wire [4:0] uop_vd, uop_vs1, uop_vs2;
    wire       uop_vm;
    reg [63:0] pc_r, rs1_r;
    reg [63:0] fp_rs1_r;
    reg        rs1_x0_r;
    reg [4:0]  uimm_r;

    // decoder/CSR control state
    wire        vec_vld, vec_illegal, vec_vset, vec_vsetvl, vec_vset_imm;
    wire [2:0]  vec_form;
    wire        vec_vm;
    wire [4:0]  vec_vd, vec_vs1, vec_vs2;
    wire [7:0]  rvv_vl;
    wire [7:0]  rvv_vlmax;
    wire [2:0]  rvv_vsew, rvv_vlmul;
    wire [6:0]  rvv_vstart;
    wire        active_vill  = use_cp0_state ? cp0_vill  : rvv_vill;
    wire [2:0]  active_vsew  = use_cp0_state ? cp0_vsew  : rvv_vsew;
    wire [2:0]  active_vlmul = use_cp0_state ? cp0_vlmul : rvv_vlmul;
    wire [6:0]  active_vstart= use_cp0_state ? cp0_vstart: rvv_vstart;
    wire [7:0]  active_vl    = use_cp0_state ? cp0_vl    : rvv_vl;
    wire        rvv_vill;
    wire [63:0] rvv_vtype_value;
    wire        vset_vld_h, vset_keep_vl_h, vset_avl_x0, vset_imm_vld;
    wire [4:0]  vset_uimm;
    wire [63:0] vset_avl;
    wire [63:0] vset_vtype;
    wire        uop_supported;
    wire [7:0]  uop_op;
    wire [6:0]  uop_op7 = uop_op[6:0];
    wire        uop_is_fp = ((uop_op7 >= `RVV_FPU_MUL) && (uop_op7 <= `RVV_FPU_WNMSAC)) ||
                            (uop_op >= `RVV_FPU_ADD && uop_op <= `RVV_FPU_RSUB) ||
                            (uop_op7 == `RVV_FPU_VFMV) ||
                            (uop_op7 == `RVV_FPU_VFMERGE) ||
                            (uop_op7 == `RVV_FPU_VFMVFS) ||
                            (uop_op7 == `RVV_FPU_VFMVSF) ||
                            (uop_op == `RVV_FPU_VFSLIDE1UP) ||
                            (uop_op == `RVV_FPU_VFSLIDE1DOWN) ||
                            (uop_op >= `RVV_FPU_REDUSUM &&
                             uop_op <= `RVV_FPU_VFNCVTRTZXFW);
    wire        uop_scalar_en;
    wire        disp_scalar_vld, disp_scalar_fp;
    wire [4:0]  disp_scalar_reg;
    wire [63:0] disp_scalar_data;
    wire        is_opivi = (vec_form == 3'b011);
    // The .vi forms carry the immediate in the rs1 field, so there is no
    // register to read -- but that field is not always signed.  The shifts and
    // the element indices are zero-extended, and vror.vi needs six bits, so the
    // decoder classifies the immediate and the value is built here.  All three
    // readings are widened to 64 bits; the engine then truncates to SEW, which
    // is what makes a shift amount the low log2(SEW) bits of the immediate.
    wire [1:0]  imm_kind;
    wire [4:0]  imm_field     = inst_r[19:15];
    wire [63:0] imm_signed5   = {{59{imm_field[4]}}, imm_field};
    wire [63:0] imm_unsigned5 = {59'b0, imm_field};
    wire [63:0] imm_rotate6   = {58'b0, inst_r[26], imm_field};
    wire        uop_fp_scalar;
    wire [63:0] scalar_src = uop_fp_scalar         ? fp_rs1_r     :
                             !is_opivi            ? rs1_r        :
                             (imm_kind == 2'd1)   ? imm_unsigned5 :
                             (imm_kind == 2'd2)   ? imm_rotate6   :
                                                    imm_signed5;
    wire [2:0]  uop_sew, uop_vlmul;
    wire [7:0]  uop_vl;
    wire [6:0]  uop_vstart;
    // per-operand EEW/EMUL metadata: decoder -> mapper -> dispatch -> engine
    wire [2:0]  vec_dst_eew, vec_dst_emul, vec_s0_eew, vec_s0_emul;
    wire [2:0]  vec_s1_eew, vec_s1_emul;
    wire [2:0]  uop_vd_eew, uop_vd_emul, uop_vs2_eew, uop_vs2_emul;
    wire [2:0]  uop_vs1_eew, uop_vs1_emul;

    wire [1:0]  vset_kind = vec_vsetvl ? 2'd1 : (vec_vset_imm ? 2'd2 : 2'd0);
    wire        vset_run  = (state == S_VSET);

    aq_rvv_decd dec(
        .inst(inst_r), .rvv_vill(active_vill), .rvv_vsew(active_vsew),
        .rvv_vlmul(active_vlmul), .rvv_vstart(active_vstart),
        .cp0_frm(cp0_frm), .cp0_fs(cp0_fs), .vec_vld(vec_vld),
        .vec_illegal(vec_illegal), .vec_op_legal(), .vec_grp(),
        .vec_form(vec_form),
        .vec_eu(), .vec_func(), .vec_vset(vec_vset), .vec_vsetvl(vec_vsetvl),
        .vec_vset_imm(vec_vset_imm), .vec_imm_zero(),
        .vec_imm_kind(imm_kind), .vec_vm(vec_vm),
        .vec_vd(vec_vd), .vec_vs1(vec_vs1), .vec_vs2(vec_vs2),
        .vec_width(), .vec_nf(), .vec_mop(), .vec_mew(), .vec_ff(),
        .vec_lumop(), .vec_dstv_vld(), .vec_dstv_late_vld(),
        .vec_dste_vld(), .vec_dst0_vld(), .vec_dstf_vld(),
        .vec_srcv0_vld(), .vec_srcv1_vld(), .vec_srcv2_vld(),
        .vec_srcvm_vld(), .vec_srcv0_reg(), .vec_srcv1_reg(),
        .vec_srcv2_reg(), .vec_src0_vld(), .vec_src1_vld(),
        .vec_src1_imm_vld(), .vec_srcf1_vld(), .vec_lsu_load(),
        .vec_lsu_store(),
        .vec_dst_eew(vec_dst_eew), .vec_dst_emul(vec_dst_emul),
        .vec_s0_eew(vec_s0_eew), .vec_s0_emul(vec_s0_emul),
        .vec_s1_eew(vec_s1_eew), .vec_s1_emul(vec_s1_emul));

    wire [63:0] requested_vtype =
        (vset_kind == 2'd1) ? {56'b0, inst_r[31:24]} :
        (vset_kind == 2'd2) ? {54'b0, inst_r[29:20]} :
                              {53'b0, inst_r[30:20]};
    aq_rvv_vset_handoff hand(
        .vset_valid(vset_run), .vset_kind(vset_kind),
        .rs1_is_x0(rs1_x0_r), .rd_is_x0(w_vd == 5'd0),
        .avl_value(rs1_r), .requested_vtype(requested_vtype),
        .current_vl(rvv_vl), .current_vlmax(rvv_vlmax), .uimm(uimm_r),
        .vset_vld(vset_vld_h), .vset_keep_vl(vset_keep_vl_h),
        .vset_avl_x0(vset_avl_x0),
        .vset_imm_vld(vset_imm_vld), .vset_uimm(vset_uimm),
        .vset_avl(vset_avl), .vset_vtype(vset_vtype));

    aq_rvv_csr csr(
        .cpurst_b(cpurst_b), .rvv_clk(rvv_clk), .vset_vld(vset_vld_h),
        .vset_keep_vl(vset_keep_vl_h),
        .vset_avl_x0(vset_avl_x0), .vset_imm_vld(vset_imm_vld),
        .vset_uimm(vset_uimm), .vset_avl(vset_avl), .vset_vtype(vset_vtype),
        .csr_vstart_we(1'b0), .csr_vstart_data(7'b0),
        .csr_vl_we(1'b0), .csr_vl_data(8'b0),
        .csr_vxrm_we(1'b0), .csr_vxsat_we(1'b0), .csr_vxsat_set(1'b0),
        .csr_vcsr_we(1'b0), .csr_wdata(64'b0),
        .rvv_vtype_value(rvv_vtype_value), .rvv_vill(rvv_vill),
        .rvv_vsew(rvv_vsew), .rvv_vlmul(rvv_vlmul), .rvv_vta(),
        .rvv_vma(), .rvv_vl(rvv_vl), .rvv_vl_value(), .rvv_vlmax(rvv_vlmax),
        .rvv_vset_vl(), .rvv_vtype_illegal(), .rvv_vstart(rvv_vstart),
        .rvv_vstart_eq_0(), .rvv_vxrm(), .rvv_vxsat(),
        .rvv_vlenb_value());

    aq_rvv_uop_map map(
        .form(vec_form), .funct6(w_funct6), .vm(w_vm),
        .vs2(w_vs2), .vs1(w_vs1), .vd(w_vd),
        .vsew(active_vsew), .vlmul(active_vlmul), .vl(active_vl), .vstart(active_vstart),
        .supported(uop_supported), .uop_op(uop_op), .uop_sew(uop_sew),
        .uop_vlmul(uop_vlmul), .uop_vl(uop_vl), .uop_vstart(uop_vstart),
        .uop_vm(uop_vm), .uop_vd(uop_vd), .uop_vs2(uop_vs2),
        .uop_vs1(uop_vs1),
        .dst_eew(vec_dst_eew), .dst_emul(vec_dst_emul),
        .s0_eew(vec_s0_eew), .s0_emul(vec_s0_emul),
        .s1_eew(vec_s1_eew), .s1_emul(vec_s1_emul),
        .uop_vd_eew(uop_vd_eew), .uop_vd_emul(uop_vd_emul),
        .uop_vs2_eew(uop_vs2_eew), .uop_vs2_emul(uop_vs2_emul),
        .uop_vs1_eew(uop_vs1_eew), .uop_vs1_emul(uop_vs1_emul),
        .uop_scalar_en(uop_scalar_en), .uop_fp_scalar(uop_fp_scalar));

    wire        disp_ready, disp_done, disp_exc, disp_busy;
    wire [1:0]  disp_exc_code;
    wire [3:0]  disp_cause;
    wire [63:0] disp_tval, disp_epc;
    wire        uop_valid = (state == S_ARITH) && !arith_issued;
    aq_rvv_dispatch #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W),
                      .TAG_W(TAG_W), .EXTERNAL_MDU(EXTERNAL_MDU)) disp(
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
        .uop_valid(uop_valid), .uop_ready(disp_ready),
        .uop_op(uop_op), .uop_sew(uop_sew), .uop_vl(uop_vl),
        .uop_vstart(uop_vstart), .uop_vlmul(uop_vlmul), .uop_vm(uop_vm),
        .uop_vd(uop_vd), .uop_vs2(uop_vs2), .uop_vs1(uop_vs1),
        .uop_vd_eew(uop_vd_eew), .uop_vd_emul(uop_vd_emul),
        .uop_vs2_eew(uop_vs2_eew), .uop_vs2_emul(uop_vs2_emul),
        .uop_vs1_eew(uop_vs1_eew), .uop_vs1_emul(uop_vs1_emul),
        .vxrm(cp0_vxrm),
        .frm(cp0_frm), .eng_frm(p2g_frm),
        .uop_pc(pc_r), .uop_inst(inst_r), .uop_done(disp_done),
        .uop_scalar_vld(disp_scalar_vld), .uop_scalar_fp(disp_scalar_fp),
        .uop_scalar_reg(disp_scalar_reg), .uop_scalar_data(disp_scalar_data),
        .uop_vxsat_set(vxsat_set),
        .uop_fflags_set(uop_fflags_set), .uop_fflags_data(uop_fflags_data),
        .uop_scalar_en(uop_scalar_en), .uop_scalar(scalar_src),
        .mdu_req_valid(mdu_req_valid), .mdu_req_ready(mdu_req_ready),
        .mdu_req_op(mdu_req_op), .mdu_req_sew(mdu_req_sew),
        .mdu_req_a(mdu_req_a), .mdu_req_b(mdu_req_b), .mdu_req_c(mdu_req_c),
        .mdu_resp_valid(mdu_resp_valid), .mdu_resp_ready(mdu_resp_ready),
        .mdu_resp_data(mdu_resp_data),
        .vf_req_valid(vf_req_valid), .vf_req_ready(vf_req_ready),
        .vf_req_mode(vf_req_mode), .vf_req_a(vf_req_a), .vf_req_b(vf_req_b),
        .vf_resp_valid(vf_resp_valid), .vf_resp_ready(vf_resp_ready),
        .vf_resp_prod(vf_resp_prod),
        .rf_rd_en(rf_rd_en), .rf_rd_row(rf_rd_row), .rf_rd_data(rf_rd_data),
        .rf_we(rf_we), .rf_wr_row(rf_wr_row), .rf_wr_data(rf_wr_data),
        .uop_exc(disp_exc), .uop_exc_code(disp_exc_code),
        .exc_cause(disp_cause), .exc_tval(disp_tval), .exc_pc(disp_epc),
        .busy(disp_busy), .ext_we(ext_we), .ext_wr_row(ext_wr_row),
        .ext_wr_data(ext_wr_data), .ext_rd_en(ext_rd_en),
        .ext_rd_row(ext_rd_row), .ext_rd_data(ext_rd_data),
        .ext_v0_we(ext_v0_we), .ext_v0_beat(ext_v0_beat),
        .ext_v0_data(ext_v0_data));

    assign inst_ready = (state == S_IDLE);
    assign inst_done = done_r;
    // Vector-FP fflags sideband: one pulse per completed FP instruction,
    // aligned with done the same way vxsat is; bit5 stays 0 (no FS-dirty
    // claim yet).  Integer instructions never pulse it.
    wire       uop_fflags_set;
    wire [4:0] uop_fflags_data;
    assign p2g_rtu_fflag_vld = uop_fflags_set;
    assign p2g_rtu_fflag     = {1'b0, uop_fflags_data};
    assign scalar_wb_req     = scalar_wb_req_r;
    assign scalar_wb_fp      = scalar_wb_fp_r;
    assign scalar_wb_reg     = scalar_wb_reg_r;
    assign scalar_wb_data    = scalar_wb_data_r;
    assign inst_exc = exc_r;
    assign exc_cause = cause_r;
    assign exc_tval = tval_r;
    assign exc_pc = epc_r;
    assign busy = (state != S_IDLE) || disp_busy;

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            state <= S_IDLE; arith_issued <= 1'b0; done_r <= 1'b0;
            exc_r <= 1'b0; cause_r <= 4'd0; tval_r <= 64'b0; epc_r <= 64'b0;
            scalar_wb_req_r <= 1'b0; scalar_wb_fp_r <= 1'b0;
            scalar_wb_reg_r <= 5'd0; scalar_wb_data_r <= 64'b0;
        end else if (flush) begin
            state <= S_IDLE; arith_issued <= 1'b0; done_r <= 1'b0;
            exc_r <= 1'b0; cause_r <= 4'd0; tval_r <= 64'b0; epc_r <= 64'b0;
            scalar_wb_req_r <= 1'b0; scalar_wb_fp_r <= 1'b0;
            scalar_wb_reg_r <= 5'd0; scalar_wb_data_r <= 64'b0;
        end else begin
            done_r <= 1'b0; exc_r <= 1'b0;
            case (state)
            S_IDLE: if (inst_valid) begin
                inst_r <= inst; pc_r <= pc; rs1_r <= rs1_data;
                fp_rs1_r <= fp_rs1_data;
                rs1_x0_r <= rs1_is_x0; uimm_r <= uimm;
                arith_issued <= 1'b0;
                state <= S_DECIDE;
            end
            S_DECIDE: begin
                if (vec_vld && !vec_illegal && vec_vset) begin
                    state <= S_VSET;
                end else if (vec_vld && !vec_illegal && !vec_vset && uop_supported &&
                             (vector_fp_en || !uop_is_fp)) begin
                    state <= S_ARITH;
                end else begin
                    exc_r <= 1'b1; cause_r <= 4'd2;
                    tval_r <= {32'b0, inst_r}; epc_r <= pc_r;
                    state <= S_IDLE;
                end
            end
            S_VSET: begin
                // vset_vld_h is asserted via vset_run for this edge
                done_r <= 1'b1; state <= S_IDLE;
            end
            S_ARITH: begin
                if (!arith_issued && disp_ready) arith_issued <= 1'b1;
                if (disp_done) begin
                    if (disp_scalar_vld) begin
                        scalar_wb_req_r <= 1'b1;
                        scalar_wb_fp_r <= disp_scalar_fp;
                        scalar_wb_reg_r <= disp_scalar_reg;
                        scalar_wb_data_r <= disp_scalar_data;
                        state <= S_WB;
                    end else begin
                        done_r <= 1'b1; state <= S_IDLE;
                    end
                end else if (disp_exc) begin
                    exc_r <= 1'b1; cause_r <= disp_cause;
                    tval_r <= disp_tval; epc_r <= disp_epc;
                    state <= S_IDLE;
                end
            end
            S_WB: begin
                if (scalar_wb_ready) begin
                    scalar_wb_req_r <= 1'b0;
                    done_r <= 1'b1;
                    state <= S_IDLE;
                end
            end
            default: state <= S_IDLE;
            endcase
        end
    end
endmodule
