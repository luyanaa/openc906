//======================================================================
// aq_rvv_fp_fp2int_shared.v -- shared FP to integer element conversion
//
// Consolidates the seven format/width FP->INT conversions into one
// shared datapath:
//   (a) three format adapters (FP16/FP32/FP64): aq_rvv_f2i_adapter
//   (b) a 3:1 source-format mux feeding one format-independent 64-bit
//       core: aq_rvv_f2i_core (left-aligned significand, one rounder)
//   (c) three per-INT_W clips (16/32/64): aq_rvv_f2i_clip
//   and a 3:1 destination-width output mux (zero-extended result).
//
// Semantics match aq_rvv_fp_fp2int exactly (RISC-V FP->INT clipping,
// NaN/+inf -> max positive, -inf -> min signed/zero unsigned, invalid
// suppresses inexact; QEMU-verified).
//======================================================================

//----------------------------------------------------------------------
// (a) Format adapter: unpack element and build left-aligned significand
//----------------------------------------------------------------------
module aq_rvv_f2i_adapter #(
    parameter EXP_W  = 8,
    parameter FRAC_W = 23
)(
    input  [EXP_W+FRAC_W:0] fp,
    output                  sign,
    output reg signed [15:0] E,
    output [63:0]           sigL,
    output                  frac_zero,
    output                  is_zero,
    output                  is_sub,
    output                  is_nan,
    output                  is_inf
);
    localparam integer P    = FRAC_W + 1;
    localparam integer BIAS = (1 << (EXP_W-1)) - 1;
    localparam [15:0] BIAS_U  = BIAS[15:0];
    localparam [15:0] SUB_E_U = 16'd1 - BIAS_U;

    wire sign_w;
    wire [EXP_W-1:0] exp;
    wire [FRAC_W-1:0] frac;
    wire [P-1:0] sig;
    wire [2:0] cls;
    wire is_norm;

    aq_rvv_fp_unpack #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) u_unpack(
        .fp(fp), .sign(sign_w), .exp(exp), .frac(frac), .sig(sig),
        .cls(cls), .is_zero(is_zero), .is_sub(is_sub),
        .is_norm(is_norm), .is_inf(is_inf), .is_nan(is_nan));

    assign sign = sign_w;

    wire signed [15:0] BIAS_S = $signed(BIAS_U);
    wire signed [15:0] SUB_E  = $signed(SUB_E_U);
    wire [15:0] exp16 = {{(16-EXP_W){1'b0}}, exp};
    wire signed [15:0] E_norm = $signed(exp16) - BIAS_S;
    wire signed [15:0] E_sub  = SUB_E;

    always @(*) begin
        E = is_sub ? E_sub : E_norm;
    end

    assign sigL = {sig, {(64-P){1'b0}}};
    assign frac_zero = (frac == {FRAC_W{1'b0}});
endmodule

//----------------------------------------------------------------------
// (b) Format-independent 64-bit core (rounded magnitude + flags)
//----------------------------------------------------------------------
module aq_rvv_f2i_core(
    input  [63:0]             sigL,
    input  signed [15:0]      E,
    input                     frac_zero,
    input                     is_zero,
    input                     is_sub,
    input                     is_nan,
    input                     is_inf,
    input                     sign,
    input  [2:0]              rm,
    output [63:0]             rounded,
    output                    inexact,
    output                    big_ovf
);
    reg [63:0] q;
    reg        guard, sticky;
    reg        big_ovf_r;
    reg [15:0] shift;

    always @(*) begin
        q         = 64'd0;
        guard     = 1'b0;
        sticky    = 1'b0;
        big_ovf_r = 1'b0;
        shift     = 16'd0;
        if (is_zero) begin
            q = 64'd0;
        end else if (is_nan || is_inf) begin
            q = 64'd0;
        end else if (E >= 16'sd64) begin
            big_ovf_r = 1'b1;
        end else if (E >= 16'sd0) begin
            shift = 16'd63 - E;                  // 0 .. 63
            q = sigL >> shift;
            if (shift != 16'd0) begin
                guard = ((sigL >> (shift - 16'd1)) & 64'd1) != 64'd0;
            end
            if (shift >= 16'd2) begin
                sticky = |(sigL & ((64'd1 << (shift - 16'd1)) - 64'd1));
            end
        end else begin
            guard  = (!is_sub) && (E == -16'sd1);
            sticky = !((!is_sub) && (E == -16'sd1) && frac_zero);
        end
    end

    wire inc;
    wire carry_dummy;
    aq_rvv_round_inc u_round(
        .sig(q), .sign(sign), .guard(guard), .round_bit(1'b0),
        .sticky(sticky), .lsb(q[0]), .is_fp(1'b1), .rm(rm), .vxrm(2'b00),
        .inc(inc), .rounded(rounded), .carry(carry_dummy), .inexact(inexact),
        .rod_set());
    assign big_ovf = big_ovf_r;
endmodule

//----------------------------------------------------------------------
// (c) Per-INT_W clip / overflow / flag stage
//----------------------------------------------------------------------
module aq_rvv_f2i_clip #(
    parameter INT_W = 32
)(
    input  [63:0]         rounded,
    input                 inexact,
    input                 sign,
    input                 is_signed,
    input                 is_nan,
    input                 is_inf,
    input                 big_ovf,
    output reg [INT_W-1:0] result,
    output reg [4:0]       fflags
);
    localparam [63:0] MAXU64   = {64{1'b1}} >> (64 - INT_W);
    localparam [63:0] MAXPOS64 = MAXU64 >> 1;
    localparam [63:0] MAXNEG64 = MAXPOS64 + 64'd1;
    localparam [INT_W-1:0] MAXPOS = MAXPOS64[INT_W-1:0];
    localparam [INT_W-1:0] MAXNEG = MAXNEG64[INT_W-1:0];
    localparam [INT_W-1:0] MAXU   = MAXU64[INT_W-1:0];
    localparam [INT_W-1:0] MINNEG = MAXNEG;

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
        fflags = {nv, 3'b000, (inexact & ~nv)};
    end
endmodule

//----------------------------------------------------------------------
// Shared converter: 3 adapters -> 3:1 mux -> 1 core -> 3 clips -> mux
//----------------------------------------------------------------------
module aq_rvv_fp_fp2int_shared (
    input  [63:0] src,       // source FP element, right-aligned in the 64-bit beat
    input         is_signed,
    input  [2:0]  rm,
    input  [1:0]  src_sel,   // 0=FP16, 1=FP32, 2=FP64  (source FP format)
    input  [1:0]  dst_sel,   // 0=INT16, 1=INT32, 2=INT64 (destination integer width)
    output [63:0] result,    // integer value ZERO-EXTENDED to 64 bits
    output [4:0]  fflags
);
    // --- (a) three format adapters ---
    wire        s16, s32, s64;
    wire signed [15:0] e16, e32, e64;
    wire [63:0] sl16, sl32, sl64;
    wire        fz16, fz32, fz64;
    wire        z16, z32, z64;
    wire        sub16, sub32, sub64;
    wire        nan16, nan32, nan64;
    wire        inf16, inf32, inf64;

    aq_rvv_f2i_adapter #(.EXP_W(5), .FRAC_W(10)) u_ad16(
        .fp(src[15:0]), .sign(s16), .E(e16), .sigL(sl16),
        .frac_zero(fz16), .is_zero(z16), .is_sub(sub16),
        .is_nan(nan16), .is_inf(inf16));
    aq_rvv_f2i_adapter #(.EXP_W(8), .FRAC_W(23)) u_ad32(
        .fp(src[31:0]), .sign(s32), .E(e32), .sigL(sl32),
        .frac_zero(fz32), .is_zero(z32), .is_sub(sub32),
        .is_nan(nan32), .is_inf(inf32));
    aq_rvv_f2i_adapter #(.EXP_W(11), .FRAC_W(52)) u_ad64(
        .fp(src[63:0]), .sign(s64), .E(e64), .sigL(sl64),
        .frac_zero(fz64), .is_zero(z64), .is_sub(sub64),
        .is_nan(nan64), .is_inf(inf64));

    // --- 3:1 source-format mux ---
    reg        m_sign, m_frac_zero, m_is_zero, m_is_sub, m_is_nan, m_is_inf;
    reg signed [15:0] m_E;
    reg [63:0] m_sigL;
    always @(*) begin
        case (src_sel)
        2'd0: begin
            m_sign = s16; m_E = e16; m_sigL = sl16; m_frac_zero = fz16;
            m_is_zero = z16; m_is_sub = sub16; m_is_nan = nan16; m_is_inf = inf16;
        end
        2'd1: begin
            m_sign = s32; m_E = e32; m_sigL = sl32; m_frac_zero = fz32;
            m_is_zero = z32; m_is_sub = sub32; m_is_nan = nan32; m_is_inf = inf32;
        end
        default: begin
            m_sign = s64; m_E = e64; m_sigL = sl64; m_frac_zero = fz64;
            m_is_zero = z64; m_is_sub = sub64; m_is_nan = nan64; m_is_inf = inf64;
        end
        endcase
    end

    // --- (b) one shared core ---
    wire [63:0] rounded;
    wire        inexact, big_ovf;
    aq_rvv_f2i_core u_core(
        .sigL(m_sigL), .E(m_E), .frac_zero(m_frac_zero),
        .is_zero(m_is_zero), .is_sub(m_is_sub),
        .is_nan(m_is_nan), .is_inf(m_is_inf), .sign(m_sign), .rm(rm),
        .rounded(rounded), .inexact(inexact), .big_ovf(big_ovf));

    // --- (c) three destination-width clips ---
    wire [15:0] r16; wire [4:0] fl16;
    wire [31:0] r32; wire [4:0] fl32;
    wire [63:0] r64; wire [4:0] fl64;
    aq_rvv_f2i_clip #(.INT_W(16)) u_clip16(
        .rounded(rounded), .inexact(inexact), .sign(m_sign),
        .is_signed(is_signed), .is_nan(m_is_nan), .is_inf(m_is_inf),
        .big_ovf(big_ovf), .result(r16), .fflags(fl16));
    aq_rvv_f2i_clip #(.INT_W(32)) u_clip32(
        .rounded(rounded), .inexact(inexact), .sign(m_sign),
        .is_signed(is_signed), .is_nan(m_is_nan), .is_inf(m_is_inf),
        .big_ovf(big_ovf), .result(r32), .fflags(fl32));
    aq_rvv_f2i_clip #(.INT_W(64)) u_clip64(
        .rounded(rounded), .inexact(inexact), .sign(m_sign),
        .is_signed(is_signed), .is_nan(m_is_nan), .is_inf(m_is_inf),
        .big_ovf(big_ovf), .result(r64), .fflags(fl64));

    // --- 3:1 destination-width mux (zero-extended result) ---
    reg [63:0] result_r;
    reg [4:0]  fflags_r;
    always @(*) begin
        case (dst_sel)
        2'd0: begin result_r = {48'b0, r16}; fflags_r = fl16; end
        2'd1: begin result_r = {32'b0, r32}; fflags_r = fl32; end
        default: begin result_r = r64;       fflags_r = fl64; end
        endcase
    end
    assign result = result_r;
    assign fflags = fflags_r;
endmodule
