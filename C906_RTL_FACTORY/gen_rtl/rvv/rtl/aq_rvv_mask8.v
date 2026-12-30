//======================================================================
// aq_rvv_mask8.v -- staged 8-bit mask network
//
// Log-depth staging for the cross-element mask operations:
//   * pop    : 8-bit population count (3-level adder tree)
//   * prefix : exclusive prefix population counts for bit positions 0..7,
//              computed by a 3-stage Kogge-Stone prefix-sum network
//              (prefix[i*4 +: 4] = popcount(x[i-1:0]), prefix[3:0] = 0)
//======================================================================
module aq_rvv_mask8 (
    input  [7:0]  x,
    output [3:0]  pop,
    output [31:0] prefix
);
    // Population count: 1 -> 2 -> 3 -> 4 bit staged tree.
    wire [1:0] p1_0 = {1'b0, x[0]} + {1'b0, x[1]};
    wire [1:0] p1_1 = {1'b0, x[2]} + {1'b0, x[3]};
    wire [1:0] p1_2 = {1'b0, x[4]} + {1'b0, x[5]};
    wire [1:0] p1_3 = {1'b0, x[6]} + {1'b0, x[7]};
    wire [2:0] p2_0 = {1'b0, p1_0} + {1'b0, p1_1};
    wire [2:0] p2_1 = {1'b0, p1_2} + {1'b0, p1_3};
    assign pop = {1'b0, p2_0} + {1'b0, p2_1};

    // Exclusive prefix popcount: seed with 0 at bit 0 and x[i-1] elsewhere,
    // then run the 3 Kogge-Stone stages (shifts 1, 2, 4).
    wire [31:0] s0, s1, s2, s3;
    genvar gi;
    generate
        for (gi = 0; gi < 8; gi = gi + 1) begin : g_ps
            if (gi == 0) begin : g_z
                assign s0[gi*4 +: 4] = 4'd0;
            end else begin : g_v
                assign s0[gi*4 +: 4] = {3'b0, x[gi-1]};
            end
            if (gi >= 1) begin : g_s1
                assign s1[gi*4 +: 4] = s0[gi*4 +: 4] + s0[(gi-1)*4 +: 4];
            end else begin : g_s1z
                assign s1[gi*4 +: 4] = s0[gi*4 +: 4];
            end
            if (gi >= 2) begin : g_s2
                assign s2[gi*4 +: 4] = s1[gi*4 +: 4] + s1[(gi-2)*4 +: 4];
            end else begin : g_s2z
                assign s2[gi*4 +: 4] = s1[gi*4 +: 4];
            end
            if (gi >= 4) begin : g_s3
                assign s3[gi*4 +: 4] = s2[gi*4 +: 4] + s2[(gi-4)*4 +: 4];
            end else begin : g_s3z
                assign s3[gi*4 +: 4] = s2[gi*4 +: 4];
            end
        end
    endgenerate
    assign prefix = s3;
endmodule
