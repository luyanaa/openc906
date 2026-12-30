//======================================================================
// aq_rvv_dispatch.v -- P2g-2c dispatch-facing one-uop issue shell
//
// The IDU-facing side is a single valid/ready uop slot.  The shell latches
// the vector ALU uop, holds it until aq_rvv_math_engine.start_ready (which
// includes the P2v resource interlock), starts the engine, and reports a
// single done or exception pulse.  It is deliberately one-entry/in-order;
// the real IDU/dispatch scoreboard will replace this shell.
//======================================================================
module aq_rvv_dispatch #(
    parameter VLEN   = 128,
    parameter NBEATS = VLEN / 64,
    parameter ROW_W  = 6,
    parameter TAG_W  = 8,
    parameter EXTERNAL_MDU = 0
)(
    input                rvv_clk,
    input                cpurst_b,
    input                flush,
    input                uop_valid,
    output               uop_ready,
    output               uop_vxsat_set,
    output               uop_fflags_set,
    output     [4:0]     uop_fflags_data,
    input      [7:0]     uop_op,
    input      [2:0]     uop_sew,
    input      [7:0]     uop_vl,
    input      [6:0]     uop_vstart,
    input      [2:0]     uop_vlmul,
    input                uop_vm,
    input      [4:0]     uop_vd,
    input      [4:0]     uop_vs2,
    input      [4:0]     uop_vs1,
    // per-operand decoder metadata
    input      [2:0]     uop_vd_eew,
    input      [2:0]     uop_vd_emul,
    input      [2:0]     uop_vs2_eew,
    input      [2:0]     uop_vs2_emul,
    input      [2:0]     uop_vs1_eew,
    input      [2:0]     uop_vs1_emul,
    input      [1:0]     vxrm,
    input      [2:0]     frm,
    output     [2:0]     eng_frm,
    input      [63:0]    uop_pc,
    input      [31:0]    uop_inst,
    input                uop_scalar_en,
    input      [63:0]    uop_scalar,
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
    output     [3:0]     rf_rd_en,
    output     [4*ROW_W-1:0] rf_rd_row,
    input      [255:0]   rf_rd_data,
    output     [3:0]     rf_we,
    output     [4*ROW_W-1:0] rf_wr_row,
    output     [255:0]   rf_wr_data,
    output               uop_done,
    output               uop_scalar_vld,
    output               uop_scalar_fp,
    output     [4:0]     uop_scalar_reg,
    output     [63:0]    uop_scalar_data,
    output               uop_exc,
    output     [1:0]     uop_exc_code,
    output     [3:0]     exc_cause,
    output     [63:0]    exc_tval,
    output     [63:0]    exc_pc,
    output               busy,
    // external RF/v0 load/inspect, forwarded to the engine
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
    reg        run, issued;
    reg        done_r, exc_r;
    reg        scalar_vld_r, scalar_fp_r;
    reg [4:0]  scalar_reg_r;
    reg [63:0] scalar_data_r;
    reg        vxsat_r;
    reg        fflags_vld_r;
    reg  [4:0] fflags_r;
    reg  [1:0] vxrm_r;
    reg [2:0]  frm_r;
    reg [1:0]  exc_code_r;
    reg [7:0]  op_r;
    reg [4:0]  vd_r, vs2_r, vs1_r;
    reg [2:0]  sew_r, vlmul_r;
    reg [2:0]  vd_eew_r, vd_emul_r;
    reg [2:0]  vs2_eew_r, vs2_emul_r;
    reg [2:0]  vs1_eew_r, vs1_emul_r;
    reg [7:0]  vl_r;
    reg [6:0]  vstart_r;
    reg        vm_r;
    reg        scalar_en_r;
    reg [63:0] scalar_r;
    reg [63:0] pc_r;
    reg [31:0] inst_r;
    reg [3:0]  cause_r;
    reg [63:0] tval_r;
    reg [63:0] epc_r;

    wire eng_start_ready, eng_busy, eng_done, eng_exc, eng_vxsat_set;
    wire eng_fflags_set;
    wire [4:0] eng_fflags_data;
    wire [1:0] eng_exc_code;
    wire        eng_scalar_vld, eng_scalar_fp;
    wire [4:0]  eng_scalar_reg;
    wire [63:0] eng_scalar_data;

    assign uop_ready = !run;
    assign uop_done = done_r;
    // Captured dynamic FP rounding mode, exported for the P2 engine port.
    assign eng_frm = frm_r;
    // The engine raises its saturation report in the cycle its own done is
    // high, which is one cycle before this shell presents uop_done.  Forwarding
    // the pin combinationally would therefore pulse vxsat a cycle early and
    // would need the `!done_r` guard to keep it from re-reporting; latching it
    // instead puts the report in the retire cycle, next to uop_done, which is
    // where a CSR write-back expects to see it.  A flushed or cancelled
    // instruction clears the latch below and never reports at all.
    assign uop_vxsat_set = done_r && vxsat_r;
    assign uop_fflags_set  = done_r && fflags_vld_r;
    assign uop_fflags_data = fflags_r;
    assign uop_scalar_vld  = done_r && scalar_vld_r;
    assign uop_scalar_fp   = scalar_fp_r;
    assign uop_scalar_reg  = scalar_reg_r;
    assign uop_scalar_data = scalar_data_r;
    assign uop_exc = exc_r;
    assign uop_exc_code = exc_code_r;
    assign exc_cause = cause_r;
    assign exc_tval = tval_r;
    assign exc_pc = epc_r;
    assign busy = run || eng_busy;

    aq_rvv_math_engine #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W),
                        .TAG_W(TAG_W), .EXTERNAL_MDU(EXTERNAL_MDU)) eng(
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
        .start(run && !issued), .op(op_r), .sew(sew_r), .vl(vl_r),
        .vstart(vstart_r), .vlmul(vlmul_r), .vm(vm_r), .vxrm(vxrm_r),
        .frm(frm_r),
        .vd(vd_r), .vs2(vs2_r), .vs1(vs1_r),
        .vd_eew(vd_eew_r), .vd_emul(vd_emul_r),
        .vs2_eew(vs2_eew_r), .vs2_emul(vs2_emul_r),
        .vs1_eew(vs1_eew_r), .vs1_emul(vs1_emul_r),
        .scalar_en(scalar_en_r), .scalar(scalar_r),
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
        .start_ready(eng_start_ready), .busy(eng_busy), .done(eng_done),
        .vxsat_set(eng_vxsat_set),
        .fflags_set(eng_fflags_set), .fflags_data(eng_fflags_data),
        .wb_valid(), .wb_tag(), .wb_desc(), .wb_data(),
        .scalar_wb_vld(eng_scalar_vld), .scalar_wb_fp(eng_scalar_fp),
        .scalar_wb_reg(eng_scalar_reg), .scalar_wb_data(eng_scalar_data),
        .exc(eng_exc), .exc_code(eng_exc_code),
        .ext_we(ext_we), .ext_wr_row(ext_wr_row), .ext_wr_data(ext_wr_data),
        .ext_rd_en(ext_rd_en), .ext_rd_row(ext_rd_row), .ext_rd_data(ext_rd_data),
        .ext_v0_we(ext_v0_we), .ext_v0_beat(ext_v0_beat), .ext_v0_data(ext_v0_data));

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            run <= 1'b0; issued <= 1'b0; done_r <= 1'b0; exc_r <= 1'b0;
            scalar_vld_r <= 1'b0; scalar_fp_r <= 1'b0;
            scalar_reg_r <= 5'd0; scalar_data_r <= 64'd0;
            vxsat_r <= 1'b0;
            fflags_vld_r <= 1'b0;
            fflags_r <= 5'b0;
            frm_r <= 3'd0;
            exc_code_r <= 2'd0; cause_r <= 4'd0; tval_r <= 64'b0; epc_r <= 64'b0;
            vd_eew_r <= 3'd0; vd_emul_r <= 3'd0;
            vs2_eew_r <= 3'd0; vs2_emul_r <= 3'd0;
            vs1_eew_r <= 3'd0; vs1_emul_r <= 3'd0;
        end else if (flush) begin
            run <= 1'b0; issued <= 1'b0; done_r <= 1'b0; exc_r <= 1'b0;
            scalar_vld_r <= 1'b0; scalar_fp_r <= 1'b0;
            scalar_reg_r <= 5'd0; scalar_data_r <= 64'd0;
            vxsat_r <= 1'b0;
            fflags_vld_r <= 1'b0;
            fflags_r <= 5'b0;
            frm_r <= 3'd0;
            exc_code_r <= 2'd0; cause_r <= 4'd0; tval_r <= 64'b0; epc_r <= 64'b0;
        end else begin
            done_r <= 1'b0; exc_r <= 1'b0;
            // one sticky event per instruction: cleared when the shell accepts
            // a new one, set only while the resident instruction is running
            if (!run) vxsat_r <= 1'b0;
            else if (eng_vxsat_set) vxsat_r <= 1'b1;
            if (!run) begin
                fflags_vld_r <= 1'b0;
                fflags_r     <= 5'b0;
            end else if (eng_fflags_set) begin
                fflags_vld_r <= 1'b1;
                fflags_r     <= eng_fflags_data;
            end
            if (!run) begin
                if (uop_valid) begin
                    run <= 1'b1; issued <= 1'b0;
                    scalar_vld_r <= 1'b0; scalar_fp_r <= 1'b0;
                    scalar_reg_r <= 5'd0; scalar_data_r <= 64'd0;
                    op_r <= uop_op; sew_r <= uop_sew; vl_r <= uop_vl;
                    vstart_r <= uop_vstart; vlmul_r <= uop_vlmul; vm_r <= uop_vm;
                    scalar_en_r <= uop_scalar_en; scalar_r <= uop_scalar;
                    vd_r <= uop_vd; vs2_r <= uop_vs2; vs1_r <= uop_vs1;
                    vd_eew_r <= uop_vd_eew; vd_emul_r <= uop_vd_emul;
                    vs2_eew_r <= uop_vs2_eew; vs2_emul_r <= uop_vs2_emul;
                    vs1_eew_r <= uop_vs1_eew; vs1_emul_r <= uop_vs1_emul;
                    vxrm_r <= vxrm;
                    frm_r <= frm;
                    pc_r <= uop_pc; inst_r <= uop_inst;
                end
            end else begin
                if (!issued && eng_start_ready) issued <= 1'b1;
                if (eng_done) begin
                    run <= 1'b0; issued <= 1'b0; done_r <= 1'b1;
                    scalar_vld_r <= eng_scalar_vld;
                    scalar_fp_r <= eng_scalar_fp;
                    scalar_reg_r <= eng_scalar_reg;
                    scalar_data_r <= eng_scalar_data;
                end else if (eng_exc) begin
                    run <= 1'b0; issued <= 1'b0; exc_r <= 1'b1;
                    exc_code_r <= eng_exc_code;
                    // P2g-3a precise packet: unsupported/resource protocol
                    // errors are reported as illegal-instruction with the
                    // accepting PC and instruction bits.
                    cause_r <= 4'd2; tval_r <= {32'b0, inst_r}; epc_r <= pc_r;
                end
            end
        end
    end
endmodule
