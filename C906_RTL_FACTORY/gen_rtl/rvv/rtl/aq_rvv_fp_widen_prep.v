//======================================================================
// aq_rvv_fp_widen_prep.v -- exact narrow->wide FP operand prepare
//
// Combinational stage for RVV widening FP FMUL/FMA (vfwmul/vfwmacc
// family).  One instance handles one narrow-format operand element
// (defaults: binary16 -> binary32, or binary32 -> binary64) and produces
// both the exactly widened wide-format value used as the fp_fma_top
// a_fp/b_fp operand, and the bit-level kernel significand operands.
//
// Bit-level contract (must be followed by the engine, R2.3):
//   * a_wide is the EXACT wide-format encoding of a_narrow:
//       - normals   : exponent rebias (+112 for 16->32, +896 for 32->64),
//                     fraction left-aligned (low WFRAC_W-FRAC_W bits zero)
//       - subnormals: normalized first (small LZC), then encoded as a
//                     normal wide value as above; every narrow finite
//                     value is a NORMAL wide value (min fp16 subnormal
//                     2^-24 -> fp32 exp field 103; min fp32 subnormal
//                     2^-149 -> fp64 exp field 874)
//       - +/-0      : wide signed zero
//       - +/-inf    : wide signed infinity
//       - NaN       : canonical positive wide qNaN (sign=0, exp=all-ones,
//                     fraction MSB=1, rest 0).  Note this deliberately
//                     drops sNaN/qNaN payload and sign, so sNaN invalid
//                     detection must look at the narrow input (is_snan).
//   * exp_adj is the narrow-format exponent field after normalization
//     (signed, EXP_W+1 bits): normal = exp_narrow; subnormal nonzero =
//     -leading_zeros(frac) (can be <= 0, e.g. -9 for fp16 min subnormal);
//     zero = 0; inf/nan = all-ones exponent field.  The wide exponent
//     field is exp_adj + (BIAS_wide - BIAS_narrow) for finite values.
//   * sig is the normalized narrow significand in hidden-bit form,
//     FRAC_W+1 bits with the hidden bit at bit FRAC_W:
//       - normal   : {1'b1, frac_narrow}
//       - subnormal: frac_narrow << (leading_zeros+1) (hidden bit 1)
//       - zero/special: 0 (product is ignored by the fp_fma_top special
//                       path when a_wide is zero/inf/nan)
//
// Kernel product geometry:
//   The multiplier tiles can only form narrow-width significand products
//   (11x11 in 16-bit lanes for fp16, 24x24 in 32-bit lanes for fp32), not
//   wide significand products (24x24 / 53x53).  Feed the kernel the two
//   FRAC_W+1-bit `sig` operands.  The raw narrow product sig_a*sig_b is
//   2*(FRAC_W+1) bits and MUST be left-justified into fp_fma_top's
//   2*(WFRAC_W+1)-bit `prod` port by
//       PROD_LSHIFT = 2 * (WFRAC_W - FRAC_W)
//     (26 bits for 16->32, 58 bits for 32->64).
//   With a_fp/b_fp = a_wide/b_wide (wide exponents), fp_fma_top computes
//     value(a*b) = prod_just * 2^(epv - 2*(P_wide-1))
//   and prod_just = (sig_a*sig_b) << 2*(P_wide-P_narrow) gives
//     value(a*b) = (sig_a*sig_b) * 2^(eav_n+ebv_n - 2*(P_narrow-1))
//   which is exactly the product of the narrowed significands valued at
//   the true (wide) exponents.  The wide addend c_fp (vd-old / third
//   source) goes directly into fp_fma_top unchanged.
//======================================================================
module aq_rvv_fp_widen_prep #(
    parameter EXP_W  = 5,    // narrow exponent width
    parameter FRAC_W = 10,   // narrow fraction width
    parameter WEXP_W = 8,    // wide exponent width
    parameter WFRAC_W = 23   // wide fraction width
)(
    input  [EXP_W+FRAC_W:0]       a_narrow,
    output reg [WEXP_W+WFRAC_W:0] a_wide,
    output reg [FRAC_W:0]         sig,
    output reg signed [EXP_W:0]   exp_adj,
    output reg                    sign,
    output reg                    is_zero,
    output reg                    is_sub,
    output reg                    is_inf,
    output reg                    is_nan,
    output reg                    is_snan
);
    localparam integer P_N     = FRAC_W + 1;
    localparam integer BIAS_N  = (1 << (EXP_W-1)) - 1;
    localparam integer BIAS_W  = (1 << (WEXP_W-1)) - 1;
    localparam integer CW      = $clog2(FRAC_W + 1);
    // width of wide-format exponent arithmetic: width-exact constant
    // idiom as in aq_rvv_fp_fma_top (integer localparam, then slice)
    localparam integer WSHIFT_INT = BIAS_W - BIAS_N;
    localparam signed [WEXP_W+1:0] WSHIFT = WSHIFT_INT[WEXP_W+1:0];
    localparam [CW-1:0] FRAC_W_C = FRAC_W;

    reg [EXP_W-1:0]  exp_n;
    reg [FRAC_W-1:0] frac_n;
    reg [FRAC_W:0]   sig_r;
    reg [CW-1:0]     lz;
    reg signed [WEXP_W+1:0] wexp;
    reg [WEXP_W-1:0] wexp_f;
    reg [EXP_W:0]    lz_pad;

    // Leading-zero count of the narrow fraction (MSB is frac_n[FRAC_W-1]).
    // width-exact narrowing of a loop arithmetic result
    function [CW-1:0] lzc_w;
        input [31:0] x;
        lzc_w = x[CW-1:0];
    endfunction

    function [CW-1:0] lzc_frac;
        input [FRAC_W-1:0] x;
        integer i;
        reg found;
        begin
            lzc_frac = FRAC_W_C;
            found = 1'b0;
            for (i = FRAC_W-1; i >= 0; i = i - 1)
                if (!found && x[i]) begin
                    lzc_frac = lzc_w(FRAC_W - 1 - i);
                    found = 1'b1;
                end
        end
    endfunction

    always @(*) begin
        sign   = a_narrow[EXP_W+FRAC_W];
        exp_n  = a_narrow[EXP_W+FRAC_W-1:FRAC_W];
        frac_n = a_narrow[FRAC_W-1:0];
        lz     = lzc_frac(frac_n);

        sig_r    = {(FRAC_W+1){1'b0}};
        exp_adj  = {(EXP_W+1){1'b0}};
        wexp     = {(WEXP_W+2){1'b0}};
        wexp_f   = {WEXP_W{1'b0}};
        lz_pad   = {(EXP_W+1){1'b0}};
        is_zero  = 1'b0;
        is_sub   = 1'b0;
        is_inf   = 1'b0;
        is_nan   = 1'b0;
        is_snan  = 1'b0;
        a_wide   = {(WEXP_W+WFRAC_W+1){1'b0}};

        if (exp_n == {EXP_W{1'b0}}) begin
            if (frac_n == {FRAC_W{1'b0}}) begin
                // signed zero
                is_zero = 1'b1;
                a_wide  = {sign, {(WEXP_W+WFRAC_W){1'b0}}};
            end else begin
                // subnormal: normalize significand, adjust exponent
                is_sub = 1'b1;
                sig_r  = {1'b0, frac_n} << (lz + 1'b1);
                // exp_adj = -lz (EXP_W+1 bits, signed)
                lz_pad = {1'b0, {{(EXP_W-CW){1'b0}}, lz}};
                exp_adj = -$signed(lz_pad);
                wexp   = exp_adj + WSHIFT;
                wexp_f = wexp[WEXP_W-1:0];
                a_wide = {sign, wexp_f, sig_r[FRAC_W-1:0],
                          {(WFRAC_W-FRAC_W){1'b0}}};
            end
        end else if (exp_n == {EXP_W{1'b1}}) begin
            exp_adj = $signed({1'b0, exp_n});
            if (frac_n == {FRAC_W{1'b0}}) begin
                is_inf = 1'b1;
                a_wide = {sign, {WEXP_W{1'b1}}, {WFRAC_W{1'b0}}};
            end else begin
                // canonical wide qNaN (positive, payload dropped)
                is_nan  = 1'b1;
                is_snan = ~frac_n[FRAC_W-1];
                a_wide  = {1'b0, {WEXP_W{1'b1}}, 1'b1,
                           {(WFRAC_W-1){1'b0}}};
            end
        end else begin
            // normal
            sig_r   = {1'b1, frac_n};
            exp_adj = $signed({1'b0, exp_n});
            wexp    = exp_adj + WSHIFT;
            wexp_f  = wexp[WEXP_W-1:0];
            a_wide  = {sign, wexp_f, frac_n,
                       {(WFRAC_W-FRAC_W){1'b0}}};
        end
        sig = sig_r;
    end
endmodule
