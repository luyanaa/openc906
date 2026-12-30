//======================================================================
// aq_rvv_fp_int2fp.v -- integer to vector FP element conversion
//
// Converts a SW-bit signed/unsigned integer to an IEEE FP format defined
// by EXP_W/FRAC_W.  The magnitude is normalized in a 64-bit window and
// rounded/packed through the shared norm_wide + pack_grad stages, so
// rounding modes, inexact and overflow flags match the FP datapath.
//======================================================================
module aq_rvv_fp_int2fp #(
    parameter SW     = 32,
    parameter EXP_W  = 8,
    parameter FRAC_W = 23
)(
    input  [SW-1:0]         x,
    input                   is_signed,
    input  [2:0]            rm,
    output [EXP_W+FRAC_W:0] result,
    output [4:0]            fflags
);
    localparam integer P  = FRAC_W + 1;
    localparam integer W  = EXP_W + FRAC_W + 1;
    localparam integer EW = EXP_W + 4;

    wire sign = is_signed & x[SW-1];

    reg [63:0] x_ext;
    integer i;
    always @(*) begin
        x_ext = 64'd0;
        x_ext[SW-1:0] = x;
        if (is_signed)
            for (i = SW; i < 64; i = i + 1) x_ext[i] = x[SW-1];
    end
    wire [63:0] mag = sign ? (~x_ext + 64'd1) : x_ext;
    wire        mag_zero = (mag == 64'd0);

    wire [P:0]  n_sig;
    wire        n_guard, n_round, n_sticky, n_zero;
    wire [7:0]  n_exp;                 // lzc width 8 covers W=64
    aq_rvv_norm_wide #(.W(64), .P(P), .CW(8), .SHW(8)) u_norm(
        .sig(mag), .mode(1'b0), .sig_norm(n_sig), .guard(n_guard),
        .round_bit(n_round), .sticky(n_sticky), .zero(n_zero),
        .exp_adj(n_exp));

    wire [7:0] eres8 = 8'd63 - n_exp;
    wire signed [EW:0] eres = $signed({{(EXP_W-3){1'b0}}, eres8});

    wire [W-1:0] pack_fp;
    wire pack_ovf, pack_uf, pack_nx;
    aq_rvv_fp_pack_grad #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) u_pack(
        .Eres(eres), .sign(sign), .sig(n_sig[P:1]),
        .guard(n_sig[0]), .round_bit(n_guard),
        .sticky(n_round | n_sticky), .rm(rm),
        .fp(pack_fp), .ovf(pack_ovf), .uf(pack_uf), .nx(pack_nx));

    assign result = mag_zero ? {W{1'b0}} : pack_fp;
    assign fflags = mag_zero ? 5'b0 :
                    {1'b0, 1'b0, pack_ovf, pack_uf, pack_nx};
endmodule
