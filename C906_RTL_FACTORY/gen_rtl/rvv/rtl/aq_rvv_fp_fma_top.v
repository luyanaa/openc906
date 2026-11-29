//======================================================================
// aq_rvv_fp_fma_top.v -- P2v-3b-2b-2 FP32/FP64 FMA pack top
//
// Combinational exponent/special/pack top around the P2v-3b-2a wide
// significand accumulation core.  The raw 2*P-bit product is supplied by
// the unified multiplier domain; this keeps the multi-cycle multiplier
// scheduling in P2g while making the FP semantic path explicit.
//
// The FMA core aligns the addend relative to the product LSB.  For normal
// operands the shift is
//     s = Ec - (Ea + Eb) + (P-1)
// and the result exponent after normalization is
//     Eres = (Ea + Eb) - 2(P-1) + (W-1) - exp_adj.
// Product-only, zero-product+c, special values and flush-underflow are
// handled; gradual subnormal output remains the next item.
//======================================================================
module aq_rvv_fp_fma_top #(
    parameter EXP_W  = 8,
    parameter FRAC_W = 23,
    parameter W      = 75,
    parameter CW     = 8,
    parameter SHW    = 8
)(
    input  [EXP_W+FRAC_W:0] a_fp,
    input  [EXP_W+FRAC_W:0] b_fp,
    input  [EXP_W+FRAC_W:0] c_fp,
    input  [2*(FRAC_W+1)-1:0] prod,
    input                    fma,
    input  [2:0]             rm,
    output [EXP_W+FRAC_W:0]  result,
    output [4:0]             fflags
);
    localparam integer P = FRAC_W + 1;
    localparam integer BIAS = (1 << (EXP_W-1)) - 1;
    localparam [EXP_W-1:0] EMAX = {EXP_W{1'b1}} - 1'b1;

    wire sa, sb, sc;
    wire [EXP_W-1:0] ea_f, eb_f, ec_f;
    wire [FRAC_W-1:0] fa, fb, fc;
    wire [P-1:0] ma, mb, mc;
    wire [2:0] ca, cb, cc;
    wire za, suba, na, ia, qa;
    wire zb, subb, nb, ib, qb;
    wire zc, subc, nc, ic, qc;

    aq_rvv_fp_unpack #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) ua(
        .fp(a_fp), .sign(sa), .exp(ea_f), .frac(fa), .sig(ma), .cls(ca),
        .is_zero(za), .is_sub(suba), .is_norm(na), .is_inf(ia), .is_nan(qa));
    aq_rvv_fp_unpack #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) ub(
        .fp(b_fp), .sign(sb), .exp(eb_f), .frac(fb), .sig(mb), .cls(cb),
        .is_zero(zb), .is_sub(subb), .is_norm(nb), .is_inf(ib), .is_nan(qb));
    aq_rvv_fp_unpack #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) uc(
        .fp(c_fp), .sign(sc), .exp(ec_f), .frac(fc), .sig(mc), .cls(cc),
        .is_zero(zc), .is_sub(subc), .is_norm(nc), .is_inf(ic), .is_nan(qc));

    // signed exponents
    wire signed [EXP_W:0] eav = (ea_f == {EXP_W{1'b0}}) ? (1-BIAS) : ($signed({1'b0, ea_f}) - BIAS);
    wire signed [EXP_W:0] ebv = (eb_f == {EXP_W{1'b0}}) ? (1-BIAS) : ($signed({1'b0, eb_f}) - BIAS);
    wire signed [EXP_W:0] ecv = (ec_f == {EXP_W{1'b0}}) ? (1-BIAS) : ($signed({1'b0, ec_f}) - BIAS);
    wire signed [EXP_W+1:0] epv = eav + ebv;
    wire signed [EXP_W+2:0] sdiff = ecv - epv + (P-1);
    wire signed [EXP_W+2:0] sabs = (sdiff >= 0) ? sdiff : -sdiff;
    wire [SHW-1:0] shift_mag = (sabs > (W-1)) ? (W-1) : sabs[SHW-1:0];
    wire addend_left = (sdiff >= 0);

    wire prod_zero = (ca == 3'd0) || (cb == 3'd0);
    wire c_zero = (cc == 3'd0);
    wire c_bypass = fma && prod_zero && !c_zero;
    wire use_addend = fma && !c_zero && !prod_zero;

    wire [2:0] sp_cls;
    wire sp_sign, sp_invalid;
    aq_rvv_fp_special usp(
        .a_cls(ca), .b_cls(cb), .c_cls(cc), .a_sign(sa), .b_sign(sb), .c_sign(sc),
        .use_addend(fma), .res_cls(sp_cls), .res_sign(sp_sign), .invalid(sp_invalid));

    wire [P:0] n_sig;
    wire n_guard, n_round, n_sticky, n_zero, n_sign, n_sx;
    wire [CW-1:0] n_exp;
    aq_rvv_fma_wide #(.W(W), .P(P), .CW(CW), .SHW(SHW)) ufma(
        .prod(prod), .addend({1'b0, mc}), .shift(shift_mag),
        .addend_left(addend_left), .use_addend(use_addend),
        .prod_sign(sa ^ sb), .addend_sign(sc),
        .sig_norm(n_sig), .guard(n_guard), .round_bit(n_round), .sticky(n_sticky),
        .zero(n_zero), .exp_adj(n_exp), .sign(n_sign), .sticky_ext(n_sx));

    // normalized P-bit significand, and the extra normalizer bit as guard
    wire [P-1:0] pack_sig = n_sig[P:1];
    wire         pack_guard = n_sig[0];
    wire         pack_round = n_guard;
    wire         pack_sticky = n_round | n_sticky | n_sx;

    wire signed [EXP_W+3:0] b0 = epv - 2*(P-1);
    wire signed [EXP_W+4:0] eres = b0 + (W-1) - $signed({1'b0, n_exp});
    wire signed [EXP_W+5:0] expf = eres + BIAS;
    wire exp_ovf = (expf > $signed({1'b0, EMAX}));
    wire exp_uf  = (expf <= $signed(0));
    wire [EXP_W-1:0] exp_pack = (exp_ovf || exp_uf) ? {EXP_W{1'b0}} : expf[EXP_W-1:0];

    wire [EXP_W+FRAC_W:0] pack_fp;
    wire pack_ovf, pack_uf, pack_nx;
    aq_rvv_fp_pack #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) upk(
        .exp(exp_pack), .sign(n_sign), .sig(pack_sig),
        .guard(pack_guard), .round_bit(pack_round), .sticky(pack_sticky), .rm(rm),
        .fp(pack_fp), .overflow(pack_ovf), .underflow(pack_uf), .inexact(pack_nx));

    wire [EXP_W+FRAC_W:0] qnan = {1'b0, {EXP_W{1'b1}}, 1'b1, {(FRAC_W-1){1'b0}}};
    wire [EXP_W+FRAC_W:0] infb = {sp_sign, {EXP_W{1'b1}}, {FRAC_W{1'b0}}};
    wire [EXP_W+FRAC_W:0] zerob = {sp_sign, {EXP_W{1'b0}}, {FRAC_W{1'b0}}};
    wire [EXP_W+FRAC_W:0] inf_n = {n_sign, {EXP_W{1'b1}}, {FRAC_W{1'b0}}};
    wire [EXP_W+FRAC_W:0] max_n = {n_sign, EMAX, {FRAC_W{1'b1}}};
    wire [EXP_W+FRAC_W:0] ovf_bits = ((rm == 3'b000) || (rm == 3'b100) ||
                                      (rm == 3'b011 && !n_sign) ||
                                      (rm == 3'b010 && n_sign)) ? inf_n : max_n;

    assign result = (sp_cls == 3'd4) ? qnan :
                    (sp_cls == 3'd3) ? infb :
                    (sp_cls == 3'd0) ? zerob :
                    c_bypass ? c_fp :
                    n_zero ? {n_sign, {EXP_W{1'b0}}, {FRAC_W{1'b0}}} :
                    exp_ovf ? ovf_bits :
                    exp_uf ? {n_sign, {EXP_W{1'b0}}, {FRAC_W{1'b0}}} :
                    pack_fp;

    wire special = (sp_cls == 3'd3) || (sp_cls == 3'd4) || (sp_cls == 3'd0);
    wire bypass  = c_bypass || n_zero;
    wire of = (special || bypass) ? 1'b0 : (exp_ovf | pack_ovf);
    wire uf = (special || bypass) ? 1'b0 : (exp_uf | (pack_uf && !exp_ovf));
    wire nx = (special || bypass) ? 1'b0 : (exp_ovf | exp_uf | pack_nx);
    assign fflags = {sp_invalid, 1'b0, of, uf, nx};
endmodule
