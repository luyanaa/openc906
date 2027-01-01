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
// Gradual subnormal output is handled by aq_rvv_fp_pack_grad; exact
// cancellation produces +0 except under roundTowardNegative, and terms
// beyond the wide window still move the result one ulp under directed
// rounding / exact ties (the far-path correction below).  NaN results are
// canonical here; scalar-legacy NaN payload propagation is layered on top
// by the scalar wrapper (A4), not in this shared unit.
//======================================================================
module aq_rvv_fp_fma_top #(
    parameter EXP_W  = 8,
    parameter FRAC_W = 23,
    parameter W      = 75,
    parameter CW     = 8,
    parameter SHW    = 8
)(
    input                    clk,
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
    // signaling NaN: quiet bit (frac MSB) clear
    wire sna = qa & ~fa[FRAC_W-1];
    wire snb = qb & ~fb[FRAC_W-1];
    wire snc = qc & ~fc[FRAC_W-1];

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
    // width-exact constant: sized literal of the integer localparam value
    localparam [EXP_W+2:0] BIAS_U = BIAS[EXP_W+2:0];
    wire signed [EXP_W+2:0] BIAS_E = $signed(BIAS_U);
    localparam integer P1_INT = P-1;
    localparam [EXP_W+2:0] P1_U = P1_INT[EXP_W+2:0];
    wire signed [EXP_W+2:0] P1_E = $signed(P1_U);
    wire signed [EXP_W+2:0] ea_x = $signed({3'b000, ea_f});
    wire signed [EXP_W+2:0] eb_x = $signed({3'b000, eb_f});
    wire signed [EXP_W+2:0] ec_x = $signed({3'b000, ec_f});
    wire signed [EXP_W+2:0] eav = (ea_f == {EXP_W{1'b0}}) ? ($signed({{(EXP_W+2){1'b0}},1'b1}) - BIAS_E) : (ea_x - BIAS_E);
    wire signed [EXP_W+2:0] ebv = (eb_f == {EXP_W{1'b0}}) ? ($signed({{(EXP_W+2){1'b0}},1'b1}) - BIAS_E) : (eb_x - BIAS_E);
    wire signed [EXP_W+2:0] ecv = (ec_f == {EXP_W{1'b0}}) ? ($signed({{(EXP_W+2){1'b0}},1'b1}) - BIAS_E) : (ec_x - BIAS_E);
    wire signed [EXP_W+2:0] epv = eav + ebv;
    wire signed [EXP_W+2:0] sdiff = ecv - epv + P1_E;
    wire signed [EXP_W+2:0] sabs = (sdiff >= 0) ? sdiff : -sdiff;
    wire [SHW-1:0] shift_mag = (sabs > (W-1)) ? (W-1) : sabs[SHW-1:0];
    wire addend_left = (sdiff >= 0);

    wire prod_zero = (ca == 3'd0) || (cb == 3'd0);
    wire c_zero = (cc == 3'd0);
    wire c_bypass = fma && prod_zero && !c_zero;
    // Exponents beyond the dedicated wide window: the smaller term only
    // contributes inexactness, so use the larger operand directly.
    wire addend_far = fma && !prod_zero && !c_zero &&
                      (sdiff >= (W - (P-1)));
    wire prod_far   = fma && !prod_zero && !c_zero &&
                      (sdiff < -(P-1));
    wire use_addend = fma && !c_zero && !prod_zero && !addend_far && !prod_far;

    wire [2:0] sp_cls;
    wire sp_sign, sp_invalid;
    aq_rvv_fp_special usp(
        .a_cls(ca), .b_cls(cb), .c_cls(cc), .a_sign(sa), .b_sign(sb), .c_sign(sc),
        .a_snan(sna), .b_snan(snb), .c_snan(snc),
        .rm(rm),
        .use_addend(fma), .res_cls(sp_cls), .res_sign(sp_sign), .invalid(sp_invalid));

    wire [P:0] n_sig;
    wire n_guard, n_round, n_sticky, n_zero, n_sign, n_sx, n_cancel;
    wire [CW-1:0] n_exp;
    // 2e35: the significand core registers its adder output internally,
    // so the n_* outputs are valid one cycle after the operand inputs.
    // Everything the post-normalize logic needs from the input cycle
    // crosses the same boundary here.
    aq_rvv_fma_wide #(.W(W), .P(P), .CW(CW), .SHW(SHW)) ufma(
        .clk(clk),
        .prod(prod), .addend({1'b0, mc}), .shift(shift_mag),
        .addend_left(addend_left), .use_addend(use_addend),
        .prod_sign(sa ^ sb), .addend_sign(sc),
        .sig_norm(n_sig), .guard(n_guard), .round_bit(n_round), .sticky(n_sticky),
        .zero(n_zero), .exp_adj(n_exp), .sign(n_sign), .sticky_ext(n_sx),
        .cancel(n_cancel));

    reg  [EXP_W+FRAC_W:0] c_fp_r;
    reg  [2:0]            rm_r;
    reg  [2:0]            sp_cls_r;
    reg                   sp_sign_r, sp_invalid_r;
    reg                   c_bypass_r, addend_far_r, prod_far_r;
    reg                   sa_sb_r, sc_r;
    reg  signed [EXP_W+2:0] epv_r;
    always @(posedge clk) begin
        c_fp_r       <= c_fp;
        rm_r         <= rm;
        sp_cls_r     <= sp_cls;
        sp_sign_r    <= sp_sign;
        sp_invalid_r <= sp_invalid;
        c_bypass_r   <= c_bypass;
        addend_far_r <= addend_far;
        prod_far_r   <= prod_far;
        sa_sb_r      <= sa ^ sb;
        sc_r         <= sc;
        epv_r        <= epv;
    end
    // post-boundary aliases: every consumer below the cut reads the
    // registered control and the (already registered-input) core outputs.
    wire [2:0]             rm2          = rm_r;
    wire [2:0]             sp_cls2      = sp_cls_r;
    wire                   sp_sign2     = sp_sign_r;
    wire                   sp_invalid2  = sp_invalid_r;
    wire                   c_bypass2    = c_bypass_r;
    wire                   addend_far2  = addend_far_r;
    wire                   prod_far2    = prod_far_r;
    wire                   sa_sb2       = sa_sb_r;
    wire                   sc2          = sc_r;
    wire [EXP_W+FRAC_W:0]  c_fp2        = c_fp_r;
    wire signed [EXP_W+2:0] epv2        = epv_r;

    wire signed [EXP_W+2:0] b0 = epv2 - (P1_E <<< 1);
    wire signed [EXP_W+2:0] wadj = epv2 - epv2 + (W-1); // zero-extend of W-1
    wire signed [EXP_W+2:0] eres_n = b0 + wadj - $signed({{(EXP_W+3-CW){1'b0}}, n_exp});
    wire signed [EXP_W+4:0] eres = {{2{eres_n[EXP_W+2]}}, eres_n};

    // normalized P-bit significand, extra normalizer bit as guard
    wire [P-1:0] pack_sig = n_sig[P:1];
    wire         pack_guard = n_sig[0];
    wire         pack_round = n_guard;
    wire         pack_sticky = n_round | n_sticky | n_sx;

    wire [EXP_W+FRAC_W:0] pack_fp;
    wire pack_ovf, pack_uf, pack_nx;
    aq_rvv_fp_pack_grad #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) upk(
        .Eres(eres), .sign(n_sign), .sig(pack_sig),
        .guard(pack_guard), .round_bit(pack_round), .sticky(pack_sticky), .rm(rm2),
        .fp(pack_fp), .ovf(pack_ovf), .uf(pack_uf), .nx(pack_nx));

    wire [EXP_W+FRAC_W:0] qnan = {1'b0, {EXP_W{1'b1}}, 1'b1, {(FRAC_W-1){1'b0}}};
    wire [EXP_W+FRAC_W:0] infb = {sp_sign2, {EXP_W{1'b1}}, {FRAC_W{1'b0}}};
    wire [EXP_W+FRAC_W:0] zerob = {sp_sign2, {EXP_W{1'b0}}, {FRAC_W{1'b0}}};

    //------------------------------------------------------------------
    // Far-path one-ulp correction.
    //
    // When one term is beyond the wide window the dominant term D is
    // exact in the target format, but the tiny nonzero term still moves
    // the correctly rounded result under directed rounding (RTZ with
    // opposite signs, RUP/RDN with a tiny term in their direction), and
    // at an exact tie it breaks the tie in its own sign direction even
    // for nearest rounding.  Magnitude stepping follows the natural bit
    // arithmetic: incrementing maxfloat yields the inf encoding,
    // decrementing the smallest subnormal yields zero.
    //------------------------------------------------------------------
    // addend_far: D = c (exact input), tiny = product, sign sa^sb.
    wire        af_dsign = sc2;
    wire        af_tsign = sa_sb2;
    wire        af_rtz   = (rm2 == 3'b001) && (af_tsign != af_dsign);
    wire        af_rup   = (rm2 == 3'b011) && !af_tsign;
    wire        af_rdn   = (rm2 == 3'b010) &&  af_tsign;
    wire        af_step  = af_rtz | af_rup | af_rdn;
    // rtz steps toward zero (magnitude down); rup toward +inf, rdn
    // toward -inf (magnitude direction depends on the result sign).
    wire        af_magup = af_rup ? !af_dsign :
                           af_rdn ?  af_dsign : 1'b0;
    wire [EXP_W+FRAC_W-1:0] af_mag  = c_fp2[EXP_W+FRAC_W-1:0];
    wire [EXP_W+FRAC_W-1:0] af_mags = af_magup ? (af_mag + {{(EXP_W+FRAC_W-1){1'b0}},1'b1})
                                               : (af_mag - {{(EXP_W+FRAC_W-1){1'b0}},1'b1});
    wire [EXP_W+FRAC_W:0]   af_res  = af_step ? {af_dsign, af_mags} : c_fp2;
    wire        af_ovf   = af_step && af_magup &&
                           (af_mag == {{(EXP_W-1){1'b1}}, 1'b0, {FRAC_W{1'b1}}});

    // prod_far: D = rounded product, tiny = c (sign sc).  Corrections
    // apply only when the product rounding is exact or an exact tie;
    // an inexactly rounded product swallows the tiny term entirely.
    wire        pf_exact  = !pack_guard && !pack_round && !pack_sticky;
    wire        pf_tie    =  pack_guard && !pack_round && !pack_sticky;
    wire        pf_dsign  = n_sign;
    wire        pf_tsign  = sc2;
    wire        pf_rtz    = pf_exact && (rm2 == 3'b001) && (pf_tsign != pf_dsign);
    wire        pf_rup    = pf_exact && (rm2 == 3'b011) && !pf_tsign;
    wire        pf_rdn    = pf_exact && (rm2 == 3'b010) &&  pf_tsign;
    wire        pf_dir    = pf_rtz | pf_rup | pf_rdn;
    wire        pf_dirup  = pf_rup ? !pf_dsign :
                            pf_rdn ?  pf_dsign : 1'b0;
    // exact tie + nearest rounding: the tiny term breaks the tie in its
    // own direction.  base_is_hi tells which neighbor the tie-to-even /
    // away rounding picked: RMM always away (up in magnitude), RNE up
    // only when the truncated lsb is odd.
    wire        pf_near   = (rm2 == 3'b000) || (rm2 == 3'b100);
    wire        pf_basehi = (rm2 == 3'b100) || pack_sig[0];
    wire        pf_tieP   = pf_tie && pf_near && !pf_tsign && !pf_basehi;
    wire        pf_tieN   = pf_tie && pf_near &&  pf_tsign &&  pf_basehi;
    wire        pf_step   = pf_dir | pf_tieP | pf_tieN;
    // tieP steps toward +inf, tieN toward -inf; directed as above.
    wire        pf_stepup = pf_dir ? pf_dirup :
                            pf_tieP ? !pf_dsign :
                            pf_tieN ?  pf_dsign : 1'b0;
    wire [EXP_W+FRAC_W-1:0] pf_mag  = pack_fp[EXP_W+FRAC_W-1:0];
    wire [EXP_W+FRAC_W-1:0] pf_mags = pf_stepup ? (pf_mag + {{(EXP_W+FRAC_W-1){1'b0}},1'b1})
                                                : (pf_mag - {{(EXP_W+FRAC_W-1){1'b0}},1'b1});
    wire [EXP_W+FRAC_W:0]   pf_res  = pf_step ? {pf_dsign, pf_mags} : pack_fp;
    wire        pf_ovf    = pf_step && pf_stepup &&
                            (pf_mag == {{(EXP_W-1){1'b1}}, 1'b0, {FRAC_W{1'b1}}});

    // Exact cancellation produces +0 in every rounding mode except
    // roundTowardNegative; the plain zero-product path keeps the
    // magnitude-winner/product sign.
    wire        zsign = n_cancel ? (rm2 == 3'b010) : n_sign;
    wire [EXP_W+FRAC_W:0] zres = {zsign, {EXP_W{1'b0}}, {FRAC_W{1'b0}}};

    assign result = (sp_cls2 == 3'd4) ? qnan :
                    (sp_cls2 == 3'd3) ? infb :
                    (sp_cls2 == 3'd0) ? zerob :
                    c_bypass2 ? c_fp2 :
                    addend_far2 ? af_res :
                    prod_far2   ? pf_res :
                    n_zero ? zres :
                    pack_fp;

    wire special = (sp_cls2 == 3'd3) || (sp_cls2 == 3'd4) || (sp_cls2 == 3'd0);
    wire bypass  = c_bypass2 || n_zero;
    wire far     = (sp_cls2 == 3'd2) && (addend_far2 || prod_far2);
    // Far paths still overflow/underflow through the base pack rounding
    // (the dominant product may itself be huge/tiny); the step correction
    // only adds the boundary overflow.  The far sum is always inexact, so
    // a result landing subnormal/zero is a tininess-underflow case
    // (detected after rounding: stepping up into the normal range clears
    // it again).
    wire far_ovf = (addend_far2 ? af_ovf : (prod_far2 && pf_ovf)) | pack_ovf;
    wire far_uf  = addend_far2 ? (af_res[EXP_W+FRAC_W-1:FRAC_W] == {EXP_W{1'b0}})
                               : (prod_far2 && pack_uf);
    assign fflags = {sp_invalid2,
                     1'b0,
                     (special || bypass) ? 1'b0 : (far ? far_ovf : pack_ovf),
                     (special || bypass) ? 1'b0 : (far ? far_uf  : pack_uf),
                     far ? 1'b1 : ((special || bypass) ? 1'b0 : pack_nx)};
endmodule
