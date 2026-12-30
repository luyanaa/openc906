//======================================================================
// aq_rvv_fp_class.v -- vfclass.v element classify (RVV 1.0 bit mask)
//======================================================================
module aq_rvv_fp_class #(
    parameter EXP_W  = 8,
    parameter FRAC_W = 23
)(
    input  [EXP_W+FRAC_W:0] a_fp,
    output reg [9:0]        cls
);
    wire s, z, sub, norm, inf, nan;
    wire [EXP_W-1:0] e;
    wire [FRAC_W-1:0] f;
    wire [FRAC_W:0] sig;
    wire [2:0] c;
    aq_rvv_fp_unpack #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) u(
        .fp(a_fp), .sign(s), .exp(e), .frac(f), .sig(sig), .cls(c),
        .is_zero(z), .is_sub(sub), .is_norm(norm), .is_inf(inf), .is_nan(nan));
    always @(*) begin
        cls = 10'b0;
        if (nan) begin
            if (f[FRAC_W-1]) cls[9] = 1'b1;  // quiet NaN
            else             cls[8] = 1'b1;  // signaling NaN
        end else if (inf) cls[s ? 0 : 7] = 1'b1;
        else if (z) cls[s ? 3 : 4] = 1'b1;
        else if (sub) cls[s ? 2 : 5] = 1'b1;
        else cls[s ? 1 : 6] = 1'b1;
    end
endmodule
