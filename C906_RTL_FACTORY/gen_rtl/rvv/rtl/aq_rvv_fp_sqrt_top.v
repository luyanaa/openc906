//======================================================================
// aq_rvv_fp_sqrt_top.v -- P2v-4b FP32/FP64 square-root exponent/special/pack
//
// The core supplies root = floor(sqrt(ma << (P + (P&1) + scale))) and the
// exact remainder.  scale = (Ea-(P-1))&1 makes the sqrt exponent integral.
// This top chooses the same radicand scale, normalizes root to GRS, applies
// the exponent and packs, including gradual underflow and special cases.
//======================================================================
module aq_rvv_fp_sqrt_top #(
    parameter EXP_W  = 8,
    parameter FRAC_W = 23
)(
    input  [EXP_W+FRAC_W:0] a_fp,
    input  [2*(FRAC_W+1)+1:0] root,
    input  [2*(FRAC_W+1)+1:0] rem,
    input  [2:0] rm,
    output [EXP_W+FRAC_W:0] result,
    output [4:0] fflags
);
    localparam integer P = FRAC_W + 1;
    localparam integer W = 2*P + 2;
    localparam integer BIAS = (1 << (EXP_W-1)) - 1;

    wire sa;
    wire [EXP_W-1:0] ea_f;
    wire [FRAC_W-1:0] fa;
    wire [P-1:0] ma;
    wire [2:0] ca;
    wire za,suba,na,ia,qa;
    aq_rvv_fp_unpack #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) ua(
        .fp(a_fp), .sign(sa), .exp(ea_f), .frac(fa), .sig(ma), .cls(ca),
        .is_zero(za), .is_sub(suba), .is_norm(na), .is_inf(ia), .is_nan(qa));

    wire signed [EXP_W:0] eav = (ea_f == {EXP_W{1'b0}}) ? (1-BIAS) : ($signed({1'b0,ea_f}) - BIAS);
    // Normalize a subnormal significand to the hidden bit; eav is adjusted by
    // the leading-zero count so the radicand always supplies a full root.
    reg [5:0] lz;
    integer li;
    always @(*) begin
        lz = P;
        for (li=0; li<P; li=li+1) if (ma[li]) lz = P-1-li;
    end
    wire signed [EXP_W:0] eav_adj = eav - $signed({1'b0,lz});
    wire signed [EXP_W:0] t = eav_adj - (P-1);
    localparam s = P % 2;
    wire scale = t[0];
    wire signed [EXP_W+3:0] t_ext = t;
    wire signed [EXP_W+3:0] scale_ext = scale;
    wire signed [EXP_W+3:0] shift_ext = P + s;
    wire signed [EXP_W+3:0] kexp = (t_ext - scale_ext - shift_ext) >>> 1;

    // special
    reg [2:0] sp_cls;
    reg sp_sign, sp_invalid;
    always @(*) begin
        sp_cls = 3'd2; sp_sign = 1'b0; sp_invalid = 1'b0;
        if (ca == 3'd4) begin sp_cls = 3'd4; end
        else if (ca == 3'd0) begin
            sp_cls = 3'd0; sp_sign = sa;
        end
        else if (sa) begin
            sp_cls = 3'd4; sp_sign = 1'b0; sp_invalid = 1'b1;
        end
        else if (ca == 3'd3) begin
            sp_cls = 3'd3;
        end
        else begin
            sp_cls = 3'd2;
        end
    end

    wire [P:0] n_sig;
    wire n_guard, n_round, n_sticky, n_zero, n_sx;
    wire [7:0] n_exp;
    aq_rvv_norm_wide #(.W(W), .P(P), .CW(8), .SHW(8)) unorm(
        .sig(root), .mode(1'b0), .sig_norm(n_sig), .guard(n_guard),
        .round_bit(n_round), .sticky(n_sticky), .zero(n_zero), .exp_adj(n_exp));

    wire [P-1:0] pack_sig = n_sig[P:1];
    // sqrt(rad) = root + rem/(sqrt(rad)+root).  When the root fills exactly
    // P bits the fractional part supplies guard/sticky (root bit length P;
    // exp_adj == W-P).  When root has P+1 bits its LSB is the guard.
    wire root_full_p = (n_exp == (W-P));
    wire pack_guard = root_full_p ? (rem > {{(W-P){1'b0}},root[P-1:0]}) : n_sig[0];
    wire pack_round = root_full_p ? 1'b0 : n_guard;
    wire pack_sticky = root_full_p ? (|rem) : (n_round | n_sticky | (|rem));
    wire signed [EXP_W+4:0] eres = kexp + (W-1) - $signed({1'b0,n_exp});

    wire [EXP_W+FRAC_W:0] pack_fp;
    wire pack_ovf, pack_uf, pack_nx;
    aq_rvv_fp_pack_grad #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) upk(
        .Eres(eres), .sign(1'b0), .sig(pack_sig),
        .guard(pack_guard), .round_bit(pack_round), .sticky(pack_sticky), .rm(rm),
        .fp(pack_fp), .ovf(pack_ovf), .uf(pack_uf), .nx(pack_nx));

    wire [EXP_W+FRAC_W:0] qnan = {1'b0, {EXP_W{1'b1}}, 1'b1, {(FRAC_W-1){1'b0}}};
    wire [EXP_W+FRAC_W:0] infb = {1'b0, {EXP_W{1'b1}}, {FRAC_W{1'b0}}};
    wire [EXP_W+FRAC_W:0] zerob = {sp_sign, {EXP_W{1'b0}}, {FRAC_W{1'b0}}};

    assign result = (sp_cls == 3'd4) ? qnan :
                    (sp_cls == 3'd3) ? infb :
                    (sp_cls == 3'd0) ? zerob :
                    pack_fp;

    assign fflags = {(sp_cls == 3'd2) ? pack_nx : 1'b0,
                     (sp_cls == 3'd2) ? pack_uf : 1'b0,
                     1'b0,
                     1'b0, sp_invalid};
endmodule
