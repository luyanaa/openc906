//======================================================================
// aq_rvv_mul_tile.v -- 32x32 partitionable multiplier tile (P2e-1)
//
// P2e-1 implements the 1x32 mode only: one 32x32 signed/unsigned
// multiply per tile.  The structure is already the target one:
//
//   Radix-4 Booth encoder (17 groups, 33-bit signed datapath)
//        -> 17 partial products (64-bit truncated)
//        -> sparse 3:2 CSA tree (17 -> 2)
//        -> local 64-bit CPA
//
// product_sum/product_carry are the two final carry-save rows before
// the local CPA.  They are reserved for the future wide/FMA bypass mode
// (global CSA/CPA directly), so the port exists from the first version.
//
// 2x16 and 4x8 segmentation will add Booth/CSA boundary controls; the
// 1x32 datapath and the carry-save interface stay unchanged.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_mul_tile(
    input  [31:0] a,
    input  [31:0] b,
    input         signed_mode,
    output [63:0] product,
    output [63:0] product_sum,
    output [63:0] product_carry
);
    // 33-bit signed operands: unsigned inputs get a leading 0, signed
    // inputs are sign-extended.  A 33x33 signed multiply covers both.
    wire [32:0] b33 = signed_mode ? {b[31], b} : {1'b0, b};

    // Radix-4 Booth: append a zero LSB and one sign bit; 17 groups.
    // b_ext bit 0 is the appended 0, bits 33:1 are B32:0, bit 34 is
    // the sign extension.  Group i is b_ext[2i+2:2i].
    wire [34:0] b_ext = {b33[32], b33[32:0], 1'b0};

    wire [63:0] a64  = signed_mode ? {{32{a[31]}}, a} : {32'b0, a};
    wire [63:0] a2   = a64 << 1;
    wire [63:0] na   = ~a64 + 64'd1;
    wire [63:0] na2  = ~a2  + 64'd1;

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

    wire [17*64-1:0] pp;
    genvar i;
    generate
        for (i = 0; i < 17; i = i + 1) begin : g_pp
            wire [2:0] code = b_ext[2*i+2 -: 3];
            wire [63:0] ppf = booth_pp(code, a64, a2, na, na2);
            assign pp[i*64 +: 64] = ppf << (2*i);
        end
    endgenerate

    // CSA tree: 17 -> 12 -> 8 -> 6 -> 4 -> 3 -> 2
    wire [63:0] s1_0,c1_0,s1_1,c1_1,s1_2,c1_2,s1_3,c1_3,s1_4,c1_4;
    wire [63:0] s2_0,c2_0,s2_1,c2_1,s2_2,c2_2,s2_3,c2_3;
    wire [63:0] s3_0,c3_0,s3_1,c3_1;
    wire [63:0] s4_0,c4_0,s4_1,c4_1;
    wire [63:0] s5_0,c5_0;
    wire [63:0] s6_0,c6_0;

    aq_rvv_csa3 u1_0(.a(pp[0*64 +:64]), .b(pp[1*64 +:64]), .c(pp[2*64 +:64]), .sum(s1_0), .carry(c1_0));
    aq_rvv_csa3 u1_1(.a(pp[3*64 +:64]), .b(pp[4*64 +:64]), .c(pp[5*64 +:64]), .sum(s1_1), .carry(c1_1));
    aq_rvv_csa3 u1_2(.a(pp[6*64 +:64]), .b(pp[7*64 +:64]), .c(pp[8*64 +:64]), .sum(s1_2), .carry(c1_2));
    aq_rvv_csa3 u1_3(.a(pp[9*64 +:64]), .b(pp[10*64 +:64]), .c(pp[11*64 +:64]), .sum(s1_3), .carry(c1_3));
    aq_rvv_csa3 u1_4(.a(pp[12*64 +:64]), .b(pp[13*64 +:64]), .c(pp[14*64 +:64]), .sum(s1_4), .carry(c1_4));

    // Carry rows have weight 2 relative to the next stage, so each
    // intermediate carry is shifted left by one before it is consumed.
    aq_rvv_csa3 u2_0(.a(s1_0), .b(c1_0 << 1), .c(s1_1), .sum(s2_0), .carry(c2_0));
    aq_rvv_csa3 u2_1(.a(c1_1 << 1), .b(s1_2), .c(c1_2 << 1), .sum(s2_1), .carry(c2_1));
    aq_rvv_csa3 u2_2(.a(s1_3), .b(c1_3 << 1), .c(s1_4), .sum(s2_2), .carry(c2_2));
    aq_rvv_csa3 u2_3(.a(c1_4 << 1), .b(pp[15*64 +:64]), .c(pp[16*64 +:64]), .sum(s2_3), .carry(c2_3));

    aq_rvv_csa3 u3_0(.a(s2_0), .b(c2_0 << 1), .c(s2_1), .sum(s3_0), .carry(c3_0));
    aq_rvv_csa3 u3_1(.a(c2_1 << 1), .b(s2_2), .c(c2_2 << 1), .sum(s3_1), .carry(c3_1));

    aq_rvv_csa3 u4_0(.a(s3_0), .b(c3_0 << 1), .c(s3_1), .sum(s4_0), .carry(c4_0));
    aq_rvv_csa3 u4_1(.a(c3_1 << 1), .b(s2_3), .c(c2_3 << 1), .sum(s4_1), .carry(c4_1));

    aq_rvv_csa3 u5_0(.a(s4_0), .b(c4_0 << 1), .c(s4_1), .sum(s5_0), .carry(c5_0));

    aq_rvv_csa3 u6_0(.a(s5_0), .b(c5_0 << 1), .c(c4_1 << 1), .sum(s6_0), .carry(c6_0));

    assign product_sum   = s6_0;
    assign product_carry = c6_0;
    assign product       = s6_0 + (c6_0 << 1);

endmodule
