//======================================================================
// aq_rvv_stateful_engine.v -- cross-beat stateful execution (2e25)
//
// This engine owns the small state that does not fit a single beat:
//   * integer reductions (vredsum/and/or/xor/min/max and widening
//     vwredsum[u]) accumulate over the source group and write element 0 of
//     vd, preserving the rest of the destination register;
//   * mask-prefix unary vmsbf/vmsif/vmsof stream the raw mask beats with a
//     persistent first-hit flag; masked forms fold v0 into the effective
//     source mask exactly as measured against qemu;
//   * viota.m maintains a running prefix population count across beats;
//   * vid.v writes the element index with normal mask/tail handling.
//
// The module consumes the shared beat sequencer's masks/destination
// coordinates and issues direct 64-bit VRF reads (like the Element Walker)
// and ordinary beat writebacks; completion feeds the engine's shared done.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_stateful_engine #(
    parameter VLEN = 128
)(
    input               rvv_clk,
    input               cpurst_b,
    input               flush,
    input               start,
    input      [7:0]    op,
    input      [2:0]    sew,
    input      [7:0]    vl,
    input      [6:0]    vstart,
    input      [4:0]    vd,
    input      [4:0]    vs2,
    input      [4:0]    vs1,
    input      [2:0]    vd_eew,
    // beat sequencer interface
    input               beat_vld,
    input      [7:0]    elem_base,
    input      [7:0]    active_mask,
    input      [63:0]   active_mask64,
    input      [4:0]    bs_vd_reg,
    input      [1:0]    bs_vd_beat,
    input      [4:0]    bs_vs2_reg,
    input      [1:0]    bs_vs2_beat,
    input               last_beat,
    output reg          beat_ack,
    // direct 64-bit VRF read
    output reg          rd_valid,
    output reg  [4:0]   rd_reg,
    output reg  [1:0]   rd_beat,
    input      [63:0]   rd_data,
    // writeback beat
    output reg          wr_valid,
    output reg  [4:0]   wr_reg,
    output reg  [1:0]   wr_beat,
    output reg  [63:0]  wr_data,
    output              done,
    // FP reduction element operation callback (combinational parent result)
    output reg          fp_req_valid,
    output reg  [2:0]   fp_req_op,      // 0 ADD, 1 MIN, 2 MAX
    output reg  [2:0]   fp_req_eew,     // destination element width code
    output reg          fp_req_wide,    // destination is 2*SEW wide
    output reg  [63:0]  fp_req_a,
    output reg  [63:0]  fp_req_b,
    input      [63:0]   fp_req_result,
    input      [4:0]    fp_req_flags,
    output     [4:0]    fp_red_flags,
    // integer reduction element operation callback (math engine ALU)
    output reg          int_req_valid,
    output reg  [6:0]   int_req_op,
    output reg  [2:0]   int_req_sew,
    output reg  [63:0]  int_req_a,
    output reg  [63:0]  int_req_b,
    input      [63:0]   int_req_result
);
    localparam [7:0] OP_VREDSUM   = `RVV_ALU_VREDSUM;
    localparam [7:0] OP_VREDAND   = `RVV_ALU_VREDAND;
    localparam [7:0] OP_VREDOR    = `RVV_ALU_VREDOR;
    localparam [7:0] OP_VREDXOR   = `RVV_ALU_VREDXOR;
    localparam [7:0] OP_VREDMINU  = `RVV_ALU_VREDMINU;
    localparam [7:0] OP_VREDMIN   = `RVV_ALU_VREDMIN;
    localparam [7:0] OP_VREDMAXU  = `RVV_ALU_VREDMAXU;
    localparam [7:0] OP_VREDMAX   = `RVV_ALU_VREDMAX;
    localparam [7:0] OP_VWREDSUMU = `RVV_ALU_VWREDSUMU;
    localparam [7:0] OP_VWREDSUM  = `RVV_ALU_VWREDSUM;
    localparam [7:0] OP_VMSBF     = `RVV_ALU_VMSBF;
    localparam [7:0] OP_VMSIF     = `RVV_ALU_VMSIF;
    localparam [7:0] OP_VMSOF     = `RVV_ALU_VMSOF;
    localparam [7:0] OP_VIOTA     = `RVV_ALU_VIOTA;
    localparam [7:0] OP_VID       = `RVV_ALU_VID;
    localparam [7:0] OP_FP_REDUSUM = `RVV_FPU_REDUSUM;
    localparam [7:0] OP_FP_REDOSUM = `RVV_FPU_REDOSUM;
    localparam [7:0] OP_FP_REDMAX  = `RVV_FPU_REDMAX;
    localparam [7:0] OP_FP_REDMIN  = `RVV_FPU_REDMIN;
    localparam [7:0] OP_FP_WREDUSUM= `RVV_FPU_WREDUSUM;
    localparam [7:0] OP_FP_WREDOSUM= `RVV_FPU_WREDOSUM;
    localparam [6:0] ALU_ADD  = {2'b0, `RVV_ALU_ADD};
    localparam [6:0] ALU_AND  = {2'b0, `RVV_ALU_AND};
    localparam [6:0] ALU_OR   = {2'b0, `RVV_ALU_OR};
    localparam [6:0] ALU_XOR  = {2'b0, `RVV_ALU_XOR};
    localparam [6:0] ALU_MIN  = {2'b0, `RVV_ALU_MIN};
    localparam [6:0] ALU_MAX  = {2'b0, `RVV_ALU_MAX};
    localparam [6:0] ALU_MINU = {2'b0, `RVV_ALU_MINU};
    localparam [6:0] ALU_MAXU = {2'b0, `RVV_ALU_MAXU};

    localparam [3:0] ST_IDLE      = 4'd0,
                     ST_RED_SEED  = 4'd1,
                     ST_RED_BEAT  = 4'd2,
                     ST_RED_ELEM  = 4'd3,
                     ST_RED_OLD   = 4'd4,
                     ST_RED_WRITE = 4'd5,
                     ST_RED_WAIT  = 4'd13,
                     ST_MSK0      = 4'd6,
                     ST_MSK1      = 4'd7,
                     ST_BEAT_OLD  = 4'd8,
                     ST_BEAT_CALC = 4'd9,
                     ST_DONE      = 4'd10;

    reg [3:0]  state;
    reg [7:0]  op_r;
    reg [2:0]  sew_r;
    reg [4:0]  vd_r, vs2_r, vs1_r;
    reg [2:0]  vd_eew_r;
    reg [63:0] acc_r, src_buf, old_buf;
    reg [2:0]  e_cnt;
    reg [7:0]  beat_act_r;
    reg        beat_last_r;
    reg [7:0]  beat_base_r;
    reg [7:0]  beat_act8_r;
    reg [63:0] beat_act64_r;
    reg [4:0]  beat_vd_reg_r;
    reg [1:0]  beat_vd_beat_r;
    reg [127:0] mask_buf;
    reg [7:0]  prefix_count_r;
    reg        first_found_r;
    reg [4:0]  fp_red_flags_r;

    //------------------------------------------------------------------
    // helpers
    //------------------------------------------------------------------
    function [2:0] last_sub_of;
        input [2:0] s;
        begin
            case (s)
            3'd0: last_sub_of = 3'd7;
            3'd1: last_sub_of = 3'd3;
            3'd2: last_sub_of = 3'd1;
            default: last_sub_of = 3'd0;
            endcase
        end
    endfunction

    function [63:0] get_elem;
        input [63:0] word;
        input [2:0]  eew;
        input [2:0]  sub;
        begin
            case (eew)
            3'd0: get_elem = {56'b0, word[sub*8  +: 8]};
            3'd1: get_elem = {48'b0, word[sub*16 +: 16]};
            3'd2: get_elem = {32'b0, word[sub*32 +: 32]};
            default: get_elem = word;
            endcase
        end
    endfunction

    function [63:0] put_elem;
        input [63:0] word;
        input [2:0]  eew;
        input [2:0]  sub;
        input [63:0] val;
        reg [63:0] tmp;
        begin
            tmp = word;
            case (eew)
            3'd0: tmp[sub*8  +: 8]  = val[7:0];
            3'd1: tmp[sub*16 +: 16] = val[15:0];
            3'd2: tmp[sub*32 +: 32] = val[31:0];
            default: tmp = val;
            endcase
            put_elem = tmp;
        end
    endfunction

    function [63:0] mask_w;
        input [2:0] w;
        begin
            case (w)
            3'd0: mask_w = 64'h0000_0000_0000_00ff;
            3'd1: mask_w = 64'h0000_0000_0000_ffff;
            3'd2: mask_w = 64'h0000_0000_ffff_ffff;
            default: mask_w = 64'hffff_ffff_ffff_ffff;
            endcase
        end
    endfunction

    function [63:0] sext_w;
        input [63:0] v;
        input [2:0]  w;
        begin
            case (w)
            3'd0: sext_w = {{56{v[7]}},  v[7:0]};
            3'd1: sext_w = {{48{v[15]}}, v[15:0]};
            3'd2: sext_w = {{32{v[31]}}, v[31:0]};
            default: sext_w = v;
            endcase
        end
    endfunction

    //------------------------------------------------------------------
    // derived values
    //------------------------------------------------------------------
    wire [2:0] last_sub_w = last_sub_of(sew_r);
    wire is_fp_red_w = (op_r >= OP_FP_REDUSUM) && (op_r <= OP_FP_WREDOSUM);
    wire fp_red_wide_w = (op_r == OP_FP_WREDUSUM) || (op_r == OP_FP_WREDOSUM);
    assign fp_red_flags = fp_red_flags_r;

    wire [127:0] mask_shift_w = mask_buf >> beat_base_r;
    wire [7:0]   src_slice_w  = mask_shift_w[7:0];
    wire [7:0]   iota_eff_w   = src_slice_w & beat_act8_r;
    wire [63:0]  src_mask_word_w = beat_vd_beat_r[0] ? mask_buf[127:64]
                                                    : mask_buf[63:0];
    wire [63:0]  mask_src_eff_w = src_mask_word_w & beat_act64_r;

    // Staged 64-bit prefix-OR network for the mask-prefix family.
    wire [63:0] mask_pref_inc, mask_pref_prev;
    wire [7:0]  mask_pref_pop;
    wire [6:0]  mask_pref_ctz;
    wire        mask_pref_ctz_v;
    aq_rvv_mask64 u_masknet (
        .x(mask_src_eff_w), .prefix_inc(mask_pref_inc),
        .prefix_prev(mask_pref_prev), .pop(mask_pref_pop),
        .ctz(mask_pref_ctz), .ctz_valid(mask_pref_ctz_v));

    reg [63:0] mask_resbits_c;
    always @(*) begin
        case (op_r)
        OP_VMSBF: mask_resbits_c = ~mask_pref_inc;
        OP_VMSIF: mask_resbits_c = ~mask_pref_prev;
        OP_VMSOF: mask_resbits_c = mask_src_eff_w & ~mask_pref_prev;
        default:  mask_resbits_c = 64'd0;
        endcase
    end
    wire [63:0] mask_active_bits_w = first_found_r ? 64'd0 : mask_resbits_c;
    wire [63:0] mask_new_word_w = (old_buf & ~beat_act64_r) |
                                  (mask_active_bits_w & beat_act64_r);

    reg [63:0] red_elem_w;
    wire is_red_widen_w = (op_r == OP_VWREDSUMU) || (op_r == OP_VWREDSUM);
    wire [2:0] red_width_w = is_red_widen_w ? vd_eew_r : sew_r;
    always @(*) begin
        red_elem_w = get_elem(src_buf, sew_r, e_cnt) & mask_w(sew_r);
    end

    // Integer reductions route their per-element update through the math
    // engine's shared segmented ALU (aq_rvv_alu/aq_rvv_lane).  The result
    // is width-masked here; redundant upper bits from the 64-bit lane are
    // discarded before latching into the accumulator.
    always @(*) begin
        int_req_valid = 1'b0;
        int_req_op    = ALU_ADD;
        int_req_sew   = sew_r;
        int_req_a     = acc_r;
        int_req_b     = red_elem_w;
        if (state == ST_RED_ELEM && !is_fp_red_w && beat_act_r[e_cnt]) begin
            int_req_valid = 1'b1;
            int_req_sew   = red_width_w;
            int_req_b     = (op_r == OP_VWREDSUM)
                            ? sext_w(red_elem_w, sew_r) : red_elem_w;
            case (op_r)
            OP_VREDAND:  int_req_op = ALU_AND;
            OP_VREDOR:   int_req_op = ALU_OR;
            OP_VREDXOR:  int_req_op = ALU_XOR;
            OP_VREDMINU: int_req_op = ALU_MINU;
            OP_VREDMAXU: int_req_op = ALU_MAXU;
            OP_VREDMIN:  int_req_op = ALU_MIN;
            OP_VREDMAX:  int_req_op = ALU_MAX;
            default:     int_req_op = ALU_ADD;
            endcase
        end
    end

    // FP reductions send each active source element together with the
    // running accumulator to the math engine's shared FP datapath.  The
    // integer reductions now share the math engine's segmented ALU.
    always @(*) begin
        fp_req_valid = 1'b0;
        fp_req_op    = 3'd0;
        fp_req_eew   = vd_eew_r;
        fp_req_wide  = 1'b0;
        fp_req_a     = acc_r;
        fp_req_b     = red_elem_w;
        if (state == ST_RED_ELEM && is_fp_red_w && beat_act_r[e_cnt]) begin
            fp_req_valid = 1'b1;
            fp_req_eew   = vd_eew_r;
            fp_req_wide  = fp_red_wide_w;
            case (op_r)
            OP_FP_REDMIN: fp_req_op = 3'd1;
            OP_FP_REDMAX: fp_req_op = 3'd2;
            default:      fp_req_op = 3'd0;  // ordered/unordered/widening sums
            endcase
        end
    end

    // Staged 8-bit popcount + exclusive prefix-popcount network for viota.
    wire [3:0]  iota_pop_w;
    wire [31:0] iota_pref_w;
    aq_rvv_mask8 u_iotanet (
        .x(iota_eff_w), .pop(iota_pop_w), .prefix(iota_pref_w));

    integer ei;
    reg [63:0] word_tmp_c;
    reg [7:0]  iot_cnt_c;
    reg [7:0]  vid_idx_c;
    always @(*) begin
        word_tmp_c = old_buf;
        iot_cnt_c  = 8'd0;
        vid_idx_c  = 8'd0;
        if (op_r == OP_VIOTA) begin
            for (ei = 0; ei < 8; ei = ei + 1) begin
                if (beat_act8_r[ei]) begin
                    iot_cnt_c = prefix_count_r +
                                {4'b0, iota_pref_w[ei*4 +: 4]};
                    word_tmp_c = put_elem(word_tmp_c, sew_r, ei[2:0],
                                          {56'b0, iot_cnt_c});
                end
            end
        end else if (op_r == OP_VID) begin
            for (ei = 0; ei < 8; ei = ei + 1) begin
                if (beat_act8_r[ei]) begin
                    vid_idx_c = beat_base_r + {5'b0, ei[2:0]};
                    word_tmp_c = put_elem(word_tmp_c, sew_r, ei[2:0],
                                          {56'b0, vid_idx_c});
                end
            end
        end else begin
            word_tmp_c = mask_new_word_w;
        end
    end
    wire [63:0] beat_calc_word_w = word_tmp_c;

    assign done = (state == ST_DONE);

    //------------------------------------------------------------------
    // read/write/ack outputs
    //------------------------------------------------------------------
    always @(*) begin
        rd_valid = 1'b0;
        rd_reg   = 5'd0;
        rd_beat  = 2'd0;
        wr_valid = 1'b0;
        wr_reg   = 5'd0;
        wr_beat  = 2'd0;
        wr_data  = 64'd0;
        beat_ack = 1'b0;
        case (state)
        ST_RED_SEED: begin
            rd_valid = 1'b1;
            rd_reg   = vs1_r;
            rd_beat  = 2'd0;
        end
        ST_RED_BEAT: begin
            if (beat_vld) begin
                rd_valid = 1'b1;
                rd_reg   = bs_vs2_reg;
                rd_beat  = bs_vs2_beat;
            end
        end
        ST_RED_ELEM: begin
            if (e_cnt == last_sub_w && !(is_fp_red_w && beat_act_r[e_cnt]))
                beat_ack = 1'b1;
        end
        ST_RED_WAIT: begin
            // the FP element this beat ended on commits here
            if (e_cnt == last_sub_w)
                beat_ack = 1'b1;
        end
        ST_RED_OLD: begin
            rd_valid = 1'b1;
            rd_reg   = vd_r;
            rd_beat  = 2'd0;
        end
        ST_RED_WRITE: begin
            wr_valid = 1'b1;
            wr_reg   = vd_r;
            wr_beat  = 2'd0;
            wr_data  = put_elem(old_buf, vd_eew_r, 3'd0, acc_r);
        end
        ST_MSK0: begin
            rd_valid = 1'b1;
            rd_reg   = vs2_r;
            rd_beat  = 2'd0;
        end
        ST_MSK1: begin
            rd_valid = 1'b1;
            rd_reg   = vs2_r;
            rd_beat  = 2'd1;
        end
        ST_BEAT_OLD: begin
            if (beat_vld) begin
                rd_valid = 1'b1;
                rd_reg   = bs_vd_reg;
                rd_beat  = bs_vd_beat;
            end
        end
        ST_BEAT_CALC: begin
            wr_valid = 1'b1;
            wr_reg   = beat_vd_reg_r;
            wr_beat  = beat_vd_beat_r;
            wr_data  = beat_calc_word_w;
            beat_ack = 1'b1;
        end
        default: ;
        endcase
    end

    //------------------------------------------------------------------
    // control state machine
    //------------------------------------------------------------------
    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            state <= ST_IDLE;
            op_r <= 8'd0;
            sew_r <= 3'd0;
            vd_r <= 5'd0; vs2_r <= 5'd0; vs1_r <= 5'd0;
            vd_eew_r <= 3'd0;
            acc_r <= 64'd0; src_buf <= 64'd0; old_buf <= 64'd0;
            e_cnt <= 3'd0;
            beat_act_r <= 8'd0;
            beat_last_r <= 1'b0;
            beat_base_r <= 8'd0;
            beat_act8_r <= 8'd0;
            beat_act64_r <= 64'd0;
            beat_vd_reg_r <= 5'd0;
            beat_vd_beat_r <= 2'd0;
            mask_buf <= 128'd0;
            prefix_count_r <= 8'd0;
            first_found_r <= 1'b0;
            fp_red_flags_r <= 5'd0;
        end else if (flush) begin
            state <= ST_IDLE;
            e_cnt <= 3'd0;
            acc_r <= 64'd0;
            src_buf <= 64'd0;
            old_buf <= 64'd0;
            prefix_count_r <= 8'd0;
            first_found_r <= 1'b0;
            fp_red_flags_r <= 5'd0;
        end else if (state == ST_IDLE) begin
            if (start) begin
                op_r <= op;
                sew_r <= sew;
                vd_r <= vd;
                vs2_r <= vs2;
                vs1_r <= vs1;
                vd_eew_r <= vd_eew;
                acc_r <= 64'd0;
                src_buf <= 64'd0;
                old_buf <= 64'd0;
                e_cnt <= 3'd0;
                beat_act_r <= 8'd0;
                beat_act8_r <= 8'd0;
                beat_act64_r <= 64'd0;
                beat_last_r <= 1'b0;
                beat_base_r <= 8'd0;
                beat_vd_reg_r <= 5'd0;
                beat_vd_beat_r <= 2'd0;
                mask_buf <= 128'd0;
                prefix_count_r <= 8'd0;
                first_found_r <= 1'b0;
                fp_red_flags_r <= 5'd0;
                if ((vl == 8'd0) || ({1'b0, vstart} >= vl)) begin
                    state <= ST_DONE;
                end else if (op == OP_VMSBF || op == OP_VMSIF ||
                             op == OP_VMSOF || op == OP_VIOTA) begin
                    state <= ST_MSK0;
                end else if (op == OP_VID) begin
                    state <= ST_BEAT_OLD;
                end else begin
                    state <= ST_RED_SEED;
                end
            end
        end else begin
            case (state)
            ST_RED_SEED: begin
                acc_r <= rd_data & mask_w(vd_eew_r);
                e_cnt <= 3'd0;
                state <= ST_RED_BEAT;
            end
            ST_RED_BEAT: begin
                if (beat_vld) begin
                    src_buf <= rd_data;
                    beat_act_r <= active_mask;
                    beat_last_r <= last_beat;
                    e_cnt <= 3'd0;
                    state <= ST_RED_ELEM;
                end
            end
            ST_RED_ELEM: begin
                // 2e35: FP reduction elements go through the pipelined FMA
                // column, so the result/flags are valid one cycle after the
                // request: defer the accumulate+advance to ST_RED_WAIT.
                // Integer elements complete combinationally as before.
                if (is_fp_red_w && beat_act_r[e_cnt]) begin
                    state <= ST_RED_WAIT;
                end else begin
                    if (beat_act_r[e_cnt])
                        acc_r <= int_req_result & mask_w(red_width_w);
                    if (e_cnt == last_sub_w) begin
                        if (beat_last_r)
                            state <= ST_RED_OLD;
                        else
                            state <= ST_RED_BEAT;
                        e_cnt <= 3'd0;
                    end else begin
                        e_cnt <= e_cnt + 3'd1;
                    end
                end
            end
            ST_RED_WAIT: begin
                acc_r <= fp_req_result;
                fp_red_flags_r <= fp_red_flags_r | fp_req_flags;
                if (e_cnt == last_sub_w) begin
                    if (beat_last_r)
                        state <= ST_RED_OLD;
                    else
                        state <= ST_RED_BEAT;
                    e_cnt <= 3'd0;
                end else begin
                    e_cnt <= e_cnt + 3'd1;
                    state <= ST_RED_ELEM;
                end
            end
            ST_RED_OLD: begin
                old_buf <= rd_data;
                state <= ST_RED_WRITE;
            end
            ST_RED_WRITE: begin
                state <= ST_DONE;
            end
            ST_MSK0: begin
                mask_buf[63:0] <= rd_data;
                state <= ST_MSK1;
            end
            ST_MSK1: begin
                mask_buf[127:64] <= rd_data;
                state <= ST_BEAT_OLD;
            end
            ST_BEAT_OLD: begin
                if (beat_vld) begin
                    old_buf <= rd_data;
                    beat_base_r <= elem_base;
                    beat_act8_r <= active_mask;
                    beat_act64_r <= active_mask64;
                    beat_vd_reg_r <= bs_vd_reg;
                    beat_vd_beat_r <= bs_vd_beat;
                    beat_last_r <= last_beat;
                    state <= ST_BEAT_CALC;
                end
            end
            ST_BEAT_CALC: begin
                if (op_r == OP_VIOTA)
                    prefix_count_r <= prefix_count_r + {4'b0, iota_pop_w};
                if (op_r == OP_VMSBF || op_r == OP_VMSIF || op_r == OP_VMSOF)
                    first_found_r <= first_found_r | (|mask_src_eff_w);
                if (beat_last_r)
                    state <= ST_DONE;
                else
                    state <= ST_BEAT_OLD;
            end
            ST_DONE: begin
                state <= ST_IDLE;
            end
            default: state <= ST_IDLE;
            endcase
        end
    end
endmodule
