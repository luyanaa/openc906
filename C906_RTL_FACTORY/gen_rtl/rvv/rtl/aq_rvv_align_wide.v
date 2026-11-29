//======================================================================
// aq_rvv_align_wide.v -- P2v-3b wide significand align/normalize shifter
//
// Dedicated wide path for the FP FMA internal width (not constrained to
// 64/128 bits).  Right shift returns the OR of discarded bits as sticky;
// left shift is normalization.  shift >= W saturates to zero, with sticky
// covering the entire input for a right shift.
//======================================================================
module aq_rvv_align_wide #(
    parameter W   = 162,
    parameter SHW = 8
)(
    input  [W-1:0]   x,
    input  [SHW-1:0] shift,
    input            dir,     // 0=right, 1=left
    output [W-1:0]   aligned,
    output           sticky
);
    reg [W-1:0] mask;
    always @(*) begin
        if (shift == {SHW{1'b0}})
            mask = {W{1'b0}};
        else if (shift >= W)
            mask = {W{1'b1}};
        else
            mask = ({{(W-1){1'b0}},1'b1} << shift) - 1;
    end

    assign aligned = (shift >= W) ? {W{1'b0}} :
                     (dir ? (x << shift) : (x >> shift));
    assign sticky  = dir ? 1'b0 : |(x & mask);
endmodule
