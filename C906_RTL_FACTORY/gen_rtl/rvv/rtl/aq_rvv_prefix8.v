//======================================================================
// aq_rvv_prefix8.v -- 8-bit Kogge-Stone prefix (G/P) network
//
// Used twice: inside each 8-bit slice (bit-level carry) and over the
// eight slices (3-level group prefix).  Outputs G[i]/P[i] = group
// generate/propagate from bit 0 to bit i.
//======================================================================
module aq_rvv_prefix8(
    input  [7:0] g,
    input  [7:0] p,
    output [7:0] G,
    output [7:0] P,
    output       gout,
    output       pout
);
    wire [7:0] g1, p1, g2, p2, g3, p3;

    assign g1 = g  | (p  & {g[6:0], 1'b0});
    assign p1 = p  & ({p[6:0], 1'b0} | 8'h01);
    assign g2 = g1 | (p1 & {g1[5:0], 2'b0});
    assign p2 = p1 & ({p1[5:0], 2'b0} | 8'h03);
    assign g3 = g2 | (p2 & {g2[3:0], 4'b0});
    assign p3 = p2 & ({p2[3:0], 4'b0} | 8'h0F);

    assign G = g3;
    assign P = p3;
    assign gout = g3[7];
    assign pout = p3[7];
endmodule
