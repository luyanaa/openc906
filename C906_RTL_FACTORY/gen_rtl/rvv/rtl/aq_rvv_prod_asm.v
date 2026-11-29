//======================================================================
// aq_rvv_prod_asm.v -- 64x64 product assembly from four 32x32 partials
//
// Two 32x32 multiplier tiles produce P00/P01/P10/P11.  The partial
// products have a sparse alignment:
//
//   P = P00 + (P01 + P10)<<32 + P11<<64
//
// so the full product does NOT need a generic 128-bit 3-input adder:
//
//   [31:0]   = P00[31:0]                    (bypass)
//   [95:32]  = X + P01 + P10                (64-bit 3:2 CSA + 64-bit CPA)
//   [127:96] = P11[63:32] + C63 + T64 - s01 - s10
//
// X = {P11[31:0], P00[63:32]}.  The high fixup is a 32-bit value with
// 0/1/2 (and the signed cross-term corrections), not a single-bit
// incrementer.  The logical product is 128 bits; the arithmetic is one
// 64-bit CSA, one 64-bit CPA and a small high fixup.
//
// s01/s10 are the effective sign-extension bits of the P01/P10 partial
// products: 0 for unsigned cross terms, 1 for signed cross terms.
//======================================================================
module aq_rvv_prod_asm(
    input  [63:0] p00,
    input  [63:0] p01,
    input  [63:0] p10,
    input  [63:0] p11,
    input         s01,
    input         s10,
    output [127:0] prod
);
    wire [63:0] x = {p11[31:0], p00[63:32]};
    wire [63:0] s = x ^ p01 ^ p10;
    wire [63:0] c = (x & p01) | (p01 & p10) | (x & p10);

    // T = {0,S} + {C[62:0],0}; T[64] is the CPA carry-out.
    wire [64:0] tsum = {1'b0, s} + {1'b0, c[62:0], 1'b0};
    wire [63:0] t    = tsum[63:0];
    wire        t64  = tsum[64];

    // High 32-bit fixup: P11 high + C63 + T64 - s01 - s10.
    wire [33:0] high = {2'b0, p11[63:32]} +
                       {33'b0, c[63]} +
                       {33'b0, t64} -
                       {33'b0, s01} -
                       {33'b0, s10};

    assign prod = {high[31:0], t[63:32], t[31:0], p00[31:0]};
endmodule
