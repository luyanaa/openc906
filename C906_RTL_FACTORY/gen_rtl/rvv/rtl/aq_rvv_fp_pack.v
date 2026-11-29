//======================================================================
// aq_rvv_fp_pack.v -- P2v-3b-2b normal FP pack + rounding + flags
//
// Packs a normalized P-bit significand (hidden at P-1) with exponent
// field exp (biased), GRS and rm.  The P2v-2 shared rounder performs the
// increment; carry into the hidden bit bumps the exponent.  Overflow
// follows the IEEE rm sign rules.  This first cut flushes underflow
// (exp==0) to signed zero with UF/NX; gradual subnormal packing is a
// separate P2v-3b-2b-2 item.
//======================================================================
module aq_rvv_fp_pack #(
    parameter EXP_W  = 8,
    parameter FRAC_W = 23
)(
    input  [EXP_W-1:0] exp,
    input               sign,
    input  [FRAC_W:0]   sig,       // P = FRAC_W+1, hidden at P-1
    input               guard,
    input               round_bit,
    input               sticky,
    input  [2:0]        rm,
    output [EXP_W+FRAC_W:0] fp,
    output              overflow,
    output              underflow,
    output              inexact
);
    localparam integer P = FRAC_W + 1;
    localparam [EXP_W-1:0] EMAX = {EXP_W{1'b1}} - 1'b1;
    localparam [EXP_W-1:0] EINF = {EXP_W{1'b1}};

    wire inc, nx, rod;
    wire [63:0] rounded;
    aq_rvv_round_inc u_rnd(
        .sig({{(64-P){1'b0}}, sig}), .sign(sign), .guard(guard),
        .round_bit(round_bit), .sticky(sticky), .lsb(sig[0]),
        .is_fp(1'b1), .rm(rm), .vxrm(2'b0),
        .inc(inc), .rounded(rounded), .carry(), .inexact(nx), .rod_set(rod));

    wire carry_p = inc && (&sig);
    wire [P-1:0] sig_eff = carry_p ? {1'b1, {(P-1){1'b0}}}
                                   : rounded[P-1:0];
    wire [EXP_W:0] exp_sum = {1'b0, exp} + {{EXP_W{1'b0}}, carry_p};

    wire [EXP_W-1:0] exp_final = exp_sum[EXP_W-1:0];
    wire overflow_i = (exp_sum > {1'b0, EMAX});
    wire underflow_i = (exp == {EXP_W{1'b0}});

    wire to_inf = (rm == 3'b000) || (rm == 3'b100) ||
                  (rm == 3'b011 && !sign) || (rm == 3'b010 && sign);
    wire [EXP_W+FRAC_W:0] inf_bits = {sign, EINF, {FRAC_W{1'b0}}};
    wire [EXP_W+FRAC_W:0] max_bits = {sign, EMAX, {FRAC_W{1'b1}}};
    wire [EXP_W+FRAC_W:0] zero_bits = {sign, {EXP_W{1'b0}}, {FRAC_W{1'b0}}};
    wire [EXP_W+FRAC_W:0] norm_bits = {sign, exp_final, sig_eff[FRAC_W-1:0]};

    assign fp = overflow_i ? (to_inf ? inf_bits : max_bits) :
                underflow_i ? zero_bits : norm_bits;
    assign overflow  = overflow_i;
    assign underflow = underflow_i;
    assign inexact   = nx | overflow_i | underflow_i;
endmodule
