//======================================================================
// aq_rvv_fp_special.v -- P2v-3b-2b FMA special-case resolver
//
// Classes: 0=zero, 1=subnormal, 2=normal, 3=inf, 4=nan.
// Resolves NaN/Inf/zero product and addend combinations before the
// finite exponent/significand path; the result class/sign/invalid flag
// is then consumed by the FP FMA top.
//======================================================================
module aq_rvv_fp_special(
    input  [2:0] a_cls, b_cls, c_cls,
    input        a_sign, b_sign, c_sign,
    input        a_snan, b_snan, c_snan,
    input  [2:0] rm,
    input        use_addend,
    output reg [2:0] res_cls,
    output reg       res_sign,
    output reg       invalid
);
    localparam [2:0] C_ZERO=3'd0, C_SUB=3'd1, C_NORM=3'd2, C_INF=3'd3, C_NAN=3'd4;

    wire prod_inf = (a_cls == C_INF) || (b_cls == C_INF);
    wire prod_zero = (a_cls == C_ZERO) || (b_cls == C_ZERO);
    wire prod_sign = a_sign ^ b_sign;

    // Signaling NaN inputs raise NV independently of any other invalid
    // operation (0*inf, inf-inf), matching the legacy scalar unit and
    // IEEE 754-2008 section 7.2; a c signaling NaN counts only for fused
    // operations that actually use the addend.
    wire snan_in = a_snan | b_snan | (use_addend & c_snan);

    always @(*) begin
        res_cls = C_NORM;
        res_sign = prod_sign;
        invalid = 1'b0;

        if (a_cls == C_NAN || b_cls == C_NAN ||
            (use_addend && c_cls == C_NAN)) begin
            res_cls = C_NAN; res_sign = 1'b0;
            invalid = snan_in |
                      ((a_cls == C_INF && b_cls == C_ZERO) |
                       (a_cls == C_ZERO && b_cls == C_INF)) |
                      (prod_inf & use_addend & (c_cls == C_INF) &
                       (prod_sign != c_sign));
        end
        else if ((a_cls == C_INF && b_cls == C_ZERO) ||
                 (a_cls == C_ZERO && b_cls == C_INF)) begin
            res_cls = C_NAN; res_sign = 1'b0; invalid = 1'b1;
        end
        else if (prod_inf) begin
            if (use_addend && c_cls == C_INF && (prod_sign != c_sign)) begin
                res_cls = C_NAN; res_sign = 1'b0; invalid = 1'b1;
            end
            else begin
                res_cls = C_INF; res_sign = prod_sign;
            end
        end
        else if (use_addend && c_cls == C_INF) begin
            res_cls = C_INF; res_sign = c_sign;
        end
        else if (prod_zero) begin
            if (use_addend && c_cls != C_ZERO) begin
                res_cls = c_cls; res_sign = c_sign;
            end
            else begin
                // product zero and addend zero (or no addend): the
                // zero-product sign is the product sign, but summing
                // opposite-sign zeros follows the exact-cancellation
                // rule +0 / -0 only under roundTowardNegative.
                res_cls = C_ZERO;
                res_sign = (use_addend && c_cls == C_ZERO &&
                            c_sign != prod_sign) ? (rm == 3'b010)
                                                 : prod_sign;
            end
        end
        else if (use_addend && c_cls == C_ZERO) begin
            res_cls = C_NORM; res_sign = prod_sign;
        end
        else begin
            res_cls = C_NORM; res_sign = prod_sign;
        end
    end
endmodule
