//======================================================================
// aq_rvv_p2g_core_if.v -- P2g-3d-2a CP0-facing wrapper
//
// Wraps the clean P2g decoder/CSR/dispatch/engine front end with the
// architectural trap mapper and exposes mcause/mepc/mtval at the core
// boundary.  This is the packet interface CP0/RTU will consume; the real
// aq_idu_top/aq_cp0_float_csr embedding is still separate.
//======================================================================
module aq_rvv_p2g_core_if #(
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
    input      [63:0]    fp_rs1_data,
    input                rs1_is_x0,
    input      [4:0]     uimm,
    input                use_cp0_state,
    input      [1:0]     cp0_vxrm,
    input      [2:0]     cp0_frm,
    input      [1:0]     cp0_fs,
    input                vector_fp_en,
    input                cp0_vill,
    input      [2:0]     cp0_vsew,
    input      [2:0]     cp0_vlmul,
    input      [6:0]     cp0_vstart,
    input      [7:0]     cp0_vl,
    output               inst_done,
    output               vxsat_set,
    output     [2:0]     p2g_frm,
    output               p2g_rtu_fflag_vld,
    output     [5:0]     p2g_rtu_fflag,
    output               scalar_wb_req,
    output               scalar_wb_fp,
    output     [4:0]     scalar_wb_reg,
    output     [63:0]    scalar_wb_data,
    input                scalar_wb_ready,
    output               trap_valid,
    output     [63:0]    mcause,
    output     [63:0]    mepc,
    output     [63:0]    mtval,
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
    wire top_done, top_exc, top_busy;
    wire [3:0] top_cause;
    wire [63:0] top_tval, top_pc;
    wire trap_v, trap_valid_w;
    wire [3:0] trap_cause;
    wire [63:0] trap_tval, trap_epc;

    aq_rvv_p2g_top #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W),
                     .TAG_W(TAG_W), .EXTERNAL_MDU(EXTERNAL_MDU)) top(
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
        .inst_valid(inst_valid), .inst_ready(inst_ready), .inst(inst),
        .pc(pc), .rs1_data(rs1_data), .rs1_is_x0(rs1_is_x0), .uimm(uimm),
        .fp_rs1_data(fp_rs1_data),
        .use_cp0_state(use_cp0_state), .cp0_vill(cp0_vill),
        .cp0_vsew(cp0_vsew), .cp0_vlmul(cp0_vlmul),
        .cp0_vstart(cp0_vstart), .cp0_vl(cp0_vl), .cp0_vxrm(cp0_vxrm),
        .cp0_frm(cp0_frm), .cp0_fs(cp0_fs), .vector_fp_en(vector_fp_en),
        .inst_done(top_done), .vxsat_set(vxsat_set),
        .p2g_frm(p2g_frm),
        .p2g_rtu_fflag_vld(p2g_rtu_fflag_vld),
        .p2g_rtu_fflag(p2g_rtu_fflag),
        .scalar_wb_req(scalar_wb_req), .scalar_wb_fp(scalar_wb_fp),
        .scalar_wb_reg(scalar_wb_reg), .scalar_wb_data(scalar_wb_data),
        .scalar_wb_ready(scalar_wb_ready),
        .inst_exc(top_exc), .exc_cause(top_cause),
        .exc_tval(top_tval), .exc_pc(top_pc), .busy(top_busy),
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
        .ext_we(ext_we), .ext_wr_row(ext_wr_row), .ext_wr_data(ext_wr_data),
        .ext_rd_en(ext_rd_en), .ext_rd_row(ext_rd_row), .ext_rd_data(ext_rd_data),
        .ext_v0_we(ext_v0_we), .ext_v0_beat(ext_v0_beat), .ext_v0_data(ext_v0_data));

    aq_rvv_trap_map tm(
        .exc_valid(top_exc), .exc_code(2'd1),
        .inst(top_tval[31:0]), .pc(top_pc),
        .trap_valid(trap_valid_w), .trap_cause(trap_cause),
        .trap_tval(trap_tval), .trap_epc(trap_epc));

    assign inst_done = top_done;
    assign trap_valid = trap_valid_w;
    assign mcause = {60'b0, trap_cause};
    assign mepc = trap_epc;
    assign mtval = trap_tval;
    assign busy = top_busy;
endmodule
