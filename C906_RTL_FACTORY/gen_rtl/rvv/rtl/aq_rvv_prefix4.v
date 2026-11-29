//======================================================================
// aq_rvv_prefix4.v -- 4-bit Kogge-Stone prefix (G/P) network
//
// Used for the two 32-bit SIMD segments of a 64-bit lane.  G[i]/P[i]
// are the group generate/propagate from bit 0 to bit i.
//======================================================================
module aq_rvv_prefix4(
    input  [3:0] g,
    input  [3:0] p,
    output [3:0] G,
    output [3:0] P,
    output       gout,
    output       pout
);
    wire [3:0] g1, p1, g2, p2;

    assign g1 = g  | (p  & {g[2:0], 1'b0});
    assign p1 = p  & ({p[2:0], 1'b0} | 4'h1);
    assign g2 = g1 | (p1 & {g1[1:0], 2'b0});
    assign p2 = p1 & ({p1[1:0], 2'b0} | 4'h3);

    assign G = g2;
    assign P = p2;
    assign gout = g2[3];
    assign pout = p2[3];
endmodule
