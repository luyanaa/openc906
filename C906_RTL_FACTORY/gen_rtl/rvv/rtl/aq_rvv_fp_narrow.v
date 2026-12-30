//======================================================================
// aq_rvv_fp_narrow.v -- vector FP narrowing conversion (2*SEW -> SEW)
//
// Converts source IEEE FP (EW_S/FR_S) to narrower dest (EW_D/FR_D),
// both finite normals and subnormals.  The source is normalized to its
// full significand, the target-precision significand/GRS is extracted,
// and aq_rvv_fp_pack_grad performs the single target rounding (normal,
// gradual underflow and overflow).  rod selects round-to-odd, which
// truncates then forces the result LSB to 1 when inexact.
// NaN becomes canonical positive qNaN; sNaN raises NV.
//======================================================================
module aq_rvv_fp_narrow #(
    parameter EW_S = 8,
    parameter FR_S = 23,
    parameter EW_D = 5,
    parameter FR_D = 10
)(
    input  [EW_S+FR_S:0]  a_fp,
    input  [2:0]          rm,
    input                 rod,
    output [EW_D+FR_D:0]  result,
    output [4:0]          fflags
);
    localparam integer P_S = FR_S + 1;
    localparam integer P_D = FR_D + 1;
    localparam integer DELTA = FR_S - FR_D;
    localparam integer W_D = EW_D + FR_D + 1;
    localparam integer BIAS_S = (1 << (EW_S-1)) - 1;
    localparam integer EW_D_E = EW_D + 5;

    wire sign;
    wire [EW_S-1:0] exp_s;
    wire [FR_S-1:0] frac_s;
    wire [P_S-1:0]  sig_s;
    wire [2:0] cls_s;
    wire z_s, sub_s, norm_s, inf_s, nan_s;
    aq_rvv_fp_unpack #(.EXP_W(EW_S), .FRAC_W(FR_S)) u_unpack(
        .fp(a_fp), .sign(sign), .exp(exp_s), .frac(frac_s), .sig(sig_s),
        .cls(cls_s), .is_zero(z_s), .is_sub(sub_s), .is_norm(norm_s),
        .is_inf(inf_s), .is_nan(nan_s));
    wire snan_s = nan_s & ~frac_s[FR_S-1];

    function [5:0] lzc_f;
        input [FR_S-1:0] x;
        integer i;
        reg found;
        begin
            lzc_f = FR_S[5:0];
            found = 1'b0;
            for (i = FR_S-1; i >= 0; i = i - 1)
                if (!found && x[i]) begin
                    lzc_f = FR_S[5:0] - 6'd1 - i[5:0];
                    found = 1'b1;
                end
        end
    endfunction
    wire [5:0] lz_s = lzc_f(frac_s);

    reg [P_S-1:0] sig_norm;
    always @(*) begin
        if (sub_s)
            sig_norm = {1'b0, frac_s} << (lz_s + 6'd1);
        else
            sig_norm = sig_s;
    end

    // Source true unbiased exponent in a 16-bit signed window.
    localparam [15:0] BIAS_U = BIAS_S[15:0];
    localparam [15:0] SUB_E_U = 16'd1 - BIAS_U;
    wire signed [15:0] BIAS_SW = $signed(BIAS_U);
    wire signed [15:0] SUB_ESW = $signed(SUB_E_U);
    wire [15:0] exp_s16 = {{(16-EW_S){1'b0}}, exp_s};
    wire signed [15:0] e_norm = $signed(exp_s16) - BIAS_SW;
    wire signed [15:0] e_sub  = SUB_ESW - $signed({10'd0, lz_s});
    wire signed [15:0] e_true = sub_s ? e_sub : e_norm;

    wire [P_D-1:0] sig_d = sig_norm[P_S-1 -: P_D];
    wire guard_r = sig_norm[DELTA-1];
    wire rnd_r   = sig_norm[DELTA-2];
    wire sticky_r = |sig_norm[DELTA-3:0];
    wire signed [EW_D_E-1:0] eres_d = e_true[EW_D_E-1:0];
    wire [2:0] rm_pack = rod ? 3'b001 : rm;

    wire [W_D-1:0] pack_fp;
    wire pack_ovf, pack_uf, pack_nx;
    aq_rvv_fp_pack_grad #(.EXP_W(EW_D), .FRAC_W(FR_D)) u_pack(
        .Eres(eres_d), .sign(sign), .sig(sig_d),
        .guard(guard_r), .round_bit(rnd_r), .sticky(sticky_r),
        .rm(rm_pack), .fp(pack_fp), .ovf(pack_ovf), .uf(pack_uf),
        .nx(pack_nx));

    wire [W_D-1:0] rod_fp = {pack_fp[W_D-1:1],
                             pack_fp[0] | pack_nx};
    wire [W_D-1:0] fin_fp = rod ? rod_fp : pack_fp;

    wire [W_D-1:0] qnan_d = {1'b0, {EW_D{1'b1}}, 1'b1,
                             {(FR_D-1){1'b0}}};
    wire [W_D-1:0] inf_d  = {sign, {EW_D{1'b1}}, {FR_D{1'b0}}};
    wire [W_D-1:0] zero_d = {sign, {EW_D{1'b0}}, {FR_D{1'b0}}};

    assign result = nan_s ? qnan_d :
                    inf_s ? inf_d :
                    z_s   ? zero_d : fin_fp;
    assign fflags = nan_s ? {snan_s, 4'b0} :
                    (inf_s || z_s) ? 5'b0 :
                    {1'b0, 1'b0, pack_ovf, pack_uf, pack_nx};
endmodule
