//======================================================================
// aq_rvv_fp_pack_grad.v -- P2v-3b-2b-3 gradual-subnormal FP pack
//
// Pack a normalized P-bit significand (hidden at P-1) and GRS given the
// signed leading exponent Eres.  Normal results round through the P2v-2
// incrementer.  When Eres < EMIN the significand is shifted right into
// the subnormal fraction; the shifted-out bits and original GRS form the
// new guard/round/sticky.  Exact tiny results do not set UF; inexact
// subnormal results set UF+NX.  Rounding up to the smallest normal is
// handled.  Overflow follows the rm/sign selection.
//======================================================================
module aq_rvv_fp_pack_grad #(
    parameter EXP_W  = 8,
    parameter FRAC_W = 23
)(
    input  signed [EXP_W+4:0] Eres,
    input                     sign,
    input  [FRAC_W:0]         sig,
    input                     guard,
    input                     round_bit,
    input                     sticky,
    input  [2:0]              rm,
    output [EXP_W+FRAC_W:0]   fp,
    output                    ovf,
    output                    uf,
    output                    nx
);
    localparam integer P = FRAC_W + 1;
    localparam integer BIAS = (1 << (EXP_W-1)) - 1;
    localparam integer EMIN = 1 - BIAS;
    localparam [EXP_W-1:0] EMAX = {EXP_W{1'b1}} - 1'b1;

    // normal path
    wire n_inc, n_nx;
    wire [63:0] n_rnd;
    aq_rvv_round_inc u_nrnd(
        .sig({{(64-P){1'b0}}, sig}), .sign(sign), .guard(guard),
        .round_bit(round_bit), .sticky(sticky), .lsb(sig[0]),
        .is_fp(1'b1), .rm(rm), .vxrm(2'b0),
        .inc(n_inc), .rounded(n_rnd), .carry(), .inexact(n_nx), .rod_set());
    wire n_carry = n_inc && (&sig);
    wire [P-1:0] n_sig = n_carry ? {1'b1, {(P-1){1'b0}}} : n_rnd[P-1:0];
    localparam [EXP_W+4:0] BIAS_U = BIAS[EXP_W+4:0];
    wire signed [EXP_W+4:0] BIAS_E = $signed(BIAS_U);
    wire signed [EXP_W+4:0] n_expf = Eres + BIAS_E + {{(EXP_W+4){1'b0}}, n_carry};
    wire n_ovf = (n_expf > EMAX);
    wire n_to_inf = (rm == 3'b000) || (rm == 3'b100) ||
                    (rm == 3'b011 && !sign) || (rm == 3'b010 && sign);
    wire [EXP_W+FRAC_W:0] n_inf = {sign, {EXP_W{1'b1}}, {FRAC_W{1'b0}}};
    wire [EXP_W+FRAC_W:0] n_max = {sign, EMAX, {FRAC_W{1'b1}}};
    wire [EXP_W+FRAC_W:0] n_fp = n_ovf ? (n_to_inf ? n_inf : n_max) :
                                {sign, n_expf[EXP_W-1:0], n_sig[FRAC_W-1:0]};
    wire n_nx_o = n_nx | n_ovf;

    // subnormal path
    // EMIN is negative (1-BIAS); the part-select of the two's-complement
    // integer constant sign-fills exactly.
    localparam [EXP_W+4:0] EMIN_U = EMIN[EXP_W+4:0];
    wire signed [EXP_W+4:0] EMIN_E = $signed(EMIN_U);
    wire signed [EXP_W+4:0] sub_shift = EMIN_E - Eres;
    wire [P+2:0] full = {sig, guard, round_bit, sticky};
    wire [P+2:0] shifted = (sub_shift >= (P+3)) ? {(P+3){1'b0}} :
                           (full >> sub_shift);
    wire [P+2:0] lost_mask = (sub_shift >= (P+3)) ? {(P+3){1'b1}} :
                             (({{(P+2){1'b0}},1'b1} << sub_shift) - 1);
    wire lost = |(full & lost_mask);
    wire [P-1:0] s_sig = shifted[P+2:3];
    wire s_g = shifted[2];
    wire s_r = shifted[1];
    wire s_st = shifted[0] | lost;
    wire s_inc, s_nx;
    wire [63:0] s_rnd;
    aq_rvv_round_inc u_srnd(
        .sig({{(64-P){1'b0}}, s_sig}), .sign(sign), .guard(s_g),
        .round_bit(s_r), .sticky(s_st), .lsb(s_sig[0]),
        .is_fp(1'b1), .rm(rm), .vxrm(2'b0),
        .inc(s_inc), .rounded(s_rnd), .carry(), .inexact(s_nx), .rod_set());
    wire [P-1:0] s_rsig = s_rnd[P-1:0];
    wire s_to_normal = s_rsig[P-1];
    wire s_nx_o = s_g | s_r | s_st;
    wire [EXP_W+FRAC_W:0] s_fp = s_to_normal ? {sign, {{(EXP_W-1){1'b0}},1'b1}, {FRAC_W{1'b0}}} :
                                              {sign, {EXP_W{1'b0}}, s_rsig[FRAC_W-1:0]};
    wire s_uf = s_nx_o && !s_to_normal;

    wire is_normal = (Eres >= EMIN);
    assign fp  = is_normal ? n_fp : s_fp;
    assign ovf = is_normal ? n_ovf : 1'b0;
    assign uf  = is_normal ? 1'b0 : s_uf;
    assign nx  = is_normal ? n_nx_o : s_nx_o;
endmodule
