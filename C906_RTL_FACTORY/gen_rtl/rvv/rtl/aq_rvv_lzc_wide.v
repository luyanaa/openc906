//======================================================================
// aq_rvv_lzc_wide.v -- P2v-3b wide leading zero/one count
//
// Parameterized width for the dedicated FP FMA normalization path
// (FP32: 72 bits, FP64: 162 bits) and for wide significand products.
// mode=0 counts leading zeros, mode=1 counts leading ones.  A full
// all-target input returns W.
//======================================================================
module aq_rvv_lzc_wide #(
    parameter W  = 162,
    parameter CW = 8
)(
    input  [W-1:0] x,
    input          mode,
    output reg [CW-1:0] count
);
    integer i;
    reg found;
    always @(*) begin
        count = {CW{1'b0}};
        found = 1'b0;
        for (i = W-1; i >= 0; i = i - 1)
            if (!found) begin
                if (x[i] == mode) count = count + {{(CW-1){1'b0}},1'b1};
                else found = 1'b1;
            end
    end
endmodule
