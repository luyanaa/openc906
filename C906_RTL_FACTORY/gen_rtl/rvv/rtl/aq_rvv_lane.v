//======================================================================
// aq_rvv_lane.v -- one 64-bit RVV integer lane
//
// R1: all element add/sub/compare/min/max arithmetic goes through the
// shared partitionable aq_rvv_adder64.  The lane also carries the R1
// control envelope:
//   src*_vld : per-byte source validity
//   byte_en  : per-byte output enable
//   vxrm     : fixed-point rounding mode
//   round_en : apply rounding before right shift
// and exposes per-element carry/overflow/saturation flags.
//
// Inactive/invalid bytes preserve src2 (the architectural merge value).
// The lane remains combinational.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_lane(
    input  [2:0]  sew,          // 0=e8, 1=e16, 2=e32, 3=e64
    input  [4:0]  op,
    input  [63:0] src0,
    input  [63:0] src1,
    input  [63:0] src2,         // vd: merge/accumulator input
    input  [63:0] slide_src,    // neighbor element for slide1up/down
    input  [7:0]  mask,         // one active bit per element
    input  [7:0]  src0_vld,
    input  [7:0]  src1_vld,
    input  [7:0]  src2_vld,
    input  [7:0]  byte_en,
    input  [1:0]  vxrm,
    input         round_en,
    output reg [63:0] result,
    output reg [7:0]  cmp_mask,
    output reg [7:0]  carry,
    output reg [7:0]  ovf,
    output reg [7:0]  sat_v,
    output reg        sat
);
    integer e, b, k;
    reg [63:0] round_inc;
    reg [6:0]  shamt;
    reg [63:0] elem_inc;
    reg        elem_g;
    reg        elem_s;
    reg        elem_q0;
    reg        lt_e;

    wire [63:0] shift_result;
    wire [63:0] shift_src;
    wire [63:0] round_result;
    wire [63:0] add_sum;
    wire [7:0]  add_cout;
    wire [7:0]  elem_lsb = (sew == 3'd0) ? 8'hff :
                           (sew == 3'd1) ? 8'h0f :
                           (sew == 3'd2) ? 8'h03 : 8'h01;
    wire        is_sub  = (op == `RVV_ALU_SUB);
    wire        is_cmp  = (op == `RVV_ALU_SLT)  || (op == `RVV_ALU_SLTU) ||
                          (op == `RVV_ALU_MIN)  || (op == `RVV_ALU_MAX)  ||
                          (op == `RVV_ALU_MINU) || (op == `RVV_ALU_MAXU);
    wire        add_sub = is_sub || is_cmp;
    wire [7:0]  add_seed = add_sub ? elem_lsb : 8'b0;

    // Main arithmetic/compare adder.
    aq_rvv_adder64 u_add(
        .a(src0), .b(src1), .sew(sew), .sub(add_sub), .seed(add_seed),
        .sum(add_sum), .elem_cout(add_cout), .slice_cout());

    //------------------------------------------------------------------
    // Rounding increment (RVV 1.0, applied AFTER the shift)
    //
    //   Q = X >> d        G = X[d-1]        S = |X[d-2:0]
    //   RNU: G            RNE: G & (S | Q[0])
    //   RDN: 0            ROD: ~Q[0] & (G | S)
    //
    // The previous implementation added a half-value bias to X inside the
    // element width before shifting.  That lost the element carry-out, so
    // u8 255>>1 RNU produced 0 instead of 128 and i8 127>>1 RNU produced -64
    // instead of 64, and no fixed pre-add can express ROD at all.
    //------------------------------------------------------------------
    always @(*) begin
        round_inc = 64'b0;
        elem_inc  = 64'b0;
        elem_g    = 1'b0;
        elem_s    = 1'b0;
        elem_q0   = 1'b0;
        if (round_en && ((op == `RVV_ALU_SRL) || (op == `RVV_ALU_SRA))) begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) begin
                shamt   = src1[e*8 +: 8] & 8'h7;
                elem_g  = 1'b0;
                elem_s  = 1'b0;
                elem_q0 = shift_result[e*8];
                if (shamt != 0) begin
                    elem_g = src0[e*8 + shamt - 1];
                    for (k = 0; k < 7; k = k + 1)
                        if (k < shamt - 1) elem_s = elem_s | src0[e*8 + k];
                end
                case (vxrm)
                2'b00: elem_inc = {63'b0, elem_g};
                2'b01: elem_inc = {63'b0, elem_g & (elem_s | elem_q0)};
                2'b10: elem_inc = 64'b0;
                2'b11: elem_inc = {63'b0, (~elem_q0) & (elem_g | elem_s)};
                endcase
                round_inc[e*8 +: 8] = elem_inc[7:0];
            end
            3'd1: for (e = 0; e < 4; e = e + 1) begin
                shamt   = src1[e*16 +: 16] & 16'hf;
                elem_g  = 1'b0;
                elem_s  = 1'b0;
                elem_q0 = shift_result[e*16];
                if (shamt != 0) begin
                    elem_g = src0[e*16 + shamt - 1];
                    for (k = 0; k < 15; k = k + 1)
                        if (k < shamt - 1) elem_s = elem_s | src0[e*16 + k];
                end
                case (vxrm)
                2'b00: elem_inc = {63'b0, elem_g};
                2'b01: elem_inc = {63'b0, elem_g & (elem_s | elem_q0)};
                2'b10: elem_inc = 64'b0;
                2'b11: elem_inc = {63'b0, (~elem_q0) & (elem_g | elem_s)};
                endcase
                round_inc[e*16 +: 16] = elem_inc[15:0];
            end
            3'd2: for (e = 0; e < 2; e = e + 1) begin
                shamt   = src1[e*32 +: 32] & 32'h1f;
                elem_g  = 1'b0;
                elem_s  = 1'b0;
                elem_q0 = shift_result[e*32];
                if (shamt != 0) begin
                    elem_g = src0[e*32 + shamt - 1];
                    for (k = 0; k < 31; k = k + 1)
                        if (k < shamt - 1) elem_s = elem_s | src0[e*32 + k];
                end
                case (vxrm)
                2'b00: elem_inc = {63'b0, elem_g};
                2'b01: elem_inc = {63'b0, elem_g & (elem_s | elem_q0)};
                2'b10: elem_inc = 64'b0;
                2'b11: elem_inc = {63'b0, (~elem_q0) & (elem_g | elem_s)};
                endcase
                round_inc[e*32 +: 32] = elem_inc[31:0];
            end
            default: begin
                shamt   = src1[5:0] & 6'h3f;
                elem_g  = 1'b0;
                elem_s  = 1'b0;
                elem_q0 = shift_result[0];
                if (shamt != 0) begin
                    elem_g = src0[shamt - 1];
                    for (k = 0; k < 63; k = k + 1)
                        if (k < shamt - 1) elem_s = elem_s | src0[k];
                end
                case (vxrm)
                2'b00: elem_inc = {63'b0, elem_g};
                2'b01: elem_inc = {63'b0, elem_g & (elem_s | elem_q0)};
                2'b10: elem_inc = 64'b0;
                2'b11: elem_inc = {63'b0, (~elem_q0) & (elem_g | elem_s)};
                endcase
                round_inc = elem_inc;
            end
            endcase
        end
    end

    // The shifter always sees the raw source: rounding is a post-shift add.
    assign shift_src = src0;

    // The rounded result is Q + increment.  elem_cout is deliberately left
    // open: it becomes the saturation / vxsat source once the fixed-point
    // shifting forms (vssrl/vssra/vnclip) are mapped.
    aq_rvv_adder64 u_round(
        .a(shift_result), .b(round_inc), .sew(sew), .sub(1'b0), .seed(8'b0),
        .sum(round_result), .elem_cout(), .slice_cout());

    aq_rvv_shifter u_shifter (
        .sew      (sew),
        .op       (op),
        .src      (shift_src),
        .src1     (src1),
        .slide_src(slide_src),
        .result   (shift_result)
    );

    always @(*) begin
        result   = 64'b0;
        cmp_mask = 8'b0;
        carry    = 8'b0;
        ovf      = 8'b0;
        sat_v    = 8'b0;
        sat      = 1'b0;

        case (op)
        //--------------------------------------------------------------
        // add / subtract: one partitionable adder, no inter-element carry
        //--------------------------------------------------------------
        `RVV_ALU_ADD: begin
            result = add_sum;
        end
        `RVV_ALU_SUB: begin
            result = add_sum;
        end
        //--------------------------------------------------------------
        // bitwise
        //--------------------------------------------------------------
        `RVV_ALU_AND: result = src0 & src1;
        `RVV_ALU_OR:  result = src0 | src1;
        `RVV_ALU_XOR: result = src0 ^ src1;
        //--------------------------------------------------------------
        // shifts: the amount is the low bits of each element
        //--------------------------------------------------------------
        // Rounding only applies to the right shifts; the increment is a
        // post-shift add, so the rounded value comes from u_round.
        `RVV_ALU_SRL, `RVV_ALU_SRA:
            result = round_en ? round_result : shift_result;
        `RVV_ALU_SLL, `RVV_ALU_ROL, `RVV_ALU_ROR,
        `RVV_ALU_BSLL, `RVV_ALU_BSRL,
        `RVV_ALU_SLIDE1UP, `RVV_ALU_SLIDE1DOWN:
            result = shift_result;
        //--------------------------------------------------------------
        // compares: use the subtractor's carry/sign
        //--------------------------------------------------------------
        `RVV_ALU_SLT: begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1)
                cmp_mask[e] = (src0[e*8+7] ^ src1[e*8+7]) ? src0[e*8+7]
                                                           : add_sum[e*8+7];
            3'd1: for (e = 0; e < 4; e = e + 1)
                cmp_mask[e] = (src0[e*16+15] ^ src1[e*16+15]) ? src0[e*16+15]
                                                               : add_sum[e*16+15];
            3'd2: for (e = 0; e < 2; e = e + 1)
                cmp_mask[e] = (src0[e*32+31] ^ src1[e*32+31]) ? src0[e*32+31]
                                                               : add_sum[e*32+31];
            default:
                cmp_mask[0] = (src0[63] ^ src1[63]) ? src0[63] : add_sum[63];
            endcase
        end
        `RVV_ALU_SLTU: begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) cmp_mask[e] = ~add_cout[e];
            3'd1: for (e = 0; e < 4; e = e + 1) cmp_mask[e] = ~add_cout[e];
            3'd2: for (e = 0; e < 2; e = e + 1) cmp_mask[e] = ~add_cout[e];
            default: cmp_mask[0] = ~add_cout[0];
            endcase
        end
        //--------------------------------------------------------------
        // min / max, selected by the same subtractor comparison
        //--------------------------------------------------------------
        `RVV_ALU_MIN, `RVV_ALU_MAX, `RVV_ALU_MINU, `RVV_ALU_MAXU: begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) begin
                if ((op == `RVV_ALU_MIN) || (op == `RVV_ALU_MAX))
                    lt_e = (src0[e*8+7] ^ src1[e*8+7]) ? src0[e*8+7]
                                                       : add_sum[e*8+7];
                else
                    lt_e = ~add_cout[e];
                result[e*8 +: 8] = (lt_e == ((op == `RVV_ALU_MIN) ||
                                             (op == `RVV_ALU_MINU)))
                                    ? src0[e*8 +: 8] : src1[e*8 +: 8];
            end
            3'd1: for (e = 0; e < 4; e = e + 1) begin
                if ((op == `RVV_ALU_MIN) || (op == `RVV_ALU_MAX))
                    lt_e = (src0[e*16+15] ^ src1[e*16+15]) ? src0[e*16+15]
                                                           : add_sum[e*16+15];
                else
                    lt_e = ~add_cout[e];
                result[e*16 +: 16] = (lt_e == ((op == `RVV_ALU_MIN) ||
                                               (op == `RVV_ALU_MINU)))
                                      ? src0[e*16 +: 16] : src1[e*16 +: 16];
            end
            3'd2: for (e = 0; e < 2; e = e + 1) begin
                if ((op == `RVV_ALU_MIN) || (op == `RVV_ALU_MAX))
                    lt_e = (src0[e*32+31] ^ src1[e*32+31]) ? src0[e*32+31]
                                                           : add_sum[e*32+31];
                else
                    lt_e = ~add_cout[e];
                result[e*32 +: 32] = (lt_e == ((op == `RVV_ALU_MIN) ||
                                               (op == `RVV_ALU_MINU)))
                                      ? src0[e*32 +: 32] : src1[e*32 +: 32];
            end
            default: begin
                lt_e = (src0[63] ^ src1[63]) ? src0[63] : add_sum[63];
                if ((op == `RVV_ALU_MINU) || (op == `RVV_ALU_MAXU))
                    lt_e = ~add_cout[0];
                result = (lt_e == ((op == `RVV_ALU_MIN) ||
                                   (op == `RVV_ALU_MINU)))
                         ? src0 : src1;
            end
            endcase
        end
        //--------------------------------------------------------------
        // merge / move
        //--------------------------------------------------------------
        `RVV_ALU_MERGE: begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1)
                result[e*8 +: 8] = mask[e] ? src1[e*8 +: 8] : src2[e*8 +: 8];
            3'd1: for (e = 0; e < 4; e = e + 1)
                result[e*16 +: 16] = mask[e] ? src1[e*16 +: 16] : src2[e*16 +: 16];
            3'd2: for (e = 0; e < 2; e = e + 1)
                result[e*32 +: 32] = mask[e] ? src1[e*32 +: 32] : src2[e*32 +: 32];
            default:
                result = mask[0] ? src1 : src2;
            endcase
        end
        `RVV_ALU_MV: result = src1;
        default: begin
            result   = 64'b0;
            cmp_mask = 8'b0;
        end
        endcase

        //------------------------------------------------------------------
        // carry/overflow flags for add/sub
        //------------------------------------------------------------------
        if ((op == `RVV_ALU_ADD) || (op == `RVV_ALU_SUB)) begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) begin
                carry[e] = add_cout[e];
                ovf[e]   = (op == `RVV_ALU_ADD)
                           ? ((src0[e*8+7] == src1[e*8+7]) &&
                              (add_sum[e*8+7] != src0[e*8+7]))
                           : ((src0[e*8+7] != src1[e*8+7]) &&
                              (add_sum[e*8+7] != src0[e*8+7]));
            end
            3'd1: for (e = 0; e < 4; e = e + 1) begin
                carry[e] = add_cout[e];
                ovf[e]   = (op == `RVV_ALU_ADD)
                           ? ((src0[e*16+15] == src1[e*16+15]) &&
                              (add_sum[e*16+15] != src0[e*16+15]))
                           : ((src0[e*16+15] != src1[e*16+15]) &&
                              (add_sum[e*16+15] != src0[e*16+15]));
            end
            3'd2: for (e = 0; e < 2; e = e + 1) begin
                carry[e] = add_cout[e];
                ovf[e]   = (op == `RVV_ALU_ADD)
                           ? ((src0[e*32+31] == src1[e*32+31]) &&
                              (add_sum[e*32+31] != src0[e*32+31]))
                           : ((src0[e*32+31] != src1[e*32+31]) &&
                              (add_sum[e*32+31] != src0[e*32+31]));
            end
            default: begin
                carry[0] = add_cout[0];
                ovf[0]   = (op == `RVV_ALU_ADD)
                           ? ((src0[63] == src1[63]) && (add_sum[63] != src0[63]))
                           : ((src0[63] != src1[63]) && (add_sum[63] != src0[63]));
            end
            endcase
        end

        //------------------------------------------------------------------
        // source validity / byte enable envelope.  Bytes that are not
        // enabled preserve the architectural merge value.
        //------------------------------------------------------------------
        for (b = 0; b < 8; b = b + 1) begin
            if (!(byte_en[b] && src0_vld[b] && src1_vld[b] && src2_vld[b]))
                result[b*8 +: 8] = src2[b*8 +: 8];
        end
        sat = |sat_v;
    end

endmodule
