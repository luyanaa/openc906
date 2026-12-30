//======================================================================
// aq_rvv_fp_divsqrt_lane.v -- FP element divide / square-root lane
//
// Wraps the shared unsigned divide/sqrt recurrence (W = 2P+2) with the
// FP exponent/special/pack top for one FP element.  The core is started
// once per element; the result is combinational from the latched input
// and the core's quotient/remainder outputs when valid pulses.
// mode=0: a/b divide, mode=1: sqrt(a).
//======================================================================
module aq_rvv_fp_divsqrt_lane #(
    parameter EXP_W  = 8,
    parameter FRAC_W = 23
)(
    input                   rvv_clk,
    input                   cpurst_b,
    input                   flush,
    input                   start,
    input                   mode,
    input  [2:0]            rm,
    input  [EXP_W+FRAC_W:0] a_fp,
    input  [EXP_W+FRAC_W:0] b_fp,
    output [EXP_W+FRAC_W:0] result,
    output [4:0]            fflags,
    output                  valid,
    output                  busy,
    output                  start_ready
);
    localparam integer P = FRAC_W + 1;
    localparam integer W = 2*P + 2;
    localparam integer CW = 6;

    reg  [EXP_W+FRAC_W:0] a_r, b_r;
    reg                   mode_r;

    // Unpack a and b for the core request operands.
    wire sa, sb;
    wire [EXP_W-1:0] ea, eb;
    wire [FRAC_W-1:0] fa, fb;
    wire [FRAC_W:0] ma, mb;
    wire [2:0] ca, cb;
    wire za,suba,na,ia,qa, zb,subb,nb,ib,qb;
    aq_rvv_fp_unpack #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) ua(
        .fp(a_fp), .sign(sa), .exp(ea), .frac(fa), .sig(ma), .cls(ca),
        .is_zero(za), .is_sub(suba), .is_norm(na), .is_inf(ia), .is_nan(qa));
    aq_rvv_fp_unpack #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) ub(
        .fp(b_fp), .sign(sb), .exp(eb), .frac(fb), .sig(mb), .cls(cb),
        .is_zero(zb), .is_sub(subb), .is_norm(nb), .is_inf(ib), .is_nan(qb));

    // Sqrt radicand scaling matching aq_rvv_fp_sqrt_top:
    //   ma_norm = ma << lz, rad = ma_norm << (P + (P%2) + scale)
    // where scale is the parity of eav_adj - (P-1).
    reg [5:0] lz_a, lz_b;
    integer li;
    always @(*) begin
        lz_a = P[5:0];
        lz_b = P[5:0];
        for (li = 0; li < P; li = li + 1) begin
            if (ma[li]) lz_a = P[5:0] - 6'd1 - li[5:0];
            if (mb[li]) lz_b = P[5:0] - 6'd1 - li[5:0];
        end
    end
    localparam integer BIAS = (1 << (EXP_W-1)) - 1;
    localparam integer PMOD = P % 2;
    localparam integer EZERO_I = 1 - BIAS;
    localparam integer PM1_I = P - 1;
    localparam [EXP_W+2:0] EZERO_U = EZERO_I[EXP_W+2:0];
    localparam signed [EXP_W+2:0] BIAS_S = BIAS[EXP_W+2:0];
    localparam signed [EXP_W+2:0] EZERO_S = $signed(EZERO_U);
    localparam signed [EXP_W+2:0] PM1_S = $signed(PM1_I[EXP_W+2:0]);
    localparam [6:0] PMOD_P = P[6:0];
    localparam [6:0] PMOD_M = PMOD[6:0];
    wire signed [EXP_W+2:0] ea_ext = $signed({3'b0, ea});
    wire signed [EXP_W+2:0] eav_a = (ea == {EXP_W{1'b0}}) ?
                                    EZERO_S : (ea_ext - BIAS_S);
    wire signed [EXP_W+2:0] lz_a_s = $signed({{(EXP_W-3){1'b0}}, lz_a});
    wire signed [EXP_W+2:0] eav_adj = eav_a - lz_a_s;
    wire signed [EXP_W+2:0] t_par = eav_adj - PM1_S;
    wire scale_a = t_par[0];
    wire [6:0] rad_shift = PMOD_P + PMOD_M + {6'd0, scale_a};
    wire [((2*P+2)-1):0] ma_ext = {{(2*P+2-P){1'b0}}, ma};
    wire [((2*P+2)-1):0] radicand = (ma_ext << lz_a) << rad_shift;
    // Normalize subnormal significands before the divider so the quotient
    // always has P or P+1 bits; div_top compensates the exponent by the
    // same leading-zero count.
    wire [5:0] lz_a_div = suba ? lz_a : 6'd0;
    wire [5:0] lz_b_div = subb ? lz_b : 6'd0;
    wire [P-1:0] ma_div = ma << lz_a_div;
    wire [P-1:0] mb_div = mb << lz_b_div;
    wire [W-1:0] div_dividend = {{2{1'b0}}, ma_div, {P{1'b0}}};
    wire [W-1:0] div_divisor = {{(W-P){1'b0}}, mb_div};

    wire core_start_ready, core_busy, core_valid;
    wire [W-1:0] core_q, core_rem;
    wire take_start = start & core_start_ready;

    aq_rvv_divsqrt_core #(.W(W), .CW(CW)) u_core(
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
        .start(take_start), .mode(mode),
        .dividend(mode ? radicand : div_dividend),
        .divisor(mode ? {W{1'b0}} : div_divisor),
        .quotient(core_q), .remainder(core_rem),
        .valid(core_valid), .busy(core_busy), .start_ready(core_start_ready));
    assign valid = core_valid;
    assign busy = core_busy;
    assign start_ready = core_start_ready;

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            a_r <= {(EXP_W+FRAC_W+1){1'b0}};
            b_r <= {(EXP_W+FRAC_W+1){1'b0}};
            mode_r <= 1'b0;
        end else if (take_start) begin
            a_r <= a_fp;
            b_r <= b_fp;
            mode_r <= mode;
        end
    end

    wire [EXP_W+FRAC_W:0] div_result;
    wire [4:0] div_flags;
    aq_rvv_fp_div_top #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) u_div(
        .a_fp(a_r), .b_fp(b_r),
        .q(core_q[2*P-1:0]), .rem(core_rem[2*P-1:0]),
        .rm(rm), .result(div_result), .fflags(div_flags));

    wire [EXP_W+FRAC_W:0] sqrt_result;
    wire [4:0] sqrt_flags;
    aq_rvv_fp_sqrt_top #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) u_sqrt(
        .a_fp(a_r), .root(core_q), .rem(core_rem),
        .rm(rm), .result(sqrt_result), .fflags(sqrt_flags));

    // aq_rvv_fp_{div,sqrt}_top expose legacy {NX,UF,OF,DZ,NV} bit order;
    // the vector fflags contract is {NV,DZ,OF,UF,NX}.
    wire [4:0] div_flags_std  = {div_flags[0], div_flags[1], div_flags[2],
                                 div_flags[3], div_flags[4]};
    wire [4:0] sqrt_flags_std = {sqrt_flags[0], sqrt_flags[1], sqrt_flags[2],
                                 sqrt_flags[3], sqrt_flags[4]};
    assign result = mode_r ? sqrt_result : div_result;
    assign fflags = mode_r ? sqrt_flags_std : div_flags_std;
endmodule
