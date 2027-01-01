//======================================================================
// aq_rvv_lzc_wide.v -- P2v-3b wide leading zero/one count
//
// Parameterized width for the dedicated FP FMA normalization path
// (FP32: 72 bits, FP64: 162 bits) and for wide significand products.
// mode=0 counts leading zeros, mode=1 counts leading ones.  A full
// all-target input returns W.
//
// 2e37: tree-structured implementation.  The original serial scan
// (per-bit conditional increment) synthesized to a linear-depth chain:
// 134 LUT4s deep for W=162 under the ABC-LUT4 proxy, which dominated
// the FMA column's post-adder normalization and thereby the writeback
// critical path.  This version pads to 2^CW with zeros at the low end
// and binary-searches the first non-target position: each of the CW
// levels OR-reduces the upper half of the remaining window and keeps
// or shifts the window, for roughly 2*CW LUT levels of depth (16
// measured for W=162).  Bit-exact equivalence with the serial
// formulation is proven by yosys SAT (miter, no counterexample) and by
// randomized plus exhaustive single-hit-position simulation across all
// instantiated (W, CW) shapes and both modes.
//======================================================================
module aq_rvv_lzc_wide #(
    parameter W  = 162,
    parameter CW = 8
)(
    input  [W-1:0] x,
    input          mode,
    output [CW-1:0] count
);
    // non-target positions are 1s in y; the count is the number of
    // leading zeros of y scanning from the MSB, or W if y is all zeros.
    wire [W-1:0] y = x ^ {W{mode}};

    localparam integer WP = (1 << CW);
    // zero-pad at the low end.  Hits never occur in the padding (it is
    // zeros, i.e. all-target), so real counts are unaffected; the
    // all-target case yields all-miss and is overridden below.
    wire [WP-1:0] yp = {y, {(WP-W){1'b0}}};

    wire [WP-1:0] stage [0:CW];
    wire [CW-1:0] cntbits;
    assign stage[0] = yp;

    genvar gl;
    generate
    for (gl = 0; gl < CW; gl = gl + 1) begin : g_lvl
        // The active window occupies the top WP>>gl bits of stage[gl];
        // its upper half is HALF bits wide.  A hit there keeps the
        // window in place (already top-justified); a miss means the
        // first hit, if any, is in the lower half, which shifts up for
        // the next level while the count bit for this position is set.
        localparam integer HALF = WP >> (gl+1);
        wire hit_upper = |stage[gl][WP-1 -: HALF];
        assign cntbits[CW-1-gl] = ~hit_upper;
        assign stage[gl+1] = hit_upper ? stage[gl] :
                             {stage[gl][WP-1-HALF:0], {HALF{1'b0}}};
    end
    endgenerate

    // binary search of an all-zero input produces all-miss; the
    // architectural count for an all-target input is exactly W.
    localparam [CW-1:0] WCNT = W[CW-1:0];
    assign count = (|y) ? cntbits : WCNT;
endmodule
