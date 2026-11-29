//======================================================================
// aq_rvv_mul_tile.v -- 32x32 partitionable multiplier tile (P2e-2)
//
// One shared 20-row Booth/CSA array serves three modes:
//
//   1x32 : one 32x32 product, 64-bit result
//   2x16 : two independent 16x16 products, packed {p1,p0}
//   4x8  : four independent 8x8 products, packed {p3,p2,p1,p0}
//
// The 1x32 mode uses 17 radix-4 Booth rows.  The packed modes use
// independent narrower Booth encoders and place each product in its own
// field; the common CSA tree has the extra rows and masks the carry out
// of every field so packed products never leak into the next element.
//
// product_sum/product_carry are the final carry-save rows before the
// local CPA (product = sum + (carry << 1)); 1x32/2x16/4x8 all expose
// them for the future global-CSA bypass.
//
// signed_a/signed_b are separate so the 64x64 wrapper can build the
// mixed-sign partial products (A_lo unsigned, A_hi signed).
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_mul_tile(
    input  [31:0] a,
    input  [31:0] b,
    input  [1:0]  mode,       // 0=1x32, 1=2x16, 2=4x8
    input         signed_a,
    input         signed_b,
    output [63:0] product,
    output [63:0] product_sum,
    output [63:0] product_carry
);

    function [63:0] booth_pp;
        input [2:0]  code;
        input [63:0] av, a2v, nav, na2v;
        begin
            case (code)
            3'b000, 3'b111: booth_pp = 64'd0;
            3'b001, 3'b010: booth_pp = av;
            3'b011:         booth_pp = a2v;
            3'b100:         booth_pp = na2v;
            3'b101, 3'b110: booth_pp = nav;
            default:        booth_pp = 64'd0;
            endcase
        end
    endfunction

    //------------------------------------------------------------------
    // 1x32 rows (17)
    //------------------------------------------------------------------
    wire [32:0] b33 = signed_b ? {b[31], b} : {1'b0, b};
    wire [34:0] b_ext32 = {b33[32], b33[32:0], 1'b0};

    wire [63:0] a32  = signed_a ? {{32{a[31]}}, a} : {32'b0, a};
    wire [63:0] a32x2 = a32 << 1;
    wire [63:0] na32 = ~a32 + 64'd1;
    wire [63:0] na32x2 = ~a32x2 + 64'd1;

    wire [20*64-1:0] pp32;
    wire [20*64-1:0] pp16;
    wire [20*64-1:0] pp8;
    wire [20*64-1:0] rows;

    genvar i, s;
    generate
        for (i = 0; i < 17; i = i + 1) begin : g32
            wire [2:0]  code = b_ext32[2*i+2 -: 3];
            wire [63:0] ppf  = booth_pp(code, a32, a32x2, na32, na32x2);
            assign pp32[i*64 +: 64] = ppf << (2*i);
        end
        for (i = 17; i < 20; i = i + 1) begin : g32z
            assign pp32[i*64 +: 64] = 64'b0;
        end

        //--------------------------------------------------------------
        // 2x16 rows (9 per half, 18 total)
        //--------------------------------------------------------------
        for (s = 0; s < 2; s = s + 1) begin : g16s
            wire [15:0] as = a[16*s +: 16];
            wire [15:0] bs = b[16*s +: 16];
            wire [63:0] ae = signed_a ? {{48{as[15]}}, as} : {48'b0, as};
            wire [63:0] ax2 = ae << 1;
            wire [63:0] nae = ~ae + 64'd1;
            wire [63:0] naex2 = ~ax2 + 64'd1;
            wire [16:0] b17 = signed_b ? {bs[15], bs} : {1'b0, bs};
            wire [18:0] be  = {b17[16], b17[16:0], 1'b0};
            for (i = 0; i < 9; i = i + 1) begin : g16i
                wire [2:0]  code = be[2*i+2 -: 3];
                wire [63:0] ppf  = booth_pp(code, ae, ax2, nae, naex2);
                wire [63:0] sh   = ppf << (2*i);
                wire [31:0] low  = sh[31:0];
                assign pp16[(s*9+i)*64 +: 64] = (s == 0) ? {32'b0, low} : {low, 32'b0};
            end
        end
        for (i = 18; i < 20; i = i + 1) begin : g16z
            assign pp16[i*64 +: 64] = 64'b0;
        end

        //--------------------------------------------------------------
        // 4x8 rows (5 per byte, 20 total)
        //--------------------------------------------------------------
        for (s = 0; s < 4; s = s + 1) begin : g8s
            wire [7:0]  as = a[8*s +: 8];
            wire [7:0]  bs = b[8*s +: 8];
            wire [63:0] ae = signed_a ? {{56{as[7]}}, as} : {56'b0, as};
            wire [63:0] ax2 = ae << 1;
            wire [63:0] nae = ~ae + 64'd1;
            wire [63:0] naex2 = ~ax2 + 64'd1;
            wire [8:0]  b9 = signed_b ? {bs[7], bs} : {1'b0, bs};
            wire [10:0] be = {b9[8], b9[8:0], 1'b0};
            for (i = 0; i < 5; i = i + 1) begin : g8i
                wire [2:0]  code = be[2*i+2 -: 3];
                wire [63:0] ppf  = booth_pp(code, ae, ax2, nae, naex2);
                wire [63:0] sh   = ppf << (2*i);
                wire [15:0] low  = sh[15:0];
                assign pp8[(s*5+i)*64 +: 64] =
                    ({48'b0, low} << (16*s));
            end
        end

        for (i = 0; i < 20; i = i + 1) begin : g_row
            assign rows[i*64 +: 64] = (mode == 2'd0) ? pp32[i*64 +: 64] :
                                      (mode == 2'd1) ? pp16[i*64 +: 64] :
                                                       pp8[i*64 +: 64];
        end
    endgenerate

    // Field carry mask: suppress the carry out of each packed element.
    wire [63:0] carry_mask = (mode == 2'd0) ? 64'hFFFFFFFFFFFFFFFF :
                             (mode == 2'd1) ? 64'h7FFFFFFF7FFFFFFF :
                                              64'h7FFF7FFF7FFF7FFF;

    //------------------------------------------------------------------
    // 20-row sparse 3:2 CSA tree (carry rows shifted one bit per level)
    //------------------------------------------------------------------
    wire [63:0] s1_0,s1_1,s1_2,s1_3,s1_4,s1_5;
    wire [63:0] c1r_0,c1r_1,c1r_2,c1r_3,c1r_4,c1r_5;
    wire [63:0] c1_0,c1_1,c1_2,c1_3,c1_4,c1_5;
    wire [63:0] s2_0,s2_1,s2_2,s2_3;
    wire [63:0] c2r_0,c2r_1,c2r_2,c2r_3;
    wire [63:0] c2_0,c2_1,c2_2,c2_3;
    wire [63:0] s3_0,s3_1,s3_2;
    wire [63:0] c3r_0,c3r_1,c3r_2;
    wire [63:0] c3_0,c3_1,c3_2;
    wire [63:0] s4_0,s4_1;
    wire [63:0] c4r_0,c4r_1;
    wire [63:0] c4_0,c4_1;
    wire [63:0] s5_0;
    wire [63:0] c5r_0;
    wire [63:0] c5_0;
    wire [63:0] s6_0;
    wire [63:0] c6r_0;
    wire [63:0] c6_0;
    wire [63:0] s7_0;
    wire [63:0] c7r_0;
    wire [63:0] c7_0;

    assign c1_0 = c1r_0 & carry_mask; assign c1_1 = c1r_1 & carry_mask;
    assign c1_2 = c1r_2 & carry_mask; assign c1_3 = c1r_3 & carry_mask;
    assign c1_4 = c1r_4 & carry_mask; assign c1_5 = c1r_5 & carry_mask;
    assign c2_0 = c2r_0 & carry_mask; assign c2_1 = c2r_1 & carry_mask;
    assign c2_2 = c2r_2 & carry_mask; assign c2_3 = c2r_3 & carry_mask;
    assign c3_0 = c3r_0 & carry_mask; assign c3_1 = c3r_1 & carry_mask;
    assign c3_2 = c3r_2 & carry_mask;
    assign c4_0 = c4r_0 & carry_mask; assign c4_1 = c4r_1 & carry_mask;
    assign c5_0 = c5r_0 & carry_mask;
    assign c6_0 = c6r_0 & carry_mask;
    assign c7_0 = c7r_0 & carry_mask;

    aq_rvv_csa3 u1_0(.a(rows[0*64+:64]),  .b(rows[1*64+:64]),  .c(rows[2*64+:64]),  .sum(s1_0), .carry(c1r_0));
    aq_rvv_csa3 u1_1(.a(rows[3*64+:64]),  .b(rows[4*64+:64]),  .c(rows[5*64+:64]),  .sum(s1_1), .carry(c1r_1));
    aq_rvv_csa3 u1_2(.a(rows[6*64+:64]),  .b(rows[7*64+:64]),  .c(rows[8*64+:64]),  .sum(s1_2), .carry(c1r_2));
    aq_rvv_csa3 u1_3(.a(rows[9*64+:64]),  .b(rows[10*64+:64]), .c(rows[11*64+:64]), .sum(s1_3), .carry(c1r_3));
    aq_rvv_csa3 u1_4(.a(rows[12*64+:64]), .b(rows[13*64+:64]), .c(rows[14*64+:64]), .sum(s1_4), .carry(c1r_4));
    aq_rvv_csa3 u1_5(.a(rows[15*64+:64]), .b(rows[16*64+:64]), .c(rows[17*64+:64]), .sum(s1_5), .carry(c1r_5));

    aq_rvv_csa3 u2_0(.a(s1_0), .b(c1_0 << 1), .c(s1_1), .sum(s2_0), .carry(c2r_0));
    aq_rvv_csa3 u2_1(.a(c1_1 << 1), .b(s1_2), .c(c1_2 << 1), .sum(s2_1), .carry(c2r_1));
    aq_rvv_csa3 u2_2(.a(s1_3), .b(c1_3 << 1), .c(s1_4), .sum(s2_2), .carry(c2r_2));
    aq_rvv_csa3 u2_3(.a(c1_4 << 1), .b(s1_5), .c(c1_5 << 1), .sum(s2_3), .carry(c2r_3));

    aq_rvv_csa3 u3_0(.a(s2_0), .b(c2_0 << 1), .c(s2_1), .sum(s3_0), .carry(c3r_0));
    aq_rvv_csa3 u3_1(.a(c2_1 << 1), .b(s2_2), .c(c2_2 << 1), .sum(s3_1), .carry(c3r_1));
    aq_rvv_csa3 u3_2(.a(s2_3), .b(c2_3 << 1), .c(rows[18*64+:64]), .sum(s3_2), .carry(c3r_2));

    aq_rvv_csa3 u4_0(.a(s3_0), .b(c3_0 << 1), .c(s3_1), .sum(s4_0), .carry(c4r_0));
    aq_rvv_csa3 u4_1(.a(c3_1 << 1), .b(s3_2), .c(c3_2 << 1), .sum(s4_1), .carry(c4r_1));

    aq_rvv_csa3 u5_0(.a(s4_0), .b(c4_0 << 1), .c(s4_1), .sum(s5_0), .carry(c5r_0));

    aq_rvv_csa3 u6_0(.a(s5_0), .b(c5_0 << 1), .c(rows[19*64+:64]), .sum(s6_0), .carry(c6r_0));

    aq_rvv_csa3 u7_0(.a(s6_0), .b(c6_0 << 1), .c(c4_1 << 1), .sum(s7_0), .carry(c7r_0));

    // Per-field CPA: a redundant carry-save representation can produce a
    // carry out of a packed field even when the field product fits; that
    // carry must be discarded at the boundary, not added to the next
    // element.  The 1x32 mode keeps the normal 64-bit CPA.
    wire [31:0] p16_lo = s7_0[31:0]  + (c7_0[31:0]  << 1);
    wire [31:0] p16_hi = s7_0[63:32] + (c7_0[63:32] << 1);
    wire [15:0] p8_0  = s7_0[15:0]  + (c7_0[15:0]  << 1);
    wire [15:0] p8_1  = s7_0[31:16] + (c7_0[31:16] << 1);
    wire [15:0] p8_2  = s7_0[47:32] + (c7_0[47:32] << 1);
    wire [15:0] p8_3  = s7_0[63:48] + (c7_0[63:48] << 1);

    assign product_sum   = s7_0;
    assign product_carry = c7_0;
    assign product       = (mode == 2'd1) ? {p16_hi, p16_lo} :
                           (mode == 2'd2) ? {p8_3, p8_2, p8_1, p8_0} :
                                            (s7_0 + (c7_0 << 1));

endmodule
