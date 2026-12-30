//======================================================================
// aq_rvv_mask64.v -- staged 64-bit mask prefix / popcount / ctz network
//
// Replaces the ripple loops in the stateful and math engines:
//   * prefix_inc / prefix_prev : 6-stage Hillis-Steele prefix-OR network
//   * pop                      : byte popcount (8x aq_rvv_mask8) followed
//                                by a 3-level adder tree
//   * ctz / ctz_valid          : 6-stage binary-search priority encoder
//======================================================================
module aq_rvv_mask64 (
    input  [63:0] x,
    output [63:0] prefix_inc,
    output [63:0] prefix_prev,
    output [7:0]  pop,
    output [6:0]  ctz,
    output        ctz_valid
);
    // Prefix OR: log2(64) = 6 stages.
    wire [63:0] s1 = x  | (x  << 1);
    wire [63:0] s2 = s1 | (s1 << 2);
    wire [63:0] s3 = s2 | (s2 << 4);
    wire [63:0] s4 = s3 | (s3 << 8);
    wire [63:0] s5 = s4 | (s4 << 16);
    wire [63:0] s6 = s5 | (s5 << 32);
    assign prefix_inc  = s6;
    assign prefix_prev = {s6[62:0], 1'b0};

    // Byte popcounts and staged summation.
    wire [3:0] bp [0:7];
    genvar gi;
    generate
        for (gi = 0; gi < 8; gi = gi + 1) begin : g_bp
            aq_rvv_mask8 u_m8 (
                .x(x[gi*8 +: 8]), .pop(bp[gi]), .prefix()
            );
        end
    endgenerate
    wire [4:0] q1_0 = {1'b0, bp[0]} + {1'b0, bp[1]};
    wire [4:0] q1_1 = {1'b0, bp[2]} + {1'b0, bp[3]};
    wire [4:0] q1_2 = {1'b0, bp[4]} + {1'b0, bp[5]};
    wire [4:0] q1_3 = {1'b0, bp[6]} + {1'b0, bp[7]};
    wire [5:0] q2_0 = {1'b0, q1_0} + {1'b0, q1_1};
    wire [5:0] q2_1 = {1'b0, q1_2} + {1'b0, q1_3};
    wire [6:0] pop7 = {1'b0, q2_0} + {1'b0, q2_1};
    assign pop = {1'b0, pop7};

    // Count trailing zeros: binary search over 32/16/8/4/2/1 halves.
    wire        nz32 = |x[31:0];
    wire [31:0] v32  = nz32 ? x[31:0] : x[63:32];
    wire        nz16 = |v32[15:0];
    wire [15:0] v16  = nz16 ? v32[15:0] : v32[31:16];
    wire        nz8  = |v16[7:0];
    wire [7:0]  v8   = nz8  ? v16[7:0]  : v16[15:8];
    wire        nz4  = |v8[3:0];
    wire [3:0]  v4   = nz4  ? v8[3:0]   : v8[7:4];
    wire        nz2  = |v4[1:0];
    wire [1:0]  v2   = nz2  ? v4[1:0]   : v4[3:2];
    wire [5:0]  idx  = {~nz32, ~nz16, ~nz8, ~nz4, ~nz2, ~v2[0]};
    assign ctz_valid = |x;
    assign ctz       = ctz_valid ? {1'b0, idx} : 7'd0;
endmodule
