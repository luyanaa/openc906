//======================================================================
// aq_rvv_norm_wide.v -- P2v-3b wide significand normalize to GRS
//
// Normalizes a wide FMA product/accumulate result by left-shifting the
// leading zero/one to the top, then slices a P+1-bit significand and the
// guard/round/sticky bits after it.  The P2v-2 rounding incrementer can
// consume the GRS outputs directly.  W is the dedicated wide internal
// width; P is the target precision (24 for FP32, 53 for FP64).
//======================================================================
module aq_rvv_norm_wide #(
    parameter W   = 162,
    parameter P   = 53,
    parameter CW  = 8,
    parameter SHW = 8
)(
    input  [W-1:0]   sig,
    input            mode,       // 0=leading zeros, 1=leading ones
    output [P:0]     sig_norm,
    output           guard,
    output           round_bit,
    output           sticky,
    output           zero,
    output [CW-1:0]  exp_adj
);
    wire [CW-1:0] lzc;
    aq_rvv_lzc_wide #(.W(W), .CW(CW)) u_lzc(
        .x(sig), .mode(mode), .count(lzc));

    wire [W-1:0] aligned;
    wire         align_sticky;
    aq_rvv_align_wide #(.W(W), .SHW(SHW)) u_align(
        .x(sig), .shift(lzc[SHW-1:0]), .dir(1'b1),
        .aligned(aligned), .sticky(align_sticky));

    assign sig_norm  = aligned[W-1 -: P+1];
    assign guard     = aligned[W-P-2];
    assign round_bit = aligned[W-P-3];
    assign sticky    = |aligned[W-P-4:0];
    assign zero      = (lzc == W);
    assign exp_adj   = lzc;
endmodule
