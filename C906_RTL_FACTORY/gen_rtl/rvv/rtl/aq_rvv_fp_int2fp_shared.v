//======================================================================
// aq_rvv_fp_int2fp_shared.v -- shared integer to vector FP converter
//
// Consolidates the seven per-(SW, FP-format) aq_rvv_fp_int2fp instances
// into ONE shared 64-bit negator, ONE shared aq_rvv_norm_wide
// (W=64, P=53) and THREE per-destination-format aq_rvv_fp_pack_grad
// instances fed by slices of the shared normalized stream.  result is
// zero-extended from the selected destination FP format width.
//======================================================================
module aq_rvv_fp_int2fp_shared (
    input  [63:0] src,          // source integer, right-aligned in the beat
    input         is_signed,
    input  [2:0]  rm,
    input  [1:0]  src_sel,      // 0=SW16, 1=SW32, 2=SW64
    input  [1:0]  dst_sel,      // 0=FP16, 1=FP32, 2=FP64
    output [63:0] result,       // FP result zero-extended to 64 bits
    output [4:0]  fflags
);

    //------------------------------------------------------------------------
    // Source-width extension and ONE shared 64-bit negator
    //------------------------------------------------------------------------
    reg  [63:0] x_ext;
    reg         sign_bit;
    always @(*) begin
        case (src_sel)
        2'd0: begin
            if (is_signed) x_ext = {{48{src[15]}}, src[15:0]};
            else           x_ext = {48'd0, src[15:0]};
            sign_bit = src[15];
        end
        2'd1: begin
            if (is_signed) x_ext = {{32{src[31]}}, src[31:0]};
            else           x_ext = {32'd0, src[31:0]};
            sign_bit = src[31];
        end
        default: begin
            x_ext    = src;
            sign_bit = src[63];
        end
        endcase
    end
    wire        sign     = is_signed & sign_bit;
    wire [63:0] mag      = sign ? (~x_ext + 64'd1) : x_ext;
    wire        mag_zero = (mag == 64'd0);

    //------------------------------------------------------------------------
    // ONE shared normalizer, widest precision P=53
    //------------------------------------------------------------------------
    wire [53:0] n_sig;
    wire        n_guard, n_round, n_sticky, n_zero;
    wire [7:0]  n_exp;
    aq_rvv_norm_wide #(.W(64), .P(53), .CW(8), .SHW(8)) u_norm(
        .sig(mag), .mode(1'b0), .sig_norm(n_sig), .guard(n_guard),
        .round_bit(n_round), .sticky(n_sticky), .zero(n_zero),
        .exp_adj(n_exp));

    wire [7:0] eres8 = 8'd63 - n_exp;

    //------------------------------------------------------------------------
    // Destination FP16: EXP_W=5, FRAC_W=10, P=11
    //------------------------------------------------------------------------
    wire [10:0] sig16    = n_sig[53:43];
    wire        guard16  = n_sig[42];
    wire        round16  = n_sig[41];
    wire        sticky16 = (|n_sig[40:0]) | n_guard | n_round | n_sticky;
    wire signed [9:0] eres16 = $signed({2'b00, eres8});
    wire [15:0] p_fp16;
    wire        p_ovf16, p_uf16, p_nx16;
    aq_rvv_fp_pack_grad #(.EXP_W(5), .FRAC_W(10)) u_pack16(
        .Eres(eres16), .sign(sign), .sig(sig16),
        .guard(guard16), .round_bit(round16), .sticky(sticky16), .rm(rm),
        .fp(p_fp16), .ovf(p_ovf16), .uf(p_uf16), .nx(p_nx16));

    //------------------------------------------------------------------------
    // Destination FP32: EXP_W=8, FRAC_W=23, P=24
    //------------------------------------------------------------------------
    wire [23:0] sig32    = n_sig[53:30];
    wire        guard32  = n_sig[29];
    wire        round32  = n_sig[28];
    wire        sticky32 = (|n_sig[27:0]) | n_guard | n_round | n_sticky;
    wire signed [12:0] eres32 = $signed({5'b00000, eres8});
    wire [31:0] p_fp32;
    wire        p_ovf32, p_uf32, p_nx32;
    aq_rvv_fp_pack_grad #(.EXP_W(8), .FRAC_W(23)) u_pack32(
        .Eres(eres32), .sign(sign), .sig(sig32),
        .guard(guard32), .round_bit(round32), .sticky(sticky32), .rm(rm),
        .fp(p_fp32), .ovf(p_ovf32), .uf(p_uf32), .nx(p_nx32));

    //------------------------------------------------------------------------
    // Destination FP64: EXP_W=11, FRAC_W=52, P=53
    //------------------------------------------------------------------------
    wire [52:0] sig64    = n_sig[53:1];
    wire        guard64  = n_sig[0];
    wire        round64  = n_guard;
    wire        sticky64 = n_round | n_sticky;
    wire signed [15:0] eres64 = $signed({8'b00000000, eres8});
    wire [63:0] p_fp64;
    wire        p_ovf64, p_uf64, p_nx64;
    aq_rvv_fp_pack_grad #(.EXP_W(11), .FRAC_W(52)) u_pack64(
        .Eres(eres64), .sign(sign), .sig(sig64),
        .guard(guard64), .round_bit(round64), .sticky(sticky64), .rm(rm),
        .fp(p_fp64), .ovf(p_ovf64), .uf(p_uf64), .nx(p_nx64));

    //------------------------------------------------------------------------
    // Destination-format mux, zero-extension, zero-magnitude gating
    //------------------------------------------------------------------------
    reg [63:0] mux_res;
    reg [4:0]  mux_fl;
    always @(*) begin
        case (dst_sel)
        2'd0: begin
            mux_res = {48'b0, p_fp16};
            mux_fl  = {2'b00, p_ovf16, p_uf16, p_nx16};
        end
        2'd1: begin
            mux_res = {32'b0, p_fp32};
            mux_fl  = {2'b00, p_ovf32, p_uf32, p_nx32};
        end
        default: begin
            mux_res = p_fp64;
            mux_fl  = {2'b00, p_ovf64, p_uf64, p_nx64};
        end
        endcase
    end

    assign result = mag_zero ? 64'd0 : mux_res;
    assign fflags = mag_zero ? 5'd0  : mux_fl;

endmodule
