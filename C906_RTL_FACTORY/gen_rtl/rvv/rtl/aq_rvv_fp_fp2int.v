//======================================================================
// aq_rvv_fp_fp2int.v -- vector FP to integer element conversion
//
// Converts an IEEE FP element (EXP_W/FRAC_W) to an INT_W-bit signed or
// unsigned integer using rm (or RTZ when the instruction is .rtz).
// Special values and out-of-range results clip per RISC-V: NaN and +inf
// to the maximum positive value, -inf to the minimum signed/zero unsigned;
// invalid suppresses inexact (QEMU-verified).
//======================================================================
module aq_rvv_fp_fp2int #(
    parameter EXP_W  = 8,
    parameter FRAC_W = 23,
    parameter INT_W  = 32
)(
    input  [EXP_W+FRAC_W:0] a_fp,
    input                   is_signed,
    input  [2:0]            rm,
    output reg [INT_W-1:0]  result,
    output reg [4:0]        fflags
);
    localparam integer P    = FRAC_W + 1;
    localparam integer BIAS = (1 << (EXP_W-1)) - 1;
    localparam [15:0] BIAS_U = BIAS[15:0];
    localparam [15:0] SUB_E_U = 16'd1 - BIAS_U;
    localparam [63:0] MAXU64 = {64{1'b1}} >> (64 - INT_W);
    localparam [63:0] MAXPOS64 = MAXU64 >> 1;
    localparam [63:0] MAXNEG64 = MAXPOS64 + 64'd1;
    localparam [INT_W-1:0] MAXPOS = MAXPOS64[INT_W-1:0];
    localparam [INT_W-1:0] MAXNEG = MAXNEG64[INT_W-1:0];
    localparam [INT_W-1:0] MAXU   = MAXU64[INT_W-1:0];
    localparam [INT_W-1:0] MINNEG = MAXNEG;

    wire sign;
    wire [EXP_W-1:0] exp;
    wire [FRAC_W-1:0] frac;
    wire [P-1:0] sig;
    wire [2:0] cls;
    wire is_zero, is_sub, is_norm, is_inf, is_nan;
    aq_rvv_fp_unpack #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) u_unpack(
        .fp(a_fp), .sign(sign), .exp(exp), .frac(frac), .sig(sig),
        .cls(cls), .is_zero(is_zero), .is_sub(is_sub),
        .is_norm(is_norm), .is_inf(is_inf), .is_nan(is_nan));

    wire signed [15:0] BIAS_S = $signed(BIAS_U);
    wire signed [15:0] SUB_E  = $signed(SUB_E_U);
    wire [15:0] exp16 = {{(16-EXP_W){1'b0}}, exp};
    wire signed [15:0] E_norm = $signed(exp16) - BIAS_S;
    wire signed [15:0] E_sub  = SUB_E;
    wire signed [15:0] E = is_sub ? E_sub : E_norm;
    wire [63:0] sig64 = {{(64-P){1'b0}}, sig};
    wire frac_zero = (frac == {FRAC_W{1'b0}});

    reg [63:0] q;
    reg        guard, sticky;
    reg        big_ovf;
    reg [63:0] mask;
    reg [15:0] sh;
    always @(*) begin
        q = 64'd0;
        guard = 1'b0;
        sticky = 1'b0;
        big_ovf = 1'b0;
        mask = 64'd0;
        sh = 16'd0;
        if (is_zero) begin
            q = 64'd0;
        end else if (is_nan || is_inf) begin
            q = 64'd0;
        end else if (E < 16'sd0) begin
            guard = (!is_sub) && (E == -16'sd1);
            sticky = !((!is_sub) && (E == -16'sd1) && frac_zero);
        end else if (E >= 16'sd64) begin
            big_ovf = 1'b1;
        end else if (E >= FRAC_W) begin
            sh = E - FRAC_W;
            q = sig64 << sh;
        end else begin
            sh = FRAC_W - E;                  // 1 .. FRAC_W
            q = sig64 >> sh;
            guard = ((sig64 >> (sh - 16'd1)) & 64'd1) != 64'd0;
            mask = (64'd1 << (sh - 16'd1)) - 64'd1;
            sticky = |(sig64 & mask);
        end
    end

    wire signed [63:0] dummy_signed = 64'sd0;
    wire inc, inexact;
    wire [63:0] rounded;
    aq_rvv_round_inc u_round(
        .sig(q), .sign(sign), .guard(guard), .round_bit(1'b0),
        .sticky(sticky), .lsb(q[0]), .is_fp(1'b1), .rm(rm), .vxrm(2'b00),
        .inc(inc), .rounded(rounded), .carry(), .inexact(inexact), .rod_set());

    wire [63:0] neg_rounded = ~rounded + 64'd1;
    reg nv;
    always @(*) begin
        result = {INT_W{1'b0}};
        nv = 1'b0;
        if (is_nan) begin
            nv = 1'b1;
            result = is_signed ? MAXPOS : MAXU;
        end else if (is_inf) begin
            nv = 1'b1;
            if (!sign) result = is_signed ? MAXPOS : MAXU;
            else       result = is_signed ? MINNEG : {INT_W{1'b0}};
        end else if (big_ovf) begin
            nv = 1'b1;
            if (!sign) result = is_signed ? MAXPOS : MAXU;
            else       result = is_signed ? MINNEG : {INT_W{1'b0}};
        end else if (is_signed) begin
            if (!sign) begin
                if (rounded > MAXPOS64) begin
                    nv = 1'b1; result = MAXPOS;
                end else result = rounded[INT_W-1:0];
            end else begin
                if (rounded > MAXNEG64) begin
                    nv = 1'b1; result = MINNEG;
                end else result = neg_rounded[INT_W-1:0];
            end
        end else begin
            if (sign) begin
                if (rounded != 64'd0) begin
                    nv = 1'b1; result = {INT_W{1'b0}};
                end else result = {INT_W{1'b0}};
            end else begin
                if ((rounded & ~MAXU64) != 64'd0) begin
                    nv = 1'b1; result = MAXU;
                end else result = rounded[INT_W-1:0];
            end
        end
        fflags = {nv, 1'b0, 1'b0, 1'b0, (inexact & ~nv)};
    end
endmodule
