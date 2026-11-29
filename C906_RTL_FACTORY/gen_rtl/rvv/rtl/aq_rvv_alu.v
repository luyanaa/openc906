//======================================================================
// aq_rvv_alu.v -- LANES x 64-bit RVV integer ALU
//
// LANES=1 is the P0/P1 minimal datapath (DLEN=64).  A future 2x
// throughput build instantiates LANES=2 and widens the VRF read data;
// the lane logic and operation encoding are unchanged.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_alu #(
    parameter LANES = `RVV_LANES
)(
    input  [2:0]              sew,
    input  [4:0]              op,
    input  [64*LANES-1:0]     src0,
    input  [64*LANES-1:0]     src1,
    input  [64*LANES-1:0]     src2,
    input  [64*LANES-1:0]     slide_src,
    input  [8*LANES-1:0]      mask,
    output [64*LANES-1:0]     result,
    output [8*LANES-1:0]      cmp_mask,
    output [LANES-1:0]        sat
);
    genvar g;
    generate
        for (g = 0; g < LANES; g = g + 1) begin : g_lane
            aq_rvv_lane u_lane (
                .sew     (sew),
                .op      (op),
                .src0    (src0[g*64 +: 64]),
                .src1    (src1[g*64 +: 64]),
                .src2    (src2[g*64 +: 64]),
                .slide_src(slide_src[g*64 +: 64]),
                .mask    (mask[g*8  +: 8]),
                .result  (result[g*64 +: 64]),
                .cmp_mask(cmp_mask[g*8 +: 8]),
                .sat     (sat[g])
            );
        end
    endgenerate
endmodule
