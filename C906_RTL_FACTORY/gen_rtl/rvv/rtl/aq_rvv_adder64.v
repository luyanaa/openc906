//======================================================================
// aq_rvv_adder64.v -- partitionable 64-bit prefix adder (P2a)
//
// One 64-bit datapath, one 8-bit slice CLA per byte, and segmented
// carries for SEW = 8/16/32/64.  There are no four independent adders:
// the slice datapath and bit-level prefix are shared; only the small
// group-carry network is mode-selected.
//
// Element LSB seed (carry-in):
//   ADD: 0, SUB: 1, ADC: v0[e], SBC: ~v0[e]
// The 7 internal slice boundaries are controlled by the segmented
// carries; the bit0 seed is always applied.  The group prefix for the
// 64-bit mode is a 3-level Kogge-Stone over the eight slice G/P pairs;
// the 32-bit mode uses two 4-slice prefixes, the 16-bit mode a 2-slice
// chain, and the 8-bit mode the seeds directly.
//
// elem_cout[e] is the carry-out of element e's last slice (the true
// element carry/borrow indicator), so compare/min/max/saturation and
// vmadc/vmsbc reuse it without a second subtractor.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_adder64(
    input  [63:0] a,
    input  [63:0] b,
    input  [2:0]  sew,
    input         sub,      // invert b (two's-complement subtract)
    input  [7:0]  seed,     // one carry-in per element (index 0..7)
    output [63:0] sum,
    output [7:0]  elem_cout,// one carry-out per element
    output [7:0]  slice_cout
);
    wire [63:0] b_op = b ^ {64{sub}};

    wire [7:0] sg, sp;          // slice group generate/propagate
    wire [7:0] sG, sP;          // group prefix over eight slices (e64)
    wire [7:0] c8, c16, c32, c64;
    wire [3:0] g4a, p4a, G4a, P4a;
    wire [3:0] g4b, p4b, G4b, P4b;
    wire [7:0] c_slice;

    // Local 8-bit bit-level prefixes: Gb/Pb are the cumulative G/P
    // inside each slice.
    wire [7:0] Gb0,Pb0,Gb1,Pb1,Gb2,Pb2,Gb3,Pb3;
    wire [7:0] Gb4,Pb4,Gb5,Pb5,Gb6,Pb6,Gb7,Pb7;
    wire       gout0,pout0,gout1,pout1,gout2,pout2,gout3,pout3;
    wire       gout4,pout4,gout5,pout5,gout6,pout6,gout7,pout7;

    wire [7:0] g_sl0 = a[7:0]    & b_op[7:0];
    wire [7:0] p_sl0 = a[7:0]    ^ b_op[7:0];
    wire [7:0] g_sl1 = a[15:8]   & b_op[15:8];
    wire [7:0] p_sl1 = a[15:8]   ^ b_op[15:8];
    wire [7:0] g_sl2 = a[23:16]  & b_op[23:16];
    wire [7:0] p_sl2 = a[23:16]  ^ b_op[23:16];
    wire [7:0] g_sl3 = a[31:24]  & b_op[31:24];
    wire [7:0] p_sl3 = a[31:24]  ^ b_op[31:24];
    wire [7:0] g_sl4 = a[39:32]  & b_op[39:32];
    wire [7:0] p_sl4 = a[39:32]  ^ b_op[39:32];
    wire [7:0] g_sl5 = a[47:40]  & b_op[47:40];
    wire [7:0] p_sl5 = a[47:40]  ^ b_op[47:40];
    wire [7:0] g_sl6 = a[55:48]  & b_op[55:48];
    wire [7:0] p_sl6 = a[55:48]  ^ b_op[55:48];
    wire [7:0] g_sl7 = a[63:56]  & b_op[63:56];
    wire [7:0] p_sl7 = a[63:56]  ^ b_op[63:56];

    aq_rvv_prefix8 u_bit0(.g(g_sl0),.p(p_sl0),.G(Gb0),.P(Pb0),.gout(gout0),.pout(pout0));
    aq_rvv_prefix8 u_bit1(.g(g_sl1),.p(p_sl1),.G(Gb1),.P(Pb1),.gout(gout1),.pout(pout1));
    aq_rvv_prefix8 u_bit2(.g(g_sl2),.p(p_sl2),.G(Gb2),.P(Pb2),.gout(gout2),.pout(pout2));
    aq_rvv_prefix8 u_bit3(.g(g_sl3),.p(p_sl3),.G(Gb3),.P(Pb3),.gout(gout3),.pout(pout3));
    aq_rvv_prefix8 u_bit4(.g(g_sl4),.p(p_sl4),.G(Gb4),.P(Pb4),.gout(gout4),.pout(pout4));
    aq_rvv_prefix8 u_bit5(.g(g_sl5),.p(p_sl5),.G(Gb5),.P(Pb5),.gout(gout5),.pout(pout5));
    aq_rvv_prefix8 u_bit6(.g(g_sl6),.p(p_sl6),.G(Gb6),.P(Pb6),.gout(gout6),.pout(pout6));
    aq_rvv_prefix8 u_bit7(.g(g_sl7),.p(p_sl7),.G(Gb7),.P(Pb7),.gout(gout7),.pout(pout7));

    assign sg[0] = gout0; assign sp[0] = pout0;
    assign sg[1] = gout1; assign sp[1] = pout1;
    assign sg[2] = gout2; assign sp[2] = pout2;
    assign sg[3] = gout3; assign sp[3] = pout3;
    assign sg[4] = gout4; assign sp[4] = pout4;
    assign sg[5] = gout5; assign sp[5] = pout5;
    assign sg[6] = gout6; assign sp[6] = pout6;
    assign sg[7] = gout7; assign sp[7] = pout7;

    // 64-bit mode: one 8-slice 3-level group prefix
    aq_rvv_prefix8 u_grp8(.g(sg),.p(sp),.G(sG),.P(sP),.gout(),.pout());
    assign c64[0] = seed[0];
    assign c64[1] = sG[0] | (sP[0] & seed[0]);
    assign c64[2] = sG[1] | (sP[1] & seed[0]);
    assign c64[3] = sG[2] | (sP[2] & seed[0]);
    assign c64[4] = sG[3] | (sP[3] & seed[0]);
    assign c64[5] = sG[4] | (sP[4] & seed[0]);
    assign c64[6] = sG[5] | (sP[5] & seed[0]);
    assign c64[7] = sG[6] | (sP[6] & seed[0]);

    // 32-bit mode: two 4-slice prefixes
    assign g4a = sg[3:0]; assign p4a = sp[3:0];
    assign g4b = sg[7:4]; assign p4b = sp[7:4];
    aq_rvv_prefix4 u_grp4a(.g(g4a),.p(p4a),.G(G4a),.P(P4a),.gout(),.pout());
    aq_rvv_prefix4 u_grp4b(.g(g4b),.p(p4b),.G(G4b),.P(P4b),.gout(),.pout());
    assign c32[0] = seed[0];
    assign c32[1] = G4a[0] | (P4a[0] & seed[0]);
    assign c32[2] = G4a[1] | (P4a[1] & seed[0]);
    assign c32[3] = G4a[2] | (P4a[2] & seed[0]);
    assign c32[4] = seed[1];
    assign c32[5] = G4b[0] | (P4b[0] & seed[1]);
    assign c32[6] = G4b[1] | (P4b[1] & seed[1]);
    assign c32[7] = G4b[2] | (P4b[2] & seed[1]);

    // 16-bit mode: four 2-slice chains
    assign c16[0] = seed[0];
    assign c16[1] = sg[0] | (sp[0] & seed[0]);
    assign c16[2] = seed[1];
    assign c16[3] = sg[2] | (sp[2] & seed[1]);
    assign c16[4] = seed[2];
    assign c16[5] = sg[4] | (sp[4] & seed[2]);
    assign c16[6] = seed[3];
    assign c16[7] = sg[6] | (sp[6] & seed[3]);

    // 8-bit mode: every element starts at a slice boundary
    assign c8[7:0] = seed[7:0];

    assign c_slice = (sew == 3'd0) ? c8  :
                     (sew == 3'd1) ? c16 :
                     (sew == 3'd2) ? c32 : c64;

    // Slice carry-out (true element carry for the element's last slice)
    assign slice_cout[0] = sg[0] | (sp[0] & c_slice[0]);
    assign slice_cout[1] = sg[1] | (sp[1] & c_slice[1]);
    assign slice_cout[2] = sg[2] | (sp[2] & c_slice[2]);
    assign slice_cout[3] = sg[3] | (sp[3] & c_slice[3]);
    assign slice_cout[4] = sg[4] | (sp[4] & c_slice[4]);
    assign slice_cout[5] = sg[5] | (sp[5] & c_slice[5]);
    assign slice_cout[6] = sg[6] | (sp[6] & c_slice[6]);
    assign slice_cout[7] = sg[7] | (sp[7] & c_slice[7]);

    // Element carry-out: last slice of each element
    assign elem_cout[0] = (sew == 3'd0) ? slice_cout[0] :
                          (sew == 3'd1) ? slice_cout[1] :
                          (sew == 3'd2) ? slice_cout[3] : slice_cout[7];
    assign elem_cout[1] = (sew == 3'd0) ? slice_cout[1] :
                          (sew == 3'd1) ? slice_cout[3] :
                          (sew == 3'd2) ? slice_cout[7] : 1'b0;
    assign elem_cout[2] = (sew == 3'd0) ? slice_cout[2] :
                          (sew == 3'd1) ? slice_cout[5] : 1'b0;
    assign elem_cout[3] = (sew == 3'd0) ? slice_cout[3] :
                          (sew == 3'd1) ? slice_cout[7] : 1'b0;
    assign elem_cout[4] = (sew == 3'd0) ? slice_cout[4] : 1'b0;
    assign elem_cout[5] = (sew == 3'd0) ? slice_cout[5] : 1'b0;
    assign elem_cout[6] = (sew == 3'd0) ? slice_cout[6] : 1'b0;
    assign elem_cout[7] = (sew == 3'd0) ? slice_cout[7] : 1'b0;

    // Bit sums: c_bit(k) = (k==0) ? c_slice[j] :
    //                       Gbj[k-1] | (Pbj[k-1] & c_slice[j])
    // (one explicit 8-bit carry vector per slice; the local prefix
    //  supplies Gbj/Pbj)
    wire [7:0] cv0 = {Gb0[6]|(Pb0[6]&c_slice[0]),
                      Gb0[5]|(Pb0[5]&c_slice[0]),
                      Gb0[4]|(Pb0[4]&c_slice[0]),
                      Gb0[3]|(Pb0[3]&c_slice[0]),
                      Gb0[2]|(Pb0[2]&c_slice[0]),
                      Gb0[1]|(Pb0[1]&c_slice[0]),
                      Gb0[0]|(Pb0[0]&c_slice[0]),
                      c_slice[0]};
    wire [7:0] cv1 = {Gb1[6]|(Pb1[6]&c_slice[1]),
                      Gb1[5]|(Pb1[5]&c_slice[1]),
                      Gb1[4]|(Pb1[4]&c_slice[1]),
                      Gb1[3]|(Pb1[3]&c_slice[1]),
                      Gb1[2]|(Pb1[2]&c_slice[1]),
                      Gb1[1]|(Pb1[1]&c_slice[1]),
                      Gb1[0]|(Pb1[0]&c_slice[1]),
                      c_slice[1]};
    wire [7:0] cv2 = {Gb2[6]|(Pb2[6]&c_slice[2]),
                      Gb2[5]|(Pb2[5]&c_slice[2]),
                      Gb2[4]|(Pb2[4]&c_slice[2]),
                      Gb2[3]|(Pb2[3]&c_slice[2]),
                      Gb2[2]|(Pb2[2]&c_slice[2]),
                      Gb2[1]|(Pb2[1]&c_slice[2]),
                      Gb2[0]|(Pb2[0]&c_slice[2]),
                      c_slice[2]};
    wire [7:0] cv3 = {Gb3[6]|(Pb3[6]&c_slice[3]),
                      Gb3[5]|(Pb3[5]&c_slice[3]),
                      Gb3[4]|(Pb3[4]&c_slice[3]),
                      Gb3[3]|(Pb3[3]&c_slice[3]),
                      Gb3[2]|(Pb3[2]&c_slice[3]),
                      Gb3[1]|(Pb3[1]&c_slice[3]),
                      Gb3[0]|(Pb3[0]&c_slice[3]),
                      c_slice[3]};
    wire [7:0] cv4 = {Gb4[6]|(Pb4[6]&c_slice[4]),
                      Gb4[5]|(Pb4[5]&c_slice[4]),
                      Gb4[4]|(Pb4[4]&c_slice[4]),
                      Gb4[3]|(Pb4[3]&c_slice[4]),
                      Gb4[2]|(Pb4[2]&c_slice[4]),
                      Gb4[1]|(Pb4[1]&c_slice[4]),
                      Gb4[0]|(Pb4[0]&c_slice[4]),
                      c_slice[4]};
    wire [7:0] cv5 = {Gb5[6]|(Pb5[6]&c_slice[5]),
                      Gb5[5]|(Pb5[5]&c_slice[5]),
                      Gb5[4]|(Pb5[4]&c_slice[5]),
                      Gb5[3]|(Pb5[3]&c_slice[5]),
                      Gb5[2]|(Pb5[2]&c_slice[5]),
                      Gb5[1]|(Pb5[1]&c_slice[5]),
                      Gb5[0]|(Pb5[0]&c_slice[5]),
                      c_slice[5]};
    wire [7:0] cv6 = {Gb6[6]|(Pb6[6]&c_slice[6]),
                      Gb6[5]|(Pb6[5]&c_slice[6]),
                      Gb6[4]|(Pb6[4]&c_slice[6]),
                      Gb6[3]|(Pb6[3]&c_slice[6]),
                      Gb6[2]|(Pb6[2]&c_slice[6]),
                      Gb6[1]|(Pb6[1]&c_slice[6]),
                      Gb6[0]|(Pb6[0]&c_slice[6]),
                      c_slice[6]};
    wire [7:0] cv7 = {Gb7[6]|(Pb7[6]&c_slice[7]),
                      Gb7[5]|(Pb7[5]&c_slice[7]),
                      Gb7[4]|(Pb7[4]&c_slice[7]),
                      Gb7[3]|(Pb7[3]&c_slice[7]),
                      Gb7[2]|(Pb7[2]&c_slice[7]),
                      Gb7[1]|(Pb7[1]&c_slice[7]),
                      Gb7[0]|(Pb7[0]&c_slice[7]),
                      c_slice[7]};

    assign sum[7:0]   = p_sl0 ^ cv0;
    assign sum[15:8]  = p_sl1 ^ cv1;
    assign sum[23:16] = p_sl2 ^ cv2;
    assign sum[31:24] = p_sl3 ^ cv3;
    assign sum[39:32] = p_sl4 ^ cv4;
    assign sum[47:40] = p_sl5 ^ cv5;
    assign sum[55:48] = p_sl6 ^ cv6;
    assign sum[63:56] = p_sl7 ^ cv7;

endmodule
