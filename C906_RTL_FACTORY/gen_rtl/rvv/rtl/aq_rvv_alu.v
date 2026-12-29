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
    input  [6:0]              op,
    input  [64*LANES-1:0]     src0,
    input  [64*LANES-1:0]     src1,
    input  [64*LANES-1:0]     src2,
    input  [64*LANES-1:0]     slide_src,
    input  [8*LANES-1:0]      carry_in,
    input  [8*LANES-1:0]      mask,
    input  [8*LANES-1:0]      src0_vld,
    input  [8*LANES-1:0]      src1_vld,
    input  [8*LANES-1:0]      src2_vld,
    input  [8*LANES-1:0]      byte_en,
    input  [1:0]              vxrm,
    input                     round_en,
    output [64*LANES-1:0]     result,
    output [8*LANES-1:0]      cmp_mask,
    output [8*LANES-1:0]      carry,
    output [8*LANES-1:0]      ovf,
    output [8*LANES-1:0]      sat_v,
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
                .carry_in(carry_in[g*8 +: 8]),
                .mask    (mask[g*8  +: 8]),
                .src0_vld(src0_vld[g*8 +: 8]),
                .src1_vld(src1_vld[g*8 +: 8]),
                .src2_vld(src2_vld[g*8 +: 8]),
                .byte_en (byte_en[g*8 +: 8]),
                .vxrm    (vxrm),
                .round_en(round_en),
                .result  (result[g*64 +: 64]),
                .cmp_mask(cmp_mask[g*8 +: 8]),
                .carry   (carry[g*8 +: 8]),
                .ovf     (ovf[g*8 +: 8]),
                .sat_v   (sat_v[g*8 +: 8]),
                .sat     (sat[g])
            );
        end
    endgenerate
endmodule
