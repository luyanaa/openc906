//======================================================================
// aq_rvv_fp_div_top.v -- P2v-4b FP32/FP64 divide exponent/special/pack
//
// The significant quotient/remainder are supplied by the shared
// aq_rvv_divsqrt_core (q = (Ma<<P)/Mb, rem).  This top performs unpack,
// divide special-case resolution, exponent update, normalization to GRS
// and gradual-subnormal pack.  q/rem are W=2P bits; the exact quotient is
// q + rem/Mb, so rem!=0 becomes final sticky.
//======================================================================
module aq_rvv_fp_div_top #(
    parameter EXP_W  = 8,
    parameter FRAC_W = 23
)(
    input  [EXP_W+FRAC_W:0] a_fp,
    input  [EXP_W+FRAC_W:0] b_fp,
    input  [2*(FRAC_W+1)-1:0] q,
    input  [2*(FRAC_W+1)-1:0] rem,
    input  [2:0] rm,
    output [EXP_W+FRAC_W:0] result,
    output [4:0] fflags
);
    localparam integer P = FRAC_W + 1;
    localparam integer W = 2*P;
    localparam integer BIAS = (1 << (EXP_W-1)) - 1;
    localparam integer EZERO_I = 1 - BIAS;
    localparam integer PM1_I = P;
    localparam integer WADJ_I = W - 1;
    localparam integer WPM_I = W - P;
    localparam [EXP_W-1:0] EMAX = {EXP_W{1'b1}} - 1'b1;
    localparam [EXP_W:0] EZERO_U = EZERO_I[EXP_W:0];
    localparam signed [EXP_W:0] BIAS_S = BIAS[EXP_W:0];
    localparam signed [EXP_W:0] EZERO_S = $signed(EZERO_U);
    localparam [7:0] WPM_U = WPM_I[7:0];

    wire sa,sb;
    wire [EXP_W-1:0] ea_f, eb_f;
    wire [FRAC_W-1:0] fa, fb;
    wire [P-1:0] ma, mb;
    wire [2:0] ca, cb;
    wire za,suba,na,ia,qa, zb,subb,nb,ib,qb;
    wire sna = qa & ~fa[FRAC_W-1];
    wire snb = qb & ~fb[FRAC_W-1];
    aq_rvv_fp_unpack #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) ua(
        .fp(a_fp), .sign(sa), .exp(ea_f), .frac(fa), .sig(ma), .cls(ca),
        .is_zero(za), .is_sub(suba), .is_norm(na), .is_inf(ia), .is_nan(qa));
    aq_rvv_fp_unpack #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) ub(
        .fp(b_fp), .sign(sb), .exp(eb_f), .frac(fb), .sig(mb), .cls(cb),
        .is_zero(zb), .is_sub(subb), .is_norm(nb), .is_inf(ib), .is_nan(qb));

    wire signed [EXP_W+3:0] ea_s = $signed({3'b0, ea_f});
    wire signed [EXP_W+3:0] eb_s = $signed({3'b0, eb_f});
    wire signed [EXP_W+3:0] BIAS_SW = BIAS_S;
    wire signed [EXP_W+3:0] EZERO_SW = EZERO_S;
    wire signed [EXP_W+3:0] eav = (ea_f == {EXP_W{1'b0}}) ? EZERO_SW : (ea_s - BIAS_SW);
    wire signed [EXP_W+3:0] ebv = (eb_f == {EXP_W{1'b0}}) ? EZERO_SW : (eb_s - BIAS_SW);

    // The shared divider is fed normalized significands so the quotient
    // has P or P+1 bits for every finite input (including subnormal
    // operands).  Account for the normalization in the exponents.
    function [5:0] lzc_p;
        input [P-1:0] x;
        integer i;
        reg found;
        begin
            lzc_p = P[5:0];
            found = 1'b0;
            for (i = P-1; i >= 0; i = i - 1)
                if (!found && x[i]) begin
                    lzc_p = P[5:0] - 6'd1 - i[5:0];
                    found = 1'b1;
                end
        end
    endfunction
    wire [5:0] lza = suba ? lzc_p(ma) : 6'd0;
    wire [5:0] lzb = subb ? lzc_p(mb) : 6'd0;
    wire signed [EXP_W+3:0] lza_s = $signed({{(EXP_W-2){1'b0}}, lza});
    wire signed [EXP_W+3:0] lzb_s = $signed({{(EXP_W-2){1'b0}}, lzb});
    wire signed [EXP_W+3:0] eav_adj = eav - lza_s;
    wire signed [EXP_W+3:0] ebv_adj = ebv - lzb_s;

    // special resolution
    reg [2:0] sp_cls;
    reg sp_sign, sp_invalid, sp_divzero;
    always @(*) begin
        sp_cls = 3'd2; sp_sign = sa ^ sb; sp_invalid = 1'b0; sp_divzero = 1'b0;
        if (ca == 3'd4 || cb == 3'd4) begin
            sp_cls = 3'd4; sp_sign = 1'b0;
            sp_invalid = sna | snb;
        end
        else if ((ca == 3'd0 && cb == 3'd0) || (ca == 3'd3 && cb == 3'd3)) begin
            sp_cls = 3'd4; sp_sign = 1'b0; sp_invalid = 1'b1;
        end
        else if (cb == 3'd0) begin
            if (ca == 3'd3) begin sp_cls = 3'd3; sp_sign = sa ^ sb; end
            else if (ca == 3'd0) begin sp_cls = 3'd4; sp_sign = 0; sp_invalid = 1'b1; end
            else begin sp_cls = 3'd3; sp_sign = sa ^ sb; sp_divzero = 1'b1; end
        end
        else if (cb == 3'd3) begin
            sp_cls = 3'd0; sp_sign = sa ^ sb;
        end
        else if (ca == 3'd3) begin
            sp_cls = 3'd3; sp_sign = sa ^ sb;
        end
        else if (ca == 3'd0) begin
            sp_cls = 3'd0; sp_sign = sa ^ sb;
        end
        else begin
            sp_cls = 3'd2; sp_sign = sa ^ sb;
        end
    end

    // normalize q
    wire [P:0] n_sig;
    wire n_guard, n_round, n_sticky, n_zero, n_sx;
    wire [7:0] n_exp;
    aq_rvv_norm_wide #(.W(W), .P(P), .CW(8), .SHW(8)) unorm(
        .sig(q), .mode(1'b0), .sig_norm(n_sig), .guard(n_guard),
        .round_bit(n_round), .sticky(n_sticky), .zero(n_zero), .exp_adj(n_exp));

    // The integer quotient can fill exactly P bits (exp_adj == W-P).  In
    // that case the normalizer has no quotient bit below the result LSB,
    // so the remainder fraction supplies guard/round/sticky.  With P+1
    // quotient bits the low quotient bit is guard and rem is sticky.
    wire [W:0] mb_w1 = {{(W-P+1){1'b0}}, mb};
    wire [W+1:0] mb_w2 = {{(W-P+2){1'b0}}, mb};
    wire [W:0] rem2 = {rem,1'b0};
    wire rem_guard = (rem2 >= mb_w1);
    wire [W:0] rem_r = rem_guard ? (rem2 - mb_w1) : rem2;
    wire [W+1:0] rem4 = {rem_r,1'b0};
    wire rem_round = (rem4 >= mb_w2);
    wire [W+1:0] rem_r2 = rem_round ? (rem4 - mb_w2) : rem4;
    wire rem_sticky = |rem_r2;
    wire q_full_p = (n_exp == WPM_U);

    wire [P-1:0] pack_sig = n_sig[P:1];
    wire pack_guard = q_full_p ? rem_guard : n_sig[0];
    wire pack_round = q_full_p ? rem_round : n_guard;
    wire pack_sticky = q_full_p ? rem_sticky : (n_round | n_sticky | (|rem));

    wire signed [EXP_W+3:0] P_S = $signed(PM1_I[EXP_W+3:0]);
    wire signed [EXP_W+3:0] b0 = eav_adj - ebv_adj - P_S;
    wire signed [EXP_W+4:0] WADJ_S = $signed(WADJ_I[EXP_W+4:0]);
    wire signed [EXP_W+4:0] b0_ext = {{1{b0[EXP_W+3]}}, b0};
    wire signed [EXP_W+4:0] nexp_s = $signed({{(EXP_W+5-8){1'b0}}, n_exp});
    wire signed [EXP_W+4:0] eres = b0_ext + WADJ_S - nexp_s;

    wire [EXP_W+FRAC_W:0] pack_fp;
    wire pack_ovf, pack_uf, pack_nx;
    aq_rvv_fp_pack_grad #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) upk(
        .Eres(eres), .sign(sp_sign), .sig(pack_sig),
        .guard(pack_guard), .round_bit(pack_round), .sticky(pack_sticky), .rm(rm),
        .fp(pack_fp), .ovf(pack_ovf), .uf(pack_uf), .nx(pack_nx));

    wire [EXP_W+FRAC_W:0] qnan = {1'b0, {EXP_W{1'b1}}, 1'b1, {(FRAC_W-1){1'b0}}};
    wire [EXP_W+FRAC_W:0] infb = {sp_sign, {EXP_W{1'b1}}, {FRAC_W{1'b0}}};
    wire [EXP_W+FRAC_W:0] zerob = {sp_sign, {EXP_W{1'b0}}, {FRAC_W{1'b0}}};

    assign result = (sp_cls == 3'd4) ? qnan :
                    (sp_cls == 3'd3) ? infb :
                    (sp_cls == 3'd0) ? zerob :
                    pack_fp;

    assign fflags = {(sp_cls == 3'd2) ? pack_nx  : 1'b0,
                     (sp_cls == 3'd2) ? pack_uf  : 1'b0,
                     (sp_cls == 3'd2) ? pack_ovf : 1'b0,
                     sp_divzero, sp_invalid};
endmodule
