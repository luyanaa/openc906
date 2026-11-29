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
// product.  For a signed 64x64, A_lo/B_lo stay unsigned while the high
// halves are signed; the cross terms P01/P10 therefore use mixed-sign
// tiles and s01=s10=1.  Unsigned 64x64 uses zero-extension and s01=s10=0.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_mul64(
    input               rvv_clk,
    input               cpurst_b,
    input               flush,
    input               start,
    input               signed_mode,
    input  [63:0]       a,
    input  [63:0]       b,
    output reg [127:0]  prod,
    output reg          valid,
    output              busy
);
    reg         busy_r;
    reg         phase;
    reg         signed_r;
    reg  [63:0] a_r, b_r;
    reg  [63:0] p00_r, p10_r;

    assign busy = busy_r;

    wire [63:0] a_lo = a_r[31:0];
    wire [63:0] a_hi = a_r[63:32];
    wire [63:0] b_lo = b_r[31:0];
    wire [63:0] b_hi = b_r[63:32];

    // Phase 0: P00 (unsigned low x unsigned low) and P10 (signed high x
    // unsigned low).  Phase 1: P01 (unsigned low x signed high) and P11
    // (signed high x signed high).  The low halves are never sign-extended.
    wire [31:0] t0_a = a_lo[31:0];
    wire [31:0] t1_a = a_hi[31:0];
    wire [31:0] t0_b = phase ? b_hi[31:0] : b_lo[31:0];
    wire [31:0] t1_b = phase ? b_hi[31:0] : b_lo[31:0];
    wire        t0_sa = 1'b0;
    wire        t1_sa = signed_r;
    wire        t0_sb = phase ? signed_r : 1'b0;
    wire        t1_sb = phase ? signed_r : 1'b0;

    wire [63:0] tile0_prod, tile1_prod;

    aq_rvv_mul_tile u_tile0(
        .a(t0_a), .b(t0_b), .mode(2'd0),
        .signed_a(t0_sa), .signed_b(t0_sb),
        .product(tile0_prod), .product_sum(), .product_carry()
    );
    aq_rvv_mul_tile u_tile1(
        .a(t1_a), .b(t1_b), .mode(2'd0),
        .signed_a(t1_sa), .signed_b(t1_sb),
        .product(tile1_prod), .product_sum(), .product_carry()
    );

    // phase0: tile0=P00, tile1=P10; phase1: tile0=P01, tile1=P11.
    wire [63:0] asm_p01 = tile0_prod;
    wire [63:0] asm_p11 = tile1_prod;

    // The assembly correction is the sign bit of each 64-bit cross
    // product, not merely "signed mode": p01/p10 can be positive even
    // when the high halves are signed.
    wire sgn01 = signed_r ? asm_p01[63] : 1'b0;
    wire sgn10 = signed_r ? p10_r[63]  : 1'b0;

    wire [127:0] asm_prod;
    aq_rvv_prod_asm u_asm(
        .p00(p00_r), .p01(asm_p01), .p10(p10_r), .p11(asm_p11),
        .s01(sgn01), .s10(sgn10), .prod(asm_prod)
    );

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            busy_r  <= 1'b0;
            phase   <= 1'b0;
            signed_r<= 1'b0;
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
        end
        else begin
            valid <= 1'b0;
            if (!busy_r) begin
                if (start) begin
                    a_r      <= a;
                    b_r      <= b;
                    signed_r <= signed_mode;
                    phase    <= 1'b0;
                    busy_r   <= 1'b1;
                end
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
