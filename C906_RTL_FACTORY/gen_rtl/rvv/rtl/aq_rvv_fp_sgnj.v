//======================================================================
// aq_rvv_fp_sgnj.v -- vector FP sign injection / sign conversion
//
// op: 0 = vfsgnj (b sign), 1 = vfsgnjn (~b sign), 2 = vfsgnjx (a^b sign)
// All non-sign bits come from a; NaN payloads are preserved (no flags).
//======================================================================
module aq_rvv_fp_sgnj #(
    parameter W = 32
)(
    input  [W-1:0] a_fp,
    input  [W-1:0] b_fp,
    input  [1:0]   op,
    output [W-1:0] result
);
    wire sgn_new = (op == 2'd0) ? b_fp[W-1] :
                   (op == 2'd1) ? ~b_fp[W-1] :
                                  (a_fp[W-1] ^ b_fp[W-1]);
    assign result = {sgn_new, a_fp[W-2:0]};
endmodule
