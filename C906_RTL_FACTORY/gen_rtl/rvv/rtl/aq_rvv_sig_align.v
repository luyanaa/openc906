//======================================================================
// aq_rvv_sig_align.v -- P2v-2 shared significand alignment
//
// Reuses the P2 segmented shifter as a single 64-bit barrel.  Right
// alignment also returns the OR-reduction of the discarded bits as the
// sticky bit; left alignment is the FP normalization direction.
// Shift >= 64 saturates to zero (right sticky then covers the whole
// significand).  This is the 64-bit significand path; the wider FP64 FMA
// accumulate/alignment path remains dedicated (P2v-3).
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_sig_align(
    input  [63:0] sig,
    input  [6:0]  shift,
    input         dir,      // 0=right align, 1=left normalize
    output [63:0] aligned,
    output        sticky
);
    wire [63:0] shamt = {57'b0, shift};
    wire [63:0] shifted;

    aq_rvv_shifter u_shifter(
        .sew(3'd3),
        .op(dir ? `RVV_ALU_SLL : `RVV_ALU_SRL),
        .src(sig),
        .src1(shamt),
        .slide_src(64'b0),
        .result(shifted)
    );

    reg [63:0] mask;
    always @(*) begin
        if (shift == 7'd0)
            mask = 64'b0;
        else if (shift >= 7'd64)
            mask = 64'hFFFFFFFFFFFFFFFF;
        else
            mask = ~(64'hFFFFFFFFFFFFFFFF << shift);
    end

    assign aligned = (shift >= 7'd64) ? 64'b0 : shifted;
    assign sticky  = dir ? 1'b0 : |(sig & mask);
endmodule
