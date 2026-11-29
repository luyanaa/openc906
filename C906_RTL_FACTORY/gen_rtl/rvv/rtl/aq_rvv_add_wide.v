//======================================================================
// aq_rvv_add_wide.v -- P2v-3b wide add/sub for FMA accumulation
//
// Dedicated 162-bit-class accumulator adder, intentionally separate from
// the 64-bit integer segmented adder.  carry is the add carry-out, or for
// sub the no-borrow indicator (1 means a >= b); the low W sum is always
// modulo 2^W.
//======================================================================
module aq_rvv_add_wide #(
    parameter W = 162
)(
    input  [W-1:0] a,
    input  [W-1:0] b,
    input          sub,
    output [W-1:0] sum,
    output         carry
);
    wire [W:0] op_b = sub ? {{1'b0, b} ^ {1'b0, {W{1'b1}}}} : {1'b0, b};
    wire [W:0] res  = {1'b0, a} + op_b + {{W{1'b0}}, sub};
    assign sum   = res[W-1:0];
    assign carry = res[W];
endmodule
