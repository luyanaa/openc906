//======================================================================
// aq_rvv_mul64.v -- P2e-2 full 64x64 product from two 32x32 tiles
//
// Two aq_rvv_mul_tile instances in 1x32 mode produce the four 32x32
// partials over two cycles:
//
//   phase 0 : P00 = A_lo * B_lo      P10 = A_hi * B_lo
//   phase 1 : P01 = A_lo * B_hi      P11 = A_hi * B_hi
//
// aq_rvv_prod_asm then assembles {P11,P10,P01,P00} into the 128-bit
// product.  signed_a/signed_b are independent, so the wrapper can build a
// mixed-sign 64x64 (MULHSU: A signed, B unsigned).  A_lo/B_lo stay
// unsigned in every mode; a cross term is sign-extended exactly when its
// own operand pair is signed:
//   s01 = signed_b & B_hi[31] & (A_lo != 0)
//   s10 = signed_a & A_hi[31] & (B_lo != 0)
//
// Every single-cycle packed mode drives BOTH tiles, each on its own half
// of the 64-bit operands, so one call produces the full (2*SEW-bit)
// product of every packed element of a 64-bit beat:
//   mode 2 int32 : prod[63:0]   = A[31:0]*B[31:0]
//                  prod[127:64] = A[63:32]*B[63:32]
//   mode 3 int16 : 2x16 per tile -> prod[63:0]   = elements 0,1
//                                    prod[127:64] = elements 2,3
//   mode 4 int8  : 4x8  per tile -> prod[63:0]   = elements 0..3
//                                    prod[127:64] = elements 4..7
// mode 5 (two FP32 significands) keeps that tile-per-half layout; mode 6
// (two FP16 significands) keeps both products in tile0's 2x16 fields.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_mul64(
    input               rvv_clk,
    input               cpurst_b,
    input               flush,
    input               start,
    input               signed_a,
    input               signed_b,
    input  [2:0]        mode,
    input  [63:0]       a,
    input  [63:0]       b,
    output reg [127:0]  prod,
    output reg          valid,
    output              busy,
    output              start_ready
);
    reg         busy_r;
    reg         phase;
    reg         signed_a_r;
    reg         signed_b_r;
    reg  [2:0]  mode_r;
    reg         single_r;
    reg  [63:0] a_r, b_r;
    reg  [63:0] p00_r, p10_r;

    assign busy        = busy_r;
    assign start_ready = ~busy_r;

    wire [63:0] a_lo = a_r[31:0];
    wire [63:0] a_hi = a_r[63:32];
    wire [63:0] b_lo = b_r[31:0];
    wire [63:0] b_hi = b_r[63:32];

    // 64-mode partial sequence: phase 0 P00/P10, phase 1 P01/P11.
    // Single-cycle modes reuse the same two tiles:
    //   mode 2 int32, 3 int16, 4 int8, 5 two FP32 significands,
    //   mode 6 two FP16 significands.  Modes 0/1 are the two-cycle
    //   64x64 integer/FP64-significand products.
    wire single_cycle = (mode_r >= 3'd2) && (mode_r <= 3'd6);
    wire signed_a_single = (mode_r == 3'd5 || mode_r == 3'd6) ? 1'b0 : signed_a_r;
    wire signed_b_single = (mode_r == 3'd5 || mode_r == 3'd6) ? 1'b0 : signed_b_r;
    wire [1:0] tile_mode_single = (mode_r == 3'd3 || mode_r == 3'd6) ? 2'd1 :
                                  (mode_r == 3'd4) ? 2'd2 : 2'd0;
    wire [1:0] tile_mode = single_cycle ? tile_mode_single : 2'd0;

    // Tile0 always sees the low half of A; in the two-cycle 64x64 modes
    // tile1 always sees the high half of A and follows B phase by phase.
    // In every single-cycle packed mode both tiles are fed independent
    // halves: tile0 -> a_r[31:0]/b_r[31:0], tile1 -> a_r[63:32]/b_r[63:32].
    wire [31:0] t0_a = a_lo[31:0];
    wire [31:0] t1_a = a_hi[31:0];
    wire [31:0] t0_b = single_cycle ? b_r[31:0] : (phase ? b_hi[31:0] : b_lo[31:0]);
    wire [31:0] t1_b = single_cycle ? b_r[63:32] : (phase ? b_hi[31:0] : b_lo[31:0]);
    // A_lo/B_lo stay unsigned in the 64x64 modes; the high halves carry
    // the operand sign only for the phase where they are multiplied.
    wire        t0_sa = single_cycle ? signed_a_single : 1'b0;
    wire        t1_sa = single_cycle ? signed_a_single : signed_a_r;
    wire        t0_sb = single_cycle ? signed_b_single : (phase ? signed_b_r : 1'b0);
    wire        t1_sb = single_cycle ? signed_b_single : (phase ? signed_b_r : 1'b0);

    wire [63:0] tile0_prod, tile1_prod;

    aq_rvv_mul_tile u_tile0(
        .a(t0_a), .b(t0_b), .mode(tile_mode),
        .signed_a(t0_sa), .signed_b(t0_sb),
        .product(tile0_prod), .product_sum(), .product_carry()
    );
    aq_rvv_mul_tile u_tile1(
        .a(t1_a), .b(t1_b), .mode(tile_mode),
        .signed_a(t1_sa), .signed_b(t1_sb),
        .product(tile1_prod), .product_sum(), .product_carry()
    );

    // Integer packed modes (2/3/4) and the two-FP32 mode (5) fill both
    // tiles, so the full 128-bit result is {tile1, tile0}.  Mode 6 keeps
    // both FP16 significand products inside tile0's two 16-bit fields.
    wire [127:0] single_prod = (mode_r == 3'd6) ? {64'b0, tile0_prod}
                                                : {tile1_prod, tile0_prod};

    // phase0: tile0=P00, tile1=P10; phase1: tile0=P01, tile1=P11.
    wire [63:0] asm_p01 = tile0_prod;
    wire [63:0] asm_p11 = tile1_prod;

    // The assembly correction is the sign bit of each 64-bit cross
    // product, not merely "signed mode": p01/p10 can be positive even
    // when the high halves are signed, and MULHSU signs only A's half.
    wire sgn01 = signed_b_r ? asm_p01[63] : 1'b0;
    wire sgn10 = signed_a_r ? p10_r[63]  : 1'b0;

    wire [127:0] asm_prod;
    aq_rvv_prod_asm u_asm(
        .p00(p00_r), .p01(asm_p01), .p10(p10_r), .p11(asm_p11),
        .s01(sgn01), .s10(sgn10), .prod(asm_prod)
    );

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            busy_r      <= 1'b0;
            phase       <= 1'b0;
            signed_a_r  <= 1'b0;
            signed_b_r  <= 1'b0;
            mode_r  <= 3'd0;
            single_r<= 1'b0;
            a_r     <= 64'b0;
            b_r     <= 64'b0;
            p00_r   <= 64'b0;
            p10_r   <= 64'b0;
            prod    <= 128'b0;
            valid   <= 1'b0;
        end
        else if (flush) begin
            busy_r  <= 1'b0;
            valid   <= 1'b0;
            phase   <= 1'b0;
            single_r<= 1'b0;
        end
        else begin
            valid <= 1'b0;
            if (!busy_r) begin
                if (start) begin
                    a_r      <= a;
                    b_r      <= b;
                    signed_a_r <= (mode == 3'd1) ? 1'b0 : signed_a;
                    signed_b_r <= (mode == 3'd1) ? 1'b0 : signed_b;
                    mode_r   <= mode;
                    single_r <= (mode >= 3'd2) && (mode <= 3'd6);
                    phase    <= 1'b0;
                    busy_r   <= 1'b1;
                end
            end
            else if (single_r) begin
                prod    <= single_prod;
                valid   <= 1'b1;
                busy_r  <= 1'b0;
                single_r<= 1'b0;
            end
            else if (phase == 1'b0) begin
                p00_r <= tile0_prod;   // P00
                p10_r <= tile1_prod;   // P10
                phase <= 1'b1;
            end
            else begin
                prod   <= asm_prod;
                valid  <= 1'b1;
                busy_r <= 1'b0;
            end
        end
    end

endmodule
