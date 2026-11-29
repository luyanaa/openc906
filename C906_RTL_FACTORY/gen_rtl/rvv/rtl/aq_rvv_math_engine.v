//======================================================================
// aq_rvv_math_engine.v -- P2g-1 integrated integer math-engine slice
//
// First P2g cut: one vector ALU instruction at a time, expanded by the beat
// sequencer into 64-bit beats.  Each beat is collected from the P2u four-bank
// Math RF by the P2u operand collector, executed by the P1 64-bit lane ALU,
// merged with the old destination under the active mask, and written back.
//
// Scope of this cut:
//   * same-width integer ALU ops (add/sub/logic/shift/... as accepted by
//     aq_rvv_alu); masking uses v0 from the dedicated v0 shadow;
//   * tail/masked-off elements stay undisturbed (old vd bits);
//   * single outstanding beat; the next beat is issued after writeback/ack;
//   * vd==v0 writes also update the mask shadow.
//
// Not yet in this cut: compare-mask destination writes, FP/widen/narrow,
// LSU/v0 architectural load, precise exceptions, scoreboard, and
// back-to-back beat pipelining.  The external RF/v0 ports are the temporary
// load/inspect ports that P4 VLSU will replace.
//======================================================================
module aq_rvv_math_engine #(
    parameter VLEN   = 128,
    parameter NBEATS = VLEN / 64,
    parameter ROW_W  = 6,
    parameter TAG_W  = 8
)(
    input                rvv_clk,
    input                cpurst_b,
    input                flush,
    input                start,
    input      [4:0]     op,
    input      [2:0]     sew,
    input      [7:0]     vl,
    input      [6:0]     vstart,
    input      [2:0]     vlmul,
    input                vm,
    input      [4:0]     vd,
    input      [4:0]     vs2,
    input      [4:0]     vs1,
    output               start_ready,
    output               busy,
    output               done,
    output               exc,
    output     [1:0]     exc_code,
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
    reg  state;
    reg  [1:0] req_state;
    wire beat_ack;
    wire busy_i = (state == 1'b1) || bs_busy;
    reg  exc_r; reg [1:0] exc_code_r;

    // beat sequencer
    wire        bs_start_ready, bs_busy, bs_done, bs_beat_vld, bs_last;
    wire [7:0]  bs_beat_idx, bs_elem_base, bs_body, bs_v0, bs_active;
    wire [4:0]  bs_vd_reg, bs_vs2_reg, bs_vs1_reg;
    wire [1:0]  bs_vd_bank, bs_vs2_bank, bs_vs1_bank;
    wire [4:0]  bs_mask_dst_reg;
    wire [1:0]  bs_mask_dst_bank;
    wire [5:0]  bs_mask_dst_shift;
    wire [1:0]  bs_v0_rbank;
    wire [63:0] v0_rdata;

    aq_rvv_beat_seq #(.VLEN(VLEN), .DLEN(64), .VREG_W(5), .BANK_SEL_W(2)) bs(
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
        .start(start && (state == 1'b0) && !op_unsupported), .beat_ack(beat_ack),
        .vl(vl), .vstart(vstart), .vsew(sew), .vlmul(vlmul), .vm(vm),
        .vd(vd), .vs2(vs2), .vs1(vs1),
        .v0_rdata(v0_rdata), .v0_rbank(bs_v0_rbank),
        .start_ready(bs_start_ready), .busy(bs_busy), .done(bs_done),
        .beat_vld(bs_beat_vld), .beat_idx(bs_beat_idx), .elem_base(bs_elem_base),
        .body_mask(bs_body), .v0_mask(bs_v0), .active_mask(bs_active),
        .vd_reg(bs_vd_reg), .vs2_reg(bs_vs2_reg), .vs1_reg(bs_vs1_reg),
        .vd_bank(bs_vd_bank), .vs2_bank(bs_vs2_bank), .vs1_bank(bs_vs1_bank),
        .mask_dst_reg(bs_mask_dst_reg), .mask_dst_bank(bs_mask_dst_bank),
        .mask_dst_shift(bs_mask_dst_shift), .last_beat(bs_last));

    wire [BEAT_W-1:0] beat_sel = bs_beat_idx[BEAT_W-1:0];
    wire [1:0] beat_sel2 = {{(2-BEAT_W){1'b0}}, beat_sel};

    // v0 shadow: one 64-bit word per mask bank, updated by writeback or load
    wire [63:0] v0_rd;
    wire        v0_we;
    wire [BEAT_W-1:0] v0_wr_beat;
    wire [63:0] v0_wr_data;
    aq_rvv_v0_shadow #(.NBEATS(NBEATS), .DW(64), .BEAT_W(BEAT_W)) v0sh(
        .rvv_clk(rvv_clk), .we(v0_we), .wr_beat(v0_wr_beat),
        .wr_data(v0_wr_data), .rd_beat(bs_v0_rbank[BEAT_W-1:0]), .rd_data(v0_rd));
    assign v0_wr_beat = busy_i ? write_beat[BEAT_W-1:0] : ext_v0_beat[BEAT_W-1:0];
    assign v0_rdata = v0_rd;

    // operand collector -> Math RF -> lane
    wire        col_req_ready, col_op_valid;
    wire [TAG_W-1:0] col_op_tag;
    wire [2:0]  col_op_fp;
    wire [63:0] op_a, op_b, op_c;
    wire        op_scalar_en;
    wire [63:0] op_scalar;
    wire        col_busy;
    wire [3:0]  col_rd_en;
    wire [4*ROW_W-1:0] col_rd_row;
    wire op_unsupported = (op == 5'd20) || (op == 5'd21) || (op > 5'd21);
    wire is_cmp = (op == 5'd8) || (op == 5'd9);
    wire [4:0]  c_reg = is_cmp ? bs_mask_dst_reg : bs_vd_reg;
    wire [1:0]  c_beat = is_cmp ? bs_mask_dst_bank : beat_sel2;
    wire [4:0]  write_reg = is_cmp ? bs_mask_dst_reg : bs_vd_reg;
    wire [1:0]  write_beat = is_cmp ? bs_mask_dst_bank : beat_sel2;
    wire [2:0]  req_fp = 3'b000;
    wire [14:0] req_reg = {c_reg, bs_vs1_reg, bs_vs2_reg};
    wire [5:0]  req_beat = {c_beat, beat_sel2, beat_sel2};
    wire        col_req_valid;

    aq_rvv_op_collector #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W), .TAG_W(TAG_W)) col(
        .rvv_clk(rvv_clk), .rst_b(cpurst_b), .flush(flush),
        .req_valid(col_req_valid), .req_tag(bs_beat_idx), .req_fp(req_fp),
        .req_reg(req_reg), .req_beat(req_beat),
        .req_scalar_en(1'b0), .req_scalar(64'b0), .req_ready(col_req_ready),
        .op_ready(beat_ack), .op_valid(col_op_valid), .op_tag(col_op_tag),
        .op_fp(col_op_fp), .op_a(op_a), .op_b(op_b), .op_c(op_c),
        .op_scalar_en(op_scalar_en), .op_scalar(op_scalar), .busy(col_busy),
        .rf_rd_en(col_rd_en), .rf_rd_row(col_rd_row),
        .rf_rd_data(rf_rd_data),
        .wb_valid(eng_we != 4'b0000), .wb_is_fp(1'b0), .wb_reg(write_reg),
        .wb_beat(write_beat), .wb_data(write_data));

    wire [63:0] alu_result;
    wire [7:0]  alu_cmp_mask;
    wire        alu_sat;
    aq_rvv_alu #(.LANES(1)) alu(
        .sew(sew), .op(op), .src0(op_a), .src1(op_b), .src2(op_c),
        .slide_src(64'b0), .mask(bs_active),
        .result(alu_result), .cmp_mask(alu_cmp_mask), .sat(alu_sat));

    function [63:0] merge_beat;
        input [2:0] s;
        input [7:0] act;
        input [63:0] nv;
        input [63:0] ov;
        integer i;
        begin
            merge_beat = ov;
            case (s)
            3'd0: for (i=0;i<8;i=i+1) if (act[i]) merge_beat[i*8 +: 8]  = nv[i*8 +: 8];
            3'd1: for (i=0;i<4;i=i+1) if (act[i]) merge_beat[i*16 +: 16] = nv[i*16 +: 16];
            3'd2: for (i=0;i<2;i=i+1) if (act[i]) merge_beat[i*32 +: 32] = nv[i*32 +: 32];
            default: if (act[0]) merge_beat = nv;
            endcase
        end
    endfunction
    wire [63:0] merged = merge_beat(sew, bs_active, alu_result, op_c);

    function [63:0] merge_mask;
        input [63:0] old;
        input [7:0]  cm;
        input [5:0]  sh;
        input [7:0]  act;
        integer i;
        begin
            merge_mask = old;
            for (i = 0; i < 8; i = i + 1)
                if (((sh + i) < 64) && act[i])
                    merge_mask[sh + i] = cm[i];
        end
    endfunction
    wire [63:0] merged_mask = merge_mask(op_c, alu_cmp_mask, bs_mask_dst_shift, bs_active);
    wire [63:0] write_data = is_cmp ? merged_mask : merged;

    // destination row/bank map
    wire [1:0] vd_bank;
    wire [ROW_W-1:0] vd_row;
    aq_rvv_math_rf_map #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W)) vdmap(
        .is_fp(1'b0), .reg_id(write_reg), .beat(write_beat),
        .bank(vd_bank), .row(vd_row));

    wire      write_now = col_op_valid && (req_state == 2'd2);
    wire [3:0] eng_we = write_now ? (4'b0001 << vd_bank) : 4'b0000;
    wire [4*ROW_W-1:0] eng_wr_row = ({{(4*ROW_W-ROW_W){1'b0}}, vd_row} << (vd_bank*ROW_W));
    wire [255:0] rf_wr_data_mux = busy_i ? ({192'b0, write_data} << (vd_bank*64)) : ext_wr_data;
    wire [3:0] rf_we = busy_i ? eng_we : ext_we;
    wire [4*ROW_W-1:0] rf_wr_row = busy_i ? eng_wr_row : ext_wr_row;

    wire [3:0] rf_rd_en = busy_i ? col_rd_en : ext_rd_en;
    wire [4*ROW_W-1:0] rf_rd_row = busy_i ? col_rd_row : ext_rd_row;
    wire [255:0] rf_rd_data;

    aq_rvv_math_rf #(.VLEN(VLEN), .NBEATS(NBEATS), .ROWS(8+8*NBEATS), .ROW_W(ROW_W)) rf(
        .rvv_clk(rvv_clk), .rd_en(rf_rd_en), .rd_row(rf_rd_row),
        .rd_data(rf_rd_data), .we(rf_we), .wr_row(rf_wr_row), .wr_data(rf_wr_data_mux));

    assign ext_rd_data = rf_rd_data;
    // v0 shadow write arbitration
    assign v0_we = busy_i ? (eng_we != 4'b0000 && write_reg == 5'd0) : ext_v0_we;
    assign v0_wr_data = busy_i ? write_data : ext_v0_data;

    // request/state control
    localparam [1:0] R_IDLE = 2'd0, R_ISSUE = 2'd1, R_WAIT = 2'd2;
    assign beat_ack = write_now;
    assign col_req_valid = (state == 1'b1) &&
                           ((req_state == R_ISSUE) ||
                            (req_state == R_IDLE && bs_beat_vld));
    assign start_ready = (state == 1'b0) && bs_start_ready;
    assign busy = busy_i;
    assign done = bs_done;
    assign exc = exc_r;
    assign exc_code = exc_code_r;

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            state <= 1'b0;
            req_state <= R_IDLE;
            exc_r <= 1'b0; exc_code_r <= 2'd0;
        end else if (flush) begin
            state <= 1'b0;
            req_state <= R_IDLE;
            exc_r <= 1'b0; exc_code_r <= 2'd0;
        end else begin
            exc_r <= 1'b0; exc_code_r <= 2'd0;
            if (state == 1'b0) begin
                if (start) begin
                    if (op_unsupported) begin
                        exc_r <= 1'b1; exc_code_r <= 2'd1;
                    end else begin
                        state <= 1'b1; req_state <= R_IDLE;
                    end
                end
            end else begin
                if (start) begin exc_r <= 1'b1; exc_code_r <= 2'd2; end
                if (bs_done) begin
                state <= 1'b0;
                req_state <= R_IDLE;
            end else begin
                case (req_state)
                R_IDLE: if (bs_beat_vld) begin
                    req_state <= col_req_ready ? R_WAIT : R_ISSUE;
                end
                R_ISSUE: if (col_req_ready) begin
                    req_state <= R_WAIT;
                end
                R_WAIT: if (col_op_valid) begin
                    req_state <= R_IDLE;
                end
                default: req_state <= R_IDLE;
                endcase
            end
        end
    end
    end
endmodule
