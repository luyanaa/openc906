//======================================================================
// aq_rvv_math_engine.v -- P2g integer math-engine slice (2-beat queue)
//
// P2g-2b adds a two-entry beat descriptor queue.  The beat sequencer is
// acknowledged when a descriptor is queued, not when its writeback
// completes, so the next beat can be collected while the previous beat is
// executing/writing back.  Normal ALU beats prefetch up to two entries.
// Compare-mask beats serialize through one entry because they read-modify-
// write the same mask word.
//
// The integration still owns one instruction at a time; dispatch/IDU,
// precise traps, FP/LSU and the resource reservation table are separate.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif
`ifndef RVV_OP_DESC_VH
`include "aq_rvv_op_desc.vh"
`endif
module aq_rvv_math_engine #(
    parameter VLEN   = 128,
    parameter NBEATS = VLEN / 64,
    parameter ROW_W  = 6,
    parameter TAG_W  = 8,
    parameter EXTERNAL_MDU = 0
)(
    input                rvv_clk,
    input                cpurst_b,
    input                flush,
    input                start,
    input      [5:0]     op,
    input      [2:0]     sew,
    input      [7:0]     vl,
    input      [6:0]     vstart,
    input      [2:0]     vlmul,
    input      [1:0]     vxrm,
    input                vm,
    input      [4:0]     vd,
    input      [4:0]     vs2,
    input      [4:0]     vs1,
    // per-operand absolute EEW/EMUL metadata (ISA width / vlmul encodings)
    input      [2:0]     vd_eew,
    input      [2:0]     vd_emul,
    input      [2:0]     vs2_eew,
    input      [2:0]     vs2_emul,
    input      [2:0]     vs1_eew,
    input      [2:0]     vs1_emul,
    input                scalar_en,
    input      [63:0]    scalar,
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
    output               start_ready,
    output               busy,
    output               done,
    // any element of this instruction saturated; sticky at the architectural
    // level, so it is reported once, with done, and never per beat
    output               vxsat_set,
    output               exc,
    output     [1:0]     exc_code,
    // tagged unified writeback record (also forwarded into the collector)
    output               wb_valid,
    output     [TAG_W-1:0] wb_tag,
    output     [`RVV_OP_W-1:0] wb_desc,
    output     [63:0]    wb_data,
    // external RF load/inspect (temporary P4 VLSU stand-in)
    input      [3:0]     ext_we,
    input      [4*ROW_W-1:0] ext_wr_row,
    input      [255:0]   ext_wr_data,
    input      [3:0]     ext_rd_en,
    input      [4*ROW_W-1:0] ext_rd_row,
    output     [255:0]   ext_rd_data,
    // external v0 shadow load
    input                ext_v0_we,
    input      [1:0]     ext_v0_beat,
    input      [63:0]    ext_v0_data
);
    localparam integer BEAT_W = (NBEATS > 1) ? $clog2(NBEATS) : 1;
    localparam DESC_W = `RVV_OP_W;
    // descriptor queue entry layout:
    //   {mshift[5:0], active[7:0], wdesc[DESC_W-1:0],
    //    desc_c[DESC_W-1:0], desc_b[DESC_W-1:0], desc_a[DESC_W-1:0],
    //    tag[TAG_W-1:0]}
    localparam integer Q_TAG_LSB     = 0;
    localparam integer Q_DESC_A_LSB  = TAG_W;
    localparam integer Q_DESC_B_LSB  = TAG_W + DESC_W;
    localparam integer Q_DESC_C_LSB  = TAG_W + 2*DESC_W;
    localparam integer Q_WDESC_LSB   = TAG_W + 3*DESC_W;
    localparam integer Q_ACTIVE_LSB  = TAG_W + 4*DESC_W;
    localparam integer Q_MSHIFT_LSB  = TAG_W + 4*DESC_W + 8;
    localparam integer QW            = TAG_W + 4*DESC_W + 14;

    reg        state;
    reg  [1:0] q_count;
    reg  [QW-1:0] q0, q1;
    reg        q0_issued, q1_issued;
    reg        all_issued, done_r;
    reg        exc_r; reg [1:0] exc_code_r;
    reg  [5:0] op_r;
    reg  [2:0] sew_r;
    reg  [2:0] vd_eew_r, vd_emul_r;
    reg  [2:0] vs2_eew_r, vs2_emul_r;
    reg  [2:0] vs1_eew_r, vs1_emul_r;
    reg        is_cmp_r;
    reg        scalar_en_r;
    reg [63:0] scalar_r;
    reg        mdu_pending;
    reg  [1:0] vxrm_r;
    reg  [TAG_W-1:0] tag_r;
    wire       is_mdu_r = op_r >= `RVV_MDU_MUL && op_r <= `RVV_MDU_REM;
    wire       busy_i = (state == 1'b1) || bs_busy;

    // beat_ack is driven below (assign beat_ack = push) and consumed by
    // the beat sequencer instance above; declare it explicitly rather
    // than relying on an implicit wire.
    wire       beat_ack;

    // Executable ALU uops are RVV_ALU_ADD..RVV_ALU_BSRL; MDU uops are
    // RVV_MDU_MUL..RVV_MDU_REM.  RVV_ALU_SLIDE1UP/SLIDE1DOWN live inside the
    // rejected range on purpose: the lane can shift a neighbour in, but the
    // engine drives slide_src to zero and the element sequencer never
    // crosses a beat boundary, so slide1 must stay unsupported until it
    // does.
    // Executable range, stated positively so a new ALU code is supported the
    // moment it is added to the enumeration.  SLIDE1UP/DOWN stay out on
    // purpose: the lane can shift a neighbour in, but the engine drives
    // slide_src to zero and the element sequencer never crosses a beat
    // boundary, so slide1 must trap until it does.
    wire op_in_range = (op <= `RVV_ALU_BSRL) || (op == `RVV_ALU_RSUB) ||
                       (op >= `RVV_ALU_SEQ && op <= `RVV_ALU_SGTU) ||
                       (op >= `RVV_ALU_SADDU && op <= `RVV_ALU_SSUB) ||
                       (op >= `RVV_ALU_SSRL && op <= `RVV_ALU_VASUB) ||
                       (op >= `RVV_MDU_MUL && op <= `RVV_MDU_REM);
    wire op_unsupported = !op_in_range;
    // every mask-destination compare writes only vd's LSBs, so each of them
    // selects the mask write port instead of the full-width one
    wire is_cmp = (op == `RVV_ALU_SLT) || (op == `RVV_ALU_SLTU) ||
                  (op >= `RVV_ALU_SEQ && op <= `RVV_ALU_SGTU);

    // ---------------------------------------------------------------
    // beat sequencer and masks
    // ---------------------------------------------------------------
    wire        bs_start_ready, bs_busy, bs_done, bs_beat_vld;
    wire [7:0]  bs_beat_idx, bs_elem_base, bs_body, bs_v0, bs_active;
    wire [4:0]  bs_vd_reg, bs_vs2_reg, bs_vs1_reg;
    wire [1:0]  bs_vd_bank, bs_vs2_bank, bs_vs1_bank;
    wire [1:0]  bs_vd_beat, bs_vs2_beat, bs_vs1_beat;
    wire [4:0]  bs_mask_dst_reg;
    wire [1:0]  bs_mask_dst_bank;
    wire [5:0]  bs_mask_dst_shift;
    wire [1:0]  bs_v0_rbank;
    wire [63:0] v0_rdata;

    // P2v fixed-latency resource interlock.  Integer ALU operations use
    // the adder/shifter + writeback profile; the table gates start_ready.
    wire [3:0]  res_class = ((op == 5'd5) || (op == 5'd6) || (op == 5'd7) ||
                             (op == 5'd16) || (op == 5'd17) ||
                             (op == 5'd18) || (op == 5'd19)) ? 4'd1 : 4'd0;
    wire [47:0] res_need;
    wire        res_issue_ok;
    wire        res_issue = start && (state == 1'b0) && !op_unsupported && bs_start_ready;
    wire        start_ok  = start && (state == 1'b0) && !op_unsupported && res_issue_ok;
    aq_rvv_res_profile #(.STAGES(6), .RES(8)) rprof(
        .op_class(res_class), .need(res_need));
    aq_rvv_res_table #(.STAGES(6), .RES(8)) rtab(
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
        .issue_valid(res_issue), .block(busy_i), .need(res_need),
        .issue_ok(res_issue_ok));

    aq_rvv_beat_seq #(.VLEN(VLEN), .DLEN(64), .VREG_W(5), .BANK_SEL_W(2)) bs(
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
        .start(start_ok), .beat_ack(beat_ack),
        .vl(vl), .vstart(vstart), .vsew(sew), .vlmul(vlmul), .vm(vm),
        .vd(vd), .vs2(vs2), .vs1(vs1),
        .vd_eew(vd_eew), .vd_emul(vd_emul),
        .vs2_eew(vs2_eew), .vs2_emul(vs2_emul),
        .vs1_eew(vs1_eew), .vs1_emul(vs1_emul),
        .v0_rdata(v0_rdata), .v0_rbank(bs_v0_rbank),
        .start_ready(bs_start_ready), .busy(bs_busy), .done(bs_done),
        .beat_vld(bs_beat_vld), .beat_idx(bs_beat_idx), .elem_base(bs_elem_base),
        .body_mask(bs_body), .v0_mask(bs_v0), .active_mask(bs_active),
        .vd_reg(bs_vd_reg), .vs2_reg(bs_vs2_reg), .vs1_reg(bs_vs1_reg),
        .vd_bank(bs_vd_bank), .vs2_bank(bs_vs2_bank), .vs1_bank(bs_vs1_bank),
        .vd_beat(bs_vd_beat), .vs2_beat(bs_vs2_beat), .vs1_beat(bs_vs1_beat),
        .mask_dst_reg(bs_mask_dst_reg), .mask_dst_bank(bs_mask_dst_bank),
        .mask_dst_shift(bs_mask_dst_shift), .last_beat());

    // ---------------------------------------------------------------
    // v0 shadow
    // ---------------------------------------------------------------
    wire [63:0] v0_rd;
    wire        v0_we;
    wire [BEAT_W-1:0] v0_wr_beat;
    wire [63:0] v0_wr_data;
    aq_rvv_v0_shadow #(.NBEATS(NBEATS), .DW(64), .BEAT_W(BEAT_W)) v0sh(
        .rvv_clk(rvv_clk), .we(v0_we), .wr_beat(v0_wr_beat),
        .wr_data(v0_wr_data), .rd_beat(bs_v0_rbank[BEAT_W-1:0]), .rd_data(v0_rd));
    assign v0_rdata = v0_rd;

    // new descriptors from the current beat: per-operand EEW/EMUL and
    // operand-local beat positions come from the mixed-EEW beat sequencer
    wire        mac_needs_c = is_mdu_r && (op_r[3:0] >= 4'd4) && (op_r[3:0] <= 4'd7);
    wire [4:0]  new_c_reg   = is_cmp_r ? bs_mask_dst_reg : bs_vd_reg;
    wire [1:0]  new_c_beat  = is_cmp_r ? bs_mask_dst_bank : bs_vd_beat;
    wire [4:0]  new_wreg    = is_cmp_r ? bs_mask_dst_reg : bs_vd_reg;
    wire [1:0]  new_wbeat   = is_cmp_r ? bs_mask_dst_bank : bs_vd_beat;
    wire [DESC_W-1:0] new_desc_a =
        `RVV_OP_DESC(1'b1, 1'b0, bs_vs2_reg, bs_vs2_beat,
                     vs2_eew_r, vs2_emul_r);
    wire [DESC_W-1:0] new_desc_b =
        `RVV_OP_DESC(!scalar_en_r, 1'b0, bs_vs1_reg, bs_vs1_beat,
                     vs1_eew_r, vs1_emul_r);
    wire [DESC_W-1:0] new_desc_c =
        `RVV_OP_DESC(is_cmp_r | mac_needs_c | !(&bs_active), 1'b0,
                     new_c_reg, new_c_beat, vd_eew_r, vd_emul_r);
    wire [DESC_W-1:0] new_wdesc =
        `RVV_WB_DESC(1'b0, new_wreg, new_wbeat,
                     vd_eew_r, vd_emul_r);
    wire [TAG_W-1:0] new_tag = tag_r;
    wire [QW-1:0] new_q = {bs_mask_dst_shift, bs_active, new_wdesc,
                           new_desc_c, new_desc_b, new_desc_a, new_tag};

    // queue head fields
    wire [TAG_W-1:0]  q0_tag    = q0[Q_TAG_LSB +: TAG_W];
    wire [TAG_W-1:0]  q1_tag    = q1[Q_TAG_LSB +: TAG_W];
    wire [DESC_W-1:0] q0_desc_a = q0[Q_DESC_A_LSB +: DESC_W];
    wire [DESC_W-1:0] q1_desc_a = q1[Q_DESC_A_LSB +: DESC_W];
    wire [DESC_W-1:0] q0_desc_b = q0[Q_DESC_B_LSB +: DESC_W];
    wire [DESC_W-1:0] q1_desc_b = q1[Q_DESC_B_LSB +: DESC_W];
    wire [DESC_W-1:0] q0_desc_c = q0[Q_DESC_C_LSB +: DESC_W];
    wire [DESC_W-1:0] q1_desc_c = q1[Q_DESC_C_LSB +: DESC_W];
    wire [DESC_W-1:0] q0_wdesc  = q0[Q_WDESC_LSB +: DESC_W];
    wire [4:0]  q0_wreg  = q0_wdesc[4:0];
    wire [1:0]  q0_wbeat = q0_wdesc[7:6];
    wire        q0_wfp   = q0_wdesc[5];
    wire [7:0]  q0_active= q0[Q_ACTIVE_LSB +: 8];
    wire [7:0]  q1_active= q1[Q_ACTIVE_LSB +: 8];
    wire [5:0]  q0_mshift= q0[Q_MSHIFT_LSB +: 6];
    wire [5:0]  q1_mshift= q1[Q_MSHIFT_LSB +: 6];

    // ---------------------------------------------------------------
    // operand collector / Math RF
    // ---------------------------------------------------------------
    wire        col_req_ready, col_op_valid;
    wire [TAG_W-1:0] col_op_tag;
    wire [DESC_W-1:0] col_op_desc_a, col_op_desc_b, col_op_desc_c;
    wire [63:0] op_a, op_b, op_c;
    wire        op_scalar_en;
    wire [63:0] op_scalar;
    wire        col_busy;
    wire [3:0]  col_rd_en;
    wire [4*ROW_W-1:0] col_rd_row;
    wire [255:0] rf_rd_data;
    wire        col_req_valid;

    assign col_req_valid = (state == 1'b1) && !pop &&
                           ((q_count != 2'd0 && !q0_issued) ||
                            (q_count == 2'd2 && q0_issued && !q1_issued));
    wire req_sel0 = col_req_valid && (q_count != 0) && !q0_issued;
    wire req_sel1 = col_req_valid && !req_sel0;
    wire [TAG_W-1:0]  req_tag    = req_sel0 ? q0_tag    : q1_tag;
    wire [DESC_W-1:0] req_desc_a = req_sel0 ? q0_desc_a : q1_desc_a;
    wire [DESC_W-1:0] req_desc_b = req_sel0 ? q0_desc_b : q1_desc_b;
    wire [DESC_W-1:0] req_desc_c = req_sel0 ? q0_desc_c : q1_desc_c;

    // Per-operand `use` bits were resolved when the beat descriptor was
    // queued: vs2 always is used; vs1 is skipped for .vx/.vi scalar forms;
    // the old vd is skipped only when every element of the beat is written,
    // while compare-mask and accumulating MDU families always read it.
    aq_rvv_op_collector #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W), .TAG_W(TAG_W)) col(
        .rvv_clk(rvv_clk), .rst_b(cpurst_b), .flush(flush),
        .req_valid(col_req_valid), .req_tag(req_tag),
        .req_desc_a(req_desc_a), .req_desc_b(req_desc_b),
        .req_desc_c(req_desc_c),
        .req_scalar_en(scalar_en_r), .req_scalar(scalar_r),
        .req_ready(col_req_ready),
        .op_ready(pop), .op_valid(col_op_valid), .op_tag(col_op_tag),
        .op_desc_a(col_op_desc_a), .op_desc_b(col_op_desc_b),
        .op_desc_c(col_op_desc_c),
        .op_a(op_a), .op_b(op_b), .op_c(op_c),
        .op_scalar_en(op_scalar_en), .op_scalar(op_scalar), .busy(col_busy),
        .rf_rd_en(col_rd_en), .rf_rd_row(col_rd_row), .rf_rd_data(rf_rd_data),
        .wb_valid(wb_valid), .wb_tag(wb_tag), .wb_desc(wb_desc),
        .wb_data(wb_data));

    function [7:0] active_bytes;
        input [2:0] s;
        input [7:0] a;
        begin
            case (s)
            3'd0: active_bytes = a;
            3'd1: active_bytes = {a[3],a[3],a[2],a[2],a[1],a[1],a[0],a[0]};
            3'd2: active_bytes = {a[1],a[1],a[1],a[1],a[0],a[0],a[0],a[0]};
            default: active_bytes = {8{a[0]}};
            endcase
        end
    endfunction
    wire [7:0] active_bytes_v = active_bytes(sew_r, q0_active);
    // One broadcast for every consumer of a scalar operand: the ALU takes the
    // scalar in place of vs1 for the .vx/.vi forms, and the MDU has always
    // taken it in place of the multiplier.  The immediate forms are
    // sign-extended to 64 bits upstream, so truncating to SEW here yields the
    // SEW-wide sign extension the ISA asks for.
    function [63:0] bcast;
        input [2:0]  s;
        input [63:0] v;
        begin
            case (s)
            3'd0:    bcast = {8{v[7:0]}};
            3'd1:    bcast = {4{v[15:0]}};
            3'd2:    bcast = {2{v[31:0]}};
            default: bcast = v;
            endcase
        end
    endfunction
    wire [63:0] scalar_b = bcast(sew_r, op_scalar);
    wire [63:0] alu_src1 = op_scalar_en ? scalar_b : op_b;

    wire [63:0] alu_result;
    wire [7:0]  alu_cmp_mask;
    wire [7:0]  alu_carry, alu_ovf, alu_sat_v;
    wire        alu_sat;
    aq_rvv_alu #(.LANES(1)) alu(
        .sew(sew_r), .op(op_r), .src0(op_a), .src1(alu_src1), .src2(op_c),
        .slide_src(64'b0), .mask(q0_active),
        .src0_vld(active_bytes_v), .src1_vld(active_bytes_v),
        .src2_vld(active_bytes_v), .byte_en(active_bytes_v),
        // the fixed-point group is the first consumer of vxrm; the plain
        // shifts still pass round_en = 0, so vsrl/vsra never round
        .vxrm(vxrm_r), .round_en(1'b0),
        .result(alu_result), .cmp_mask(alu_cmp_mask),
        .carry(alu_carry), .ovf(alu_ovf), .sat_v(alu_sat_v), .sat(alu_sat));

    // Keep the collector's oldest operands and descriptor until MDU writeback.
    // Request acceptance alone never advances the architectural beat.
    wire exec_req = (state == 1'b1) && q_count != 0 && q0_issued &&
                    col_op_valid && is_mdu_r && !mdu_pending && !flush;
    wire exec_ready, exec_valid;
    wire [63:0] exec_data;
    wire exec_resp_ready = (state == 1'b1) && mdu_pending && !flush;
    wire [63:0] mdu_b = alu_src1;
    assign mdu_req_valid = EXTERNAL_MDU ? exec_req : 1'b0;
    assign mdu_req_op = op_r[3:0];
    assign mdu_req_sew = sew_r;
    assign mdu_req_a = op_a;
    assign mdu_req_b = mdu_b;
    assign mdu_req_c = op_c;
    assign mdu_resp_ready = EXTERNAL_MDU ? exec_resp_ready : 1'b0;
    generate
        if (EXTERNAL_MDU) begin : g_shared_mdu
            assign exec_ready = mdu_req_ready;
            assign exec_valid = mdu_resp_valid;
            assign exec_data = mdu_resp_data;
        end else begin : g_local_mdu
            // Standalone/local vector MDU path: the shared raw product
            // kernel sits beside int_mdu exactly as in aq_rvv_shared_mdu.
            wire         lp_req_valid, lp_req_ready;
            wire [2:0]   lp_req_mode;
            wire         lp_req_signed_a, lp_req_signed_b;
            wire [63:0]  lp_req_a, lp_req_b;
            wire         lp_resp_valid, lp_resp_ready;
            wire [127:0] lp_resp_prod;
            aq_rvv_prod_kernel #(.TAG_W(4)) u_prod(
                .rvv_clk            (rvv_clk),
                .cpurst_b           (cpurst_b),
                .flush              (flush),
                .c0_req_valid       (lp_req_valid),
                .c0_req_ready       (lp_req_ready),
                .c0_req_mode        (lp_req_mode),
                .c0_req_signed_a    (lp_req_signed_a),
                .c0_req_signed_b    (lp_req_signed_b),
                .c0_req_a           (lp_req_a),
                .c0_req_b           (lp_req_b),
                .c0_req_tag         (4'd0),
                .c0_req_flushable   (1'b1),
                .c0_resp_valid      (lp_resp_valid),
                .c0_resp_ready      (lp_resp_ready),
                .c1_req_valid       (1'b0),
                .c1_req_ready       (),
                .c1_req_mode        (3'd0),
                .c1_req_signed_a    (1'b0),
                .c1_req_signed_b    (1'b0),
                .c1_req_a           (64'd0),
                .c1_req_b           (64'd0),
                .c1_req_tag         (4'd0),
                .c1_req_flushable   (1'b0),
                .c1_resp_valid      (),
                .c1_resp_ready      (1'b0),
                .resp_prod          (lp_resp_prod),
                .resp_mode          (),
                .resp_tag           ()
            );
            aq_rvv_int_mdu mdu(
                .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
                .req_valid(exec_req), .req_ready(exec_ready),
                .req_op(op_r[3:0]), .req_sew(sew_r),
                .req_a(op_a), .req_b(mdu_b), .req_c(op_c),
                .prod_req_valid(lp_req_valid),
                .prod_req_ready(lp_req_ready),
                .prod_req_mode(lp_req_mode),
                .prod_req_signed_a(lp_req_signed_a),
                .prod_req_signed_b(lp_req_signed_b),
                .prod_req_a(lp_req_a),
                .prod_req_b(lp_req_b),
                .prod_resp_valid(lp_resp_valid),
                .prod_resp_ready(lp_resp_ready),
                .prod_resp_prod(lp_resp_prod),
                .resp_valid(exec_valid), .resp_ready(exec_resp_ready),
                .resp_data(exec_data));
        end
    endgenerate

    function [63:0] merge_beat;
        input [2:0] s; input [7:0] act; input [63:0] nv, ov;
        integer i;
        begin
            merge_beat = ov;
            case (s)
            3'd0: for (i=0;i<8;i=i+1) if (act[i]) merge_beat[i*8 +:8]  = nv[i*8 +:8];
            3'd1: for (i=0;i<4;i=i+1) if (act[i]) merge_beat[i*16 +:16] = nv[i*16 +:16];
            3'd2: for (i=0;i<2;i=i+1) if (act[i]) merge_beat[i*32 +:32] = nv[i*32 +:32];
            default: if (act[0]) merge_beat = nv;
            endcase
        end
    endfunction
    function [63:0] merge_mask;
        input [63:0] old; input [7:0] cm; input [5:0] sh; input [7:0] act;
        integer i;
        begin
            merge_mask = old;
            for (i=0;i<8;i=i+1)
                if (((sh+i) < 64) && act[i]) merge_mask[sh+i] = cm[i];
        end
    endfunction
    wire [63:0] merged      = merge_beat(sew_r, q0_active,
                                        is_mdu_r ? exec_data : alu_result, op_c);
    wire [63:0] merged_mask = merge_mask(op_c, alu_cmp_mask, q0_mshift, q0_active);
    wire [63:0] write_data  = is_cmp_r ? merged_mask : merged;

    wire [1:0] wbank;
    wire [ROW_W-1:0] wrow;
    aq_rvv_math_rf_map #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W)) wmap(
        .is_fp(q0_wfp), .reg_id(q0_wreg), .beat(q0_wbeat),
        .bank(wbank), .row(wrow));

    wire [3:0] eng_we = (pop && !flush) ? (4'b0001 << wbank) : 4'b0000;
    wire [4*ROW_W-1:0] eng_wr_row = ({{(4*ROW_W-ROW_W){1'b0}}, wrow} << (wbank*ROW_W));
    wire [255:0] rf_wr_data_mux = (state == 1'b1)
        ? ({192'b0, write_data} << (wbank*64)) : ext_wr_data;
    wire [3:0] rf_we = (state == 1'b1) ? eng_we : ext_we;
    wire [4*ROW_W-1:0] rf_wr_row = (state == 1'b1) ? eng_wr_row : ext_wr_row;
    wire [3:0] rf_rd_en = (state == 1'b1) ? col_rd_en : ext_rd_en;
    wire [4*ROW_W-1:0] rf_rd_row = (state == 1'b1) ? col_rd_row : ext_rd_row;

    aq_rvv_math_rf #(.VLEN(VLEN), .NBEATS(NBEATS), .ROWS(8+8*NBEATS), .ROW_W(ROW_W)) rf(
        .rvv_clk(rvv_clk), .rd_en(rf_rd_en), .rd_row(rf_rd_row),
        .rd_data(rf_rd_data), .we(rf_we), .wr_row(rf_wr_row), .wr_data(rf_wr_data_mux));
    assign ext_rd_data = rf_rd_data;

    assign v0_we = (state == 1'b1)
        ? (pop && !flush && !q0_wfp && (q0_wreg == 5'd0)) : ext_v0_we;
    assign v0_wr_beat = (state == 1'b1) ? q0_wbeat[BEAT_W-1:0] : ext_v0_beat[BEAT_W-1:0];
    assign v0_wr_data = (state == 1'b1) ? write_data : ext_v0_data;

    // ---------------------------------------------------------------
    // queue pop/push and next state
    // ---------------------------------------------------------------
    wire pop = (state == 1'b1) && (q_count != 2'd0) && q0_issued && col_op_valid &&
               (!is_mdu_r || (mdu_pending && exec_valid));

    // Unified tagged writeback record: the destination descriptor and beat
    // tag travel together with the result.  The collector receives the same
    // record and forwards it into any operand that has not read this row yet.
    assign wb_valid = pop && !flush;
    assign wb_tag   = col_op_tag;
    assign wb_desc  = q0_wdesc;
    assign wb_data  = write_data;
    wire [1:0] free_after_pop = q_count - pop;
    wire push_ok = (state == 1'b1) && bs_beat_vld && !all_issued && !done_r &&
                   (free_after_pop < 2'd2) &&
                   (!is_cmp_r || (free_after_pop == 2'd0));
    wire push = push_ok;
    assign beat_ack = push;

    reg [QW-1:0] n0, n1;
    reg n0i, n1i;
    reg [1:0] ncount;
    integer qi;
    always @(*) begin
        n0 = q0; n1 = q1; n0i = q0_issued; n1i = q1_issued;
        ncount = q_count;
        if (pop) begin
            if (q_count == 2'd2) begin
                n0 = q1; n0i = q1_issued;
                if (push) begin n1 = new_q; n1i = 1'b0; end
                else begin n1 = {QW{1'b0}}; n1i = 1'b0; end
            end else begin
                if (push) begin n0 = new_q; n0i = 1'b0; end
                else begin n0 = {QW{1'b0}}; n0i = 1'b0; end
                n1 = {QW{1'b0}}; n1i = 1'b0;
            end
        end else begin
            n0 = q0; n0i = q0_issued;
            if (q_count == 2'd2) begin n1 = q1; n1i = q1_issued; end
            else if (q_count == 2'd1) begin
                if (push) begin n1 = new_q; n1i = 1'b0; end
                else begin n1 = {QW{1'b0}}; n1i = 1'b0; end
            end else if (push) begin
                n0 = new_q; n0i = 1'b0;
                n1 = {QW{1'b0}}; n1i = 1'b0;
            end else begin
                n0 = {QW{1'b0}}; n0i = 1'b0;
                n1 = {QW{1'b0}}; n1i = 1'b0;
            end
        end
        ncount = q_count - pop + push;
        // collector request acceptance in a no-pop cycle
        if (!pop && col_req_valid && col_req_ready) begin
            if (req_sel0) n0i = 1'b1;
            else if (req_sel1) n1i = 1'b1;
        end
    end

    wire finish = (state == 1'b1) && all_issued && ((q_count - pop) == 2'd0) && !push;

    // vxsat is a sticky architectural bit: the instruction contributes one
    // event, not one per saturating element and not one per beat.  The
    // accumulator is cleared when the instruction starts and reported with
    // done, so a flushed instruction updates nothing.
    reg  sat_seen;
    assign vxsat_set = done_r && sat_seen;
    assign start_ready = (state == 1'b0) && bs_start_ready && res_issue_ok;
    assign busy = (state == 1'b1) || bs_busy;
    assign done = done_r;
    assign exc = exc_r;
    assign exc_code = exc_code_r;

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            state <= 1'b0; q_count <= 2'd0; q0 <= {QW{1'b0}}; q1 <= {QW{1'b0}};
            q0_issued <= 1'b0; q1_issued <= 1'b0; all_issued <= 1'b0;
            done_r <= 1'b0; exc_r <= 1'b0; exc_code_r <= 2'd0;
            sat_seen <= 1'b0;
            op_r <= 6'd0; sew_r <= 3'd0; is_cmp_r <= 1'b0; vxrm_r <= 2'd0;
            vd_eew_r <= 3'd0; vd_emul_r <= 3'd0;
            vs2_eew_r <= 3'd0; vs2_emul_r <= 3'd0;
            vs1_eew_r <= 3'd0; vs1_emul_r <= 3'd0;
            scalar_en_r <= 1'b0; scalar_r <= 64'b0; mdu_pending <= 1'b0;
            tag_r <= {TAG_W{1'b0}};
        end else if (flush) begin
            state <= 1'b0; q_count <= 2'd0; q0 <= {QW{1'b0}}; q1 <= {QW{1'b0}};
            q0_issued <= 1'b0; q1_issued <= 1'b0; all_issued <= 1'b0;
            done_r <= 1'b0; exc_r <= 1'b0; exc_code_r <= 2'd0;
            sat_seen <= 1'b0;
            mdu_pending <= 1'b0;
            tag_r <= {TAG_W{1'b0}};
        end else begin
            exc_r <= 1'b0; exc_code_r <= 2'd0;
            done_r <= 1'b0;
            if (exec_req && exec_ready) mdu_pending <= 1'b1;
            else if (pop) mdu_pending <= 1'b0;
            if (push) tag_r <= tag_r + {{(TAG_W-1){1'b0}}, 1'b1};
            if (state == 1'b0) begin
                if (start) begin
                    if (op_unsupported) begin
                        exc_r <= 1'b1; exc_code_r <= 2'd1;
                    end else if (res_issue_ok) begin
                        state <= 1'b1;
                        op_r <= op; sew_r <= sew; is_cmp_r <= is_cmp;
                        vxrm_r <= vxrm;
                        vd_eew_r <= vd_eew; vd_emul_r <= vd_emul;
                        vs2_eew_r <= vs2_eew; vs2_emul_r <= vs2_emul;
                        vs1_eew_r <= vs1_eew; vs1_emul_r <= vs1_emul;
                        scalar_en_r <= scalar_en; scalar_r <= scalar;
                        q_count <= 2'd0; q0 <= {QW{1'b0}}; q1 <= {QW{1'b0}};
                        q0_issued <= 1'b0; q1_issued <= 1'b0;
                        all_issued <= 1'b0;
                        sat_seen <= 1'b0;
                    end else begin
                        exc_r <= 1'b1; exc_code_r <= 2'd3;
                    end
                end
            end else begin
                if (start) begin exc_r <= 1'b1; exc_code_r <= 2'd2; end
                if (bs_done) all_issued <= 1'b1;
                if (pop && !flush && alu_sat) sat_seen <= 1'b1;
                q0 <= n0; q1 <= n1; q0_issued <= n0i; q1_issued <= n1i;
                q_count <= ncount;
                if (finish) begin
                    state <= 1'b0; done_r <= 1'b1;
                end
            end
        end
    end
endmodule
