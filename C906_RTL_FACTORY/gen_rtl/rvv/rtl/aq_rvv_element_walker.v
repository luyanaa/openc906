//======================================================================
// aq_rvv_element_walker.v -- multi-cycle indexed VRF elemental walker
//
// Cross-element instructions do not build a full VLEN permutation crossbar.
// Instead one 64-bit destination beat is assembled at a time from shared
// VRF reads: gather, slides and vcompress issue indexed 64-bit reads through
// the engine's ordinary RF read port, reuse the beat sequencer's body/v0
// masks and destination coordinates, and return ordinary beat writebacks.
//
// Supported families:
//   vrgather.vv/vx/vi and vrgatherei16.vv  (per-element source selection)
//   vslideup.vx/vi, vslidedown.vx/vi        (offset shift)
//   vslide1up.vx/vfslide1up.vf             (one-element shift + scalar)
//   vslide1down.vx/vfslide1down.vf
//   vcompress.vm                           (mask-compacting output pack)
//
// The FP slide1 forms apply the same SEW-width NaN-box rule as the scalar
// moves (misboxed -> canonical qNaN at SEW).  Tail and inactive destination
// elements are preserved (undisturbed policy), including for vslidedown
// with vstart and vcompress partial output beats.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_element_walker #(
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
    input      [2:0]    vlmul,
    input      [4:0]    vd,
    input      [4:0]    vs2,
    input      [4:0]    vs1,
    input      [2:0]    vd_emul,
    input      [2:0]    vs2_eew,
    input      [2:0]    vs2_emul,
    input      [2:0]    vs1_eew,
    input      [2:0]    vs1_emul,
    input               scalar_en,
    input      [63:0]   scalar,
    // beat sequencer interface (not used for vcompress: its beat_seq is
    // not started)
    input               beat_vld,
    input      [7:0]    elem_base,
    input      [7:0]    active_mask,
    input      [4:0]    bs_vd_reg,
    input      [1:0]    bs_vd_beat,
    input               last_beat,
    output reg          beat_ack,
    // direct VRF read request (one 64-bit beat, combinational data return)
    output reg          rd_valid,
    output reg  [4:0]   rd_reg,
    output reg  [1:0]   rd_beat,
    input      [63:0]   rd_data,
    // beat writeback (driven into the shared VRF/writeback record)
    output reg          wr_valid,
    output reg  [4:0]   wr_reg,
    output reg  [1:0]   wr_beat,
    output reg  [63:0]  wr_data,
    output              done
);
    localparam [7:0] OP_VRGATHER    = `RVV_ALU_VRGATHER;
    localparam [7:0] OP_VSLIDEUP    = `RVV_ALU_VSLIDEUP;
    localparam [7:0] OP_VSLIDEDOWN  = `RVV_ALU_VSLIDEDOWN;
    localparam [7:0] OP_VSLIDE1UP   = `RVV_ALU_VSLIDE1UP;
    localparam [7:0] OP_VSLIDE1DOWN = `RVV_ALU_VSLIDE1DOWN;
    localparam [7:0] OP_VFSLIDE1UP  = `RVV_FPU_VFSLIDE1UP;
    localparam [7:0] OP_VFSLIDE1DN  = `RVV_FPU_VFSLIDE1DOWN;
    localparam [7:0] OP_VCOMPRESS   = `RVV_ALU_VCOMPRESS;

    localparam [3:0] EW_IDLE       = 4'd0,
                     EW_BEAT_OLD   = 4'd1,
                     EW_ELEM       = 4'd2,
                     EW_GIDX       = 4'd3,
                     EW_WRITE      = 4'd4,
                     EW_DONE       = 4'd5,
                     EW_C_RDM0     = 4'd6,
                     EW_C_RDM1     = 4'd7,
                     EW_C_RDSRC    = 4'd8,
                     EW_C_SCAN     = 4'd9,
                     EW_C_WRITE    = 4'd10,
                     EW_C_FIN      = 4'd11,
                     EW_C_FIN_OLD  = 4'd12,
                     EW_C_FIN_WR   = 4'd13;

    reg [3:0]  state;
    reg [7:0]  op_r;
    reg [2:0]  sew_r;
    reg [2:0]  vlmul_r;
    reg [2:0]  vd_emul_r, vs2_eew_r, vs2_emul_r, vs1_eew_r, vs1_emul_r;
    reg [7:0]  vl_r;
    reg [6:0]  vstart_r;
    reg [4:0]  vd_r, vs2_r, vs1_r;
    reg        scalar_en_r;
    reg [63:0] scalar_r;
    reg [7:0]  vlmax_r;

    reg [2:0]  e_cnt;
    reg [63:0] out_buf;
    reg [7:0]  beat_base_r;
    reg [7:0]  beat_act_r;
    reg [4:0]  beat_vd_reg_r;
    reg [1:0]  beat_vd_beat_r;
    reg        beat_last_r;
    reg [6:0]  idx_val_r;

    // compress state
    reg [127:0] mask_buf;
    reg [63:0]  cb_src_buf, cb_out_buf, cb_old_buf, cb_wr_data_r;
    reg [3:0]   cb_src_beat, cb_out_beat;
    reg [3:0]   cb_sub, cb_out_sub;
    reg [5:0]   cb_wr_map_r;

    //------------------------------------------------------------------
    // reusable geometry helpers
    //------------------------------------------------------------------
    function [7:0] vlmax_of;
        input [2:0] s;
        input [2:0] lm;
        integer base;
        begin
            base = (VLEN / 8) >> s;
            if (lm[2]) begin
                case (lm)
                3'b101: base = base >> 3;   // mf8
                3'b110: base = base >> 2;   // mf4
                3'b111: base = base >> 1;   // mf2
                default: base = base;
                endcase
            end else begin
                base = base << lm[1:0];
            end
            vlmax_of = base[7:0];
        end
    endfunction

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

    function [3:0] epb_of;
        input [2:0] s;
        begin
            case (s)
            3'd0: epb_of = 4'd8;
            3'd1: epb_of = 4'd4;
            3'd2: epb_of = 4'd2;
            default: epb_of = 4'd1;
            endcase
        end
    endfunction

    // physical 64-bit beat for a logical group beat index
    function [5:0] beat_map;
        input [4:0] base;
        input [2:0] emul;
        input [3:0] lb;
        integer off;
        reg [4:0] rg;
        reg bt;
        begin
            if (emul[2]) begin
                rg = base;
                bt = 1'b0;
            end else begin
                off = {28'b0, lb} >> 1;
                rg = base + off[4:0];
                bt = lb[0];
            end
            beat_map = {rg, bt};
        end
    endfunction

    // physical register / beat / sub-element for a logical element index
    function [8:0] elem_map;
        input [4:0] base;
        input [2:0] eew;
        input [2:0] emul;
        input [6:0] idx;
        integer sh, lb, sub, off;
        reg [4:0] rg;
        reg bt;
        begin
            sh  = 32'd3 - {29'b0, eew};
            lb  = {25'b0, idx} >> sh;
            sub = {25'b0, idx} & ((32'd1 << sh) - 32'd1);
            if (emul[2]) begin
                rg = base;
                bt = 1'b0;
            end else begin
                off = lb >> 1;
                rg = base + off[4:0];
                bt = lb[0];
            end
            elem_map = {rg, bt, sub[2:0]};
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

    function [63:0] fp_scalar_box;
        input [63:0] v;
        input [2:0]  s;
        begin
            case (s)
            3'd1: fp_scalar_box = (&v[63:16]) ? {48'b0, v[15:0]} : 64'h0000_0000_0000_7e00;
            3'd2: fp_scalar_box = (&v[63:32]) ? {32'b0, v[31:0]} : 64'h0000_0000_7fc0_0000;
            default: fp_scalar_box = v;
            endcase
        end
    endfunction

    //------------------------------------------------------------------
    // derived element/beat controls
    //------------------------------------------------------------------
    wire [2:0]  last_sub_w = last_sub_of(sew_r);
    wire [3:0]  epb_w      = epb_of(sew_r);
    wire [7:0]  g_idx_w    = beat_base_r + {5'b0, e_cnt};
    wire [63:0] g64_w      = {56'b0, g_idx_w};
    wire [63:0] vlmax64_w  = {56'b0, vlmax_r};
    wire [7:0]  vl_last_w  = vl_r - 8'd1;
    wire        cur_act_w  = beat_act_r[e_cnt];
    wire        is_fp_slide_w = (op_r == OP_VFSLIDE1UP) ||
                                (op_r == OP_VFSLIDE1DN);
    wire [63:0] scalar_elem_w = is_fp_slide_w
                                ? fp_scalar_box(scalar_r, sew_r) : scalar_r;

    wire        gather_scalar_oor_w = (scalar_r >= vlmax64_w);
    wire        slideup_skip_w      = (scalar_r > g64_w);
    wire [64:0] slidedown_sum_w     = {1'b0, scalar_r} + {1'b0, g64_w};
    wire        slidedown_oor_w     = (slidedown_sum_w >= {1'b0, vlmax64_w});
    wire        slide1up_scalar_w   = (g_idx_w == 8'd0);
    wire        slide1down_scalar_w = (g_idx_w == vl_last_w);
    wire        idx_oor_w           = ({1'b0, idx_val_r} >= vlmax_r);

    wire [8:0] idx_map_w = elem_map(vs1_r, vs1_eew_r, vs1_emul_r, g_idx_w[6:0]);
    wire [63:0] idx_elem_w = get_elem(rd_data, vs1_eew_r, idx_map_w[2:0]);

    reg  [6:0] src_idx_c;
    reg  [8:0] src_map_c;
    always @(*) begin
        src_idx_c = 7'd0;
        if (state == EW_GIDX) begin
            src_idx_c = idx_val_r;
        end else begin
            case (op_r)
            OP_VRGATHER:    src_idx_c = scalar_r[6:0];
            OP_VSLIDEUP:    src_idx_c = g_idx_w[6:0] - scalar_r[6:0];
            OP_VSLIDE1UP:   src_idx_c = g_idx_w[6:0] - 7'd1;
            OP_VSLIDE1DOWN: src_idx_c = g_idx_w[6:0] + 7'd1;
            OP_VFSLIDE1UP:  src_idx_c = g_idx_w[6:0] - 7'd1;
            OP_VFSLIDE1DN:  src_idx_c = g_idx_w[6:0] + 7'd1;
            default:        src_idx_c = 7'd0;
            endcase
            // slidedown needs the 64-bit sum for the range test; only the low
            // seven bits index the source once the range test passes.
            if (op_r == OP_VSLIDEDOWN)
                src_idx_c = g_idx_w[6:0] + scalar_r[6:0];
        end
        src_map_c = elem_map(vs2_r, vs2_eew_r, vs2_emul_r, src_idx_c);
    end

    // compress derived values
    wire [7:0] cb_base_idx_w = {4'b0, cb_src_beat} << (3'd3 - sew_r);
    wire [7:0] cb_cur_idx_w  = cb_base_idx_w + {4'b0, cb_sub};
    wire [7:0] cb_next_base_w = ({4'b0, cb_src_beat} + 8'd1) << (3'd3 - sew_r);
    wire       cb_mask_bit_w = mask_buf[cb_cur_idx_w[6:0]];
    wire [5:0] cb_src_map_w  = beat_map(vs2_r, vs2_emul_r, cb_src_beat);
    wire [5:0] cb_dst_map_w  = beat_map(vd_r, vd_emul_r, cb_out_beat);
    wire [63:0] cb_ins_elem_w = get_elem(cb_src_buf, sew_r, cb_sub[2:0]);
    wire [63:0] cb_out_next_w = put_elem(cb_out_buf, sew_r,
                                         cb_out_sub[2:0], cb_ins_elem_w);

    reg [63:0] cb_fin_merged_c;
    integer ci;
    always @(*) begin
        cb_fin_merged_c = cb_old_buf;
        for (ci = 0; ci < 8; ci = ci + 1) begin
            if (ci[3:0] < cb_out_sub)
                cb_fin_merged_c = put_elem(cb_fin_merged_c, sew_r, ci[2:0],
                                           get_elem(cb_out_buf, sew_r, ci[2:0]));
        end
    end

    assign done = (state == EW_DONE);

    //------------------------------------------------------------------
    // read / write / ack outputs
    //------------------------------------------------------------------
    always @(*) begin
        rd_valid = 1'b0;
        rd_reg   = 5'd0;
        rd_beat  = 2'd0;
        wr_valid = 1'b0;
        wr_reg   = 5'd0;
        wr_beat  = 2'd0;
        wr_data  = 64'b0;
        beat_ack = 1'b0;

        case (state)
        EW_BEAT_OLD: begin
            if (beat_vld) begin
                rd_valid = 1'b1;
                rd_reg   = bs_vd_reg;
                rd_beat  = bs_vd_beat;
            end
        end
        EW_ELEM: begin
            if (cur_act_w) begin
                case (op_r)
                OP_VRGATHER: begin
                    if (!scalar_en_r) begin
                        rd_valid = 1'b1;
                        rd_reg   = idx_map_w[8:4];
                        rd_beat  = {1'b0, idx_map_w[3]};
                    end else if (!gather_scalar_oor_w) begin
                        rd_valid = 1'b1;
                        rd_reg   = src_map_c[8:4];
                        rd_beat  = {1'b0, src_map_c[3]};
                    end
                end
                OP_VSLIDEUP: begin
                    if (!slideup_skip_w) begin
                        rd_valid = 1'b1;
                        rd_reg   = src_map_c[8:4];
                        rd_beat  = {1'b0, src_map_c[3]};
                    end
                end
                OP_VSLIDEDOWN: begin
                    if (!slidedown_oor_w) begin
                        rd_valid = 1'b1;
                        rd_reg   = src_map_c[8:4];
                        rd_beat  = {1'b0, src_map_c[3]};
                    end
                end
                OP_VSLIDE1UP: begin
                    if (!slide1up_scalar_w) begin
                        rd_valid = 1'b1;
                        rd_reg   = src_map_c[8:4];
                        rd_beat  = {1'b0, src_map_c[3]};
                    end
                end
                OP_VSLIDE1DOWN: begin
                    if (!slide1down_scalar_w) begin
                        rd_valid = 1'b1;
                        rd_reg   = src_map_c[8:4];
                        rd_beat  = {1'b0, src_map_c[3]};
                    end
                end
                OP_VFSLIDE1UP: begin
                    if (!slide1up_scalar_w) begin
                        rd_valid = 1'b1;
                        rd_reg   = src_map_c[8:4];
                        rd_beat  = {1'b0, src_map_c[3]};
                    end
                end
                OP_VFSLIDE1DN: begin
                    if (!slide1down_scalar_w) begin
                        rd_valid = 1'b1;
                        rd_reg   = src_map_c[8:4];
                        rd_beat  = {1'b0, src_map_c[3]};
                    end
                end
                default: ;
                endcase
            end
        end
        EW_GIDX: begin
            if (!idx_oor_w) begin
                rd_valid = 1'b1;
                rd_reg   = src_map_c[8:4];
                rd_beat  = {1'b0, src_map_c[3]};
            end
        end
        EW_WRITE: begin
            wr_valid = 1'b1;
            wr_reg   = beat_vd_reg_r;
            wr_beat  = beat_vd_beat_r;
            wr_data  = out_buf;
            beat_ack = 1'b1;
        end
        EW_C_RDM0: begin
            rd_valid = 1'b1;
            rd_reg   = vs1_r;
            rd_beat  = 2'd0;
        end
        EW_C_RDM1: begin
            rd_valid = 1'b1;
            rd_reg   = vs1_r;
            rd_beat  = 2'd1;
        end
        EW_C_RDSRC: begin
            rd_valid = 1'b1;
            rd_reg   = cb_src_map_w[5:1];
            rd_beat  = {1'b0, cb_src_map_w[0]};
        end
        EW_C_WRITE: begin
            wr_valid = 1'b1;
            wr_reg   = cb_wr_map_r[5:1];
            wr_beat  = {1'b0, cb_wr_map_r[0]};
            wr_data  = cb_wr_data_r;
        end
        EW_C_FIN_OLD: begin
            rd_valid = 1'b1;
            rd_reg   = cb_dst_map_w[5:1];
            rd_beat  = {1'b0, cb_dst_map_w[0]};
        end
        EW_C_FIN_WR: begin
            wr_valid = 1'b1;
            wr_reg   = cb_dst_map_w[5:1];
            wr_beat  = {1'b0, cb_dst_map_w[0]};
            wr_data  = cb_fin_merged_c;
        end
        default: ;
        endcase
    end

    //------------------------------------------------------------------
    // control state machine
    //------------------------------------------------------------------
    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            state <= EW_IDLE;
            op_r <= 8'd0;
            sew_r <= 3'd0; vlmul_r <= 3'd0;
            vd_emul_r <= 3'd0; vs2_eew_r <= 3'd0; vs2_emul_r <= 3'd0;
            vs1_eew_r <= 3'd0; vs1_emul_r <= 3'd0;
            vl_r <= 8'd0; vstart_r <= 7'd0;
            vd_r <= 5'd0; vs2_r <= 5'd0; vs1_r <= 5'd0;
            scalar_en_r <= 1'b0; scalar_r <= 64'b0;
            vlmax_r <= 8'd0;
            e_cnt <= 3'd0; out_buf <= 64'b0;
            beat_base_r <= 8'd0; beat_act_r <= 8'd0;
            beat_vd_reg_r <= 5'd0; beat_vd_beat_r <= 2'd0;
            beat_last_r <= 1'b0; idx_val_r <= 7'd0;
            mask_buf <= 128'b0;
            cb_src_buf <= 64'b0; cb_out_buf <= 64'b0;
            cb_old_buf <= 64'b0; cb_wr_data_r <= 64'b0;
            cb_src_beat <= 4'd0; cb_out_beat <= 4'd0;
            cb_sub <= 4'd0; cb_out_sub <= 4'd0; cb_wr_map_r <= 6'd0;
        end else if (flush) begin
            state <= EW_IDLE;
            e_cnt <= 3'd0;
            cb_src_beat <= 4'd0; cb_out_beat <= 4'd0;
            cb_sub <= 4'd0; cb_out_sub <= 4'd0;
            cb_out_buf <= 64'b0;
        end else if (state == EW_IDLE) begin
            if (start) begin
                op_r <= op;
                sew_r <= sew;
                vlmul_r <= vlmul;
                vd_emul_r <= vd_emul;
                vs2_eew_r <= vs2_eew;
                vs2_emul_r <= vs2_emul;
                vs1_eew_r <= vs1_eew;
                vs1_emul_r <= vs1_emul;
                vl_r <= vl;
                vstart_r <= vstart;
                vd_r <= vd;
                vs2_r <= vs2;
                vs1_r <= vs1;
                scalar_en_r <= scalar_en;
                scalar_r <= scalar;
                vlmax_r <= vlmax_of(sew, vlmul);
                e_cnt <= 3'd0;
                out_buf <= 64'b0;
                idx_val_r <= 7'd0;
                if (op == OP_VCOMPRESS) begin
                    cb_src_beat <= 4'd0;
                    cb_out_beat <= 4'd0;
                    cb_sub <= 4'd0;
                    cb_out_sub <= 4'd0;
                    cb_out_buf <= 64'b0;
                    mask_buf <= 128'b0;
                    cb_wr_data_r <= 64'b0;
                    cb_wr_map_r <= 6'd0;
                    if (vl == 8'd0)
                        state <= EW_DONE;
                    else
                        state <= EW_C_RDM0;
                end else if ((vl == 8'd0) || ({1'b0, vstart} >= vl)) begin
                    state <= EW_DONE;
                end else begin
                    state <= EW_BEAT_OLD;
                end
            end
        end else begin
            case (state)
            EW_BEAT_OLD: begin
                if (beat_vld) begin
                    beat_base_r <= elem_base;
                    beat_act_r <= active_mask;
                    beat_vd_reg_r <= bs_vd_reg;
                    beat_vd_beat_r <= bs_vd_beat;
                    beat_last_r <= last_beat;
                    out_buf <= rd_data;
                    e_cnt <= 3'd0;
                    state <= EW_ELEM;
                end
            end
            EW_ELEM: begin
                if (!cur_act_w) begin
                    if (e_cnt == last_sub_w)
                        state <= EW_WRITE;
                    else begin
                        e_cnt <= e_cnt + 3'd1;
                        state <= EW_ELEM;
                    end
                end else begin
                    case (op_r)
                    OP_VRGATHER: begin
                        if (!scalar_en_r) begin
                            idx_val_r <= idx_elem_w[6:0];
                            state <= EW_GIDX;
                        end else if (gather_scalar_oor_w) begin
                            out_buf <= put_elem(out_buf, sew_r, e_cnt, 64'd0);
                            if (e_cnt == last_sub_w)
                                state <= EW_WRITE;
                            else begin
                                e_cnt <= e_cnt + 3'd1;
                                state <= EW_ELEM;
                            end
                        end else begin
                            out_buf <= put_elem(out_buf, sew_r, e_cnt,
                                                get_elem(rd_data, vs2_eew_r,
                                                         src_map_c[2:0]));
                            if (e_cnt == last_sub_w)
                                state <= EW_WRITE;
                            else begin
                                e_cnt <= e_cnt + 3'd1;
                                state <= EW_ELEM;
                            end
                        end
                    end
                    OP_VSLIDEUP: begin
                        if (slideup_skip_w) begin
                            if (e_cnt == last_sub_w)
                                state <= EW_WRITE;
                            else begin
                                e_cnt <= e_cnt + 3'd1;
                                state <= EW_ELEM;
                            end
                        end else begin
                            out_buf <= put_elem(out_buf, sew_r, e_cnt,
                                                get_elem(rd_data, vs2_eew_r,
                                                         src_map_c[2:0]));
                            if (e_cnt == last_sub_w)
                                state <= EW_WRITE;
                            else begin
                                e_cnt <= e_cnt + 3'd1;
                                state <= EW_ELEM;
                            end
                        end
                    end
                    OP_VSLIDEDOWN: begin
                        if (slidedown_oor_w) begin
                            out_buf <= put_elem(out_buf, sew_r, e_cnt, 64'd0);
                        end else begin
                            out_buf <= put_elem(out_buf, sew_r, e_cnt,
                                                get_elem(rd_data, vs2_eew_r,
                                                         src_map_c[2:0]));
                        end
                        if (e_cnt == last_sub_w)
                            state <= EW_WRITE;
                        else begin
                            e_cnt <= e_cnt + 3'd1;
                            state <= EW_ELEM;
                        end
                    end
                    OP_VSLIDE1UP: begin
                        if (slide1up_scalar_w)
                            out_buf <= put_elem(out_buf, sew_r, e_cnt,
                                                scalar_elem_w);
                        else
                            out_buf <= put_elem(out_buf, sew_r, e_cnt,
                                                get_elem(rd_data, vs2_eew_r,
                                                         src_map_c[2:0]));
                        if (e_cnt == last_sub_w)
                            state <= EW_WRITE;
                        else begin
                            e_cnt <= e_cnt + 3'd1;
                            state <= EW_ELEM;
                        end
                    end
                    OP_VSLIDE1DOWN: begin
                        if (slide1down_scalar_w)
                            out_buf <= put_elem(out_buf, sew_r, e_cnt,
                                                scalar_elem_w);
                        else
                            out_buf <= put_elem(out_buf, sew_r, e_cnt,
                                                get_elem(rd_data, vs2_eew_r,
                                                         src_map_c[2:0]));
                        if (e_cnt == last_sub_w)
                            state <= EW_WRITE;
                        else begin
                            e_cnt <= e_cnt + 3'd1;
                            state <= EW_ELEM;
                        end
                    end
                    OP_VFSLIDE1UP: begin
                        if (slide1up_scalar_w)
                            out_buf <= put_elem(out_buf, sew_r, e_cnt,
                                                scalar_elem_w);
                        else
                            out_buf <= put_elem(out_buf, sew_r, e_cnt,
                                                get_elem(rd_data, vs2_eew_r,
                                                         src_map_c[2:0]));
                        if (e_cnt == last_sub_w)
                            state <= EW_WRITE;
                        else begin
                            e_cnt <= e_cnt + 3'd1;
                            state <= EW_ELEM;
                        end
                    end
                    OP_VFSLIDE1DN: begin
                        if (slide1down_scalar_w)
                            out_buf <= put_elem(out_buf, sew_r, e_cnt,
                                                scalar_elem_w);
                        else
                            out_buf <= put_elem(out_buf, sew_r, e_cnt,
                                                get_elem(rd_data, vs2_eew_r,
                                                         src_map_c[2:0]));
                        if (e_cnt == last_sub_w)
                            state <= EW_WRITE;
                        else begin
                            e_cnt <= e_cnt + 3'd1;
                            state <= EW_ELEM;
                        end
                    end
                    default: state <= EW_DONE;
                    endcase
                end
            end
            EW_GIDX: begin
                if (idx_oor_w)
                    out_buf <= put_elem(out_buf, sew_r, e_cnt, 64'd0);
                else
                    out_buf <= put_elem(out_buf, sew_r, e_cnt,
                                        get_elem(rd_data, vs2_eew_r,
                                                 src_map_c[2:0]));
                if (e_cnt == last_sub_w)
                    state <= EW_WRITE;
                else begin
                    e_cnt <= e_cnt + 3'd1;
                    state <= EW_ELEM;
                end
            end
            EW_WRITE: begin
                if (beat_last_r)
                    state <= EW_DONE;
                else
                    state <= EW_BEAT_OLD;
            end
            EW_DONE: begin
                state <= EW_IDLE;
            end
            EW_C_RDM0: begin
                mask_buf[63:0] <= rd_data;
                state <= EW_C_RDM1;
            end
            EW_C_RDM1: begin
                mask_buf[127:64] <= rd_data;
                state <= EW_C_RDSRC;
            end
            EW_C_RDSRC: begin
                cb_src_buf <= rd_data;
                cb_sub <= 4'd0;
                state <= EW_C_SCAN;
            end
            EW_C_SCAN: begin
                if (cb_sub >= epb_w) begin
                    if (cb_next_base_w < vl_r) begin
                        cb_src_beat <= cb_src_beat + 4'd1;
                        state <= EW_C_RDSRC;
                    end else begin
                        state <= EW_C_FIN;
                    end
                end else if (cb_cur_idx_w >= vl_r) begin
                    state <= EW_C_FIN;
                end else if (cb_mask_bit_w) begin
                    if (cb_out_sub == (epb_w - 4'd1)) begin
                        cb_wr_map_r <= beat_map(vd_r, vd_emul_r, cb_out_beat);
                        cb_wr_data_r <= cb_out_next_w;
                        cb_out_beat <= cb_out_beat + 4'd1;
                        cb_out_sub <= 4'd0;
                        cb_out_buf <= 64'b0;
                        cb_sub <= cb_sub + 4'd1;
                        state <= EW_C_WRITE;
                    end else begin
                        cb_out_buf <= cb_out_next_w;
                        cb_out_sub <= cb_out_sub + 4'd1;
                        cb_sub <= cb_sub + 4'd1;
                    end
                end else begin
                    cb_sub <= cb_sub + 4'd1;
                end
            end
            EW_C_WRITE: begin
                state <= EW_C_SCAN;
            end
            EW_C_FIN: begin
                if (cb_out_sub == 4'd0)
                    state <= EW_DONE;
                else
                    state <= EW_C_FIN_OLD;
            end
            EW_C_FIN_OLD: begin
                cb_old_buf <= rd_data;
                state <= EW_C_FIN_WR;
            end
            EW_C_FIN_WR: begin
                state <= EW_DONE;
            end
            default: state <= EW_IDLE;
            endcase
        end
    end

    // vstart is used at start to detect the no-body no-op; keep it visible
    // to lint if future variants need it.
    wire unused_walker = &{1'b0, vstart_r};
endmodule
