//======================================================================
// aq_rvv_fp_unpack.v -- P2v-3b-2b FP32/FP64 unpack/classify
//
// Splits sign/exponent/fraction, forms the P-bit significand (hidden bit
// for normal, zero hidden for subnormal/zero), and classifies:
//   CLS_ZERO=0, CLS_SUB=1, CLS_NORMAL=2, CLS_INF=3, CLS_NAN=4.
//======================================================================
module aq_rvv_fp_unpack #(
    parameter EXP_W  = 8,
    parameter FRAC_W = 23
)(
    input  [EXP_W+FRAC_W:0] fp,
    output                  sign,
    output [EXP_W-1:0]      exp,
    output [FRAC_W-1:0]     frac,
    output reg [FRAC_W:0]   sig,
    output reg [2:0]        cls,
    output reg              is_zero,
    output reg              is_sub,
    output reg              is_norm,
    output reg              is_inf,
    output reg              is_nan
);
    localparam [2:0] CLS_ZERO = 3'd0, CLS_SUB = 3'd1, CLS_NORMAL = 3'd2,
                     CLS_INF = 3'd3, CLS_NAN = 3'd4;

    assign sign = fp[EXP_W+FRAC_W];
    assign exp  = fp[EXP_W+FRAC_W-1:FRAC_W];
    assign frac = fp[FRAC_W-1:0];

    always @(*) begin
        sig     = {1'b0, frac};
        cls     = CLS_NORMAL;
        is_zero = 1'b0;
        is_sub  = 1'b0;
        is_norm = 1'b0;
        is_inf  = 1'b0;
        is_nan  = 1'b0;
        if (exp == {EXP_W{1'b0}}) begin
            if (frac == {FRAC_W{1'b0}}) begin
                cls = CLS_ZERO; is_zero = 1'b1;
            end
            else begin
                cls = CLS_SUB; is_sub = 1'b1;
                sig = {1'b0, frac};
            end
        end
        else if (exp == {EXP_W{1'b1}}) begin
            if (frac == {FRAC_W{1'b0}}) begin
                cls = CLS_INF; is_inf = 1'b1;
            end
            else begin
                cls = CLS_NAN; is_nan = 1'b1;
            end
        end
        else begin
            cls = CLS_NORMAL; is_norm = 1'b1;
            sig = {1'b1, frac};
        end
    end
endmodule
