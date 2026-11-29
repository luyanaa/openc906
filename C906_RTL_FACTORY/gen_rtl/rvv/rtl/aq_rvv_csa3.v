//======================================================================
// aq_rvv_csa3.v -- 64-bit 3:2 carry-save compressor
//   sum = a ^ b ^ c
//   carry = majority(a,b,c)
//======================================================================
module aq_rvv_csa3(
    input  [63:0] a,
    input  [63:0] b,
    input  [63:0] c,
    output [63:0] sum,
    output [63:0] carry
);
    assign sum   = a ^ b ^ c;
    assign carry = (a & b) | (a & c) | (b & c);
endmodule
