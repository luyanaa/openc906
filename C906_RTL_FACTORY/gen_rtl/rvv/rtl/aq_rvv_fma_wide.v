//======================================================================
// aq_rvv_fma_wide.v -- P2v-3b-2 wide FMA accumulation core
//
// Accumulates a raw product significand and an addend significand in the
// dedicated wide FP internal path, then normalizes to P+1 bits plus GRS.
// The product is a 2*P-bit integer; the addend is a P+1-bit normalized
// significand.  shift/addend_left place the addend relative to the
// product LSB; the caller derives this from the exponent difference.
//
// Sign/magnitude handling is exact for the aligned significands:
//   same sign : product + addend
//   diff sign : larger - smaller, result sign of larger
// The alignment sticky below the product LSB is merged into the final
// sticky.  Exponent/special-case (NaN/Inf/subnormal/overflow) and final
// pack are P2v-3b-2b/P5; this block produces the normalized significand
// and exponent adjustment.
//======================================================================
module aq_rvv_fma_wide #(
    parameter W    = 162,
    parameter P    = 53,
    parameter CW   = 8,
    parameter SHW  = 8
)(
    input                  clk,
    input  [2*P-1:0]      prod,
    input  [P:0]          addend,
    input  [SHW-1:0]      shift,
    input                  addend_left,
    input                  use_addend,
    input                  prod_sign,
    input                  addend_sign,
    output [P:0]           sig_norm,
    output                 guard,
    output                 round_bit,
    output                 sticky,
    output                 zero,
    output [CW-1:0]        exp_adj,
    output                 sign,
    output                 sticky_ext,
    output                 cancel
);
    // 2e35: one pipeline register at the wide-adder output.  The align +
    // add + select front (~66 LUTs for FP64, measured) and the normalize
    // + pack back end (~118 LUTs) then sit in separate cycles instead of
    // one ~294-LUT combinational column.  There is no valid bit: inputs
    // presented in cycle T produce the outputs in cycle T+1, and the
    // owning control FSMs (math engine FP states, scalar uFMA, reduction
    // handshake) account for the fixed latency.
    wire [W-1:0] prod_ext = {{(W-2*P){1'b0}}, prod};
    wire [W-1:0] addend_ext = {{(W-(P+1)){1'b0}}, addend};

    wire [W-1:0] addend_aligned;
    wire         addend_sticky;
    aq_rvv_align_wide #(.W(W), .SHW(SHW)) u_align(
        .x(addend_ext), .shift(shift), .dir(addend_left),
        .aligned(addend_aligned), .sticky(addend_sticky));

    wire [W-1:0] add_eff = use_addend ? addend_aligned : {W{1'b0}};
    wire         add_stk = use_addend ? addend_sticky : 1'b0;

    wire prod_ge = (prod_ext >= add_eff);
    wire diff    = (prod_sign != addend_sign);

    wire [W-1:0] a_sel = (!use_addend) ? prod_ext :
                         (diff && !prod_ge) ? add_eff : prod_ext;
    wire [W-1:0] b_sel = (!use_addend) ? {W{1'b0}} :
                         (diff && !prod_ge) ? prod_ext : add_eff;
    wire         sub_sel = use_addend && diff;

    wire [W-1:0] sum_c;
    wire         carry_c;
    aq_rvv_add_wide #(.W(W)) u_add(
        .a(a_sel), .b(b_sel), .sub(sub_sel), .sum(sum_c), .carry(carry_c));

    wire sign_c = use_addend ? ((diff && !prod_ge) ? addend_sign : prod_sign)
                             : prod_sign;

    // pipeline boundary: registered adder result and the sign/sticky
    // metadata that normalize+pack need one cycle later.
    reg  [W-1:0] sum_r;
    reg          sign_r, add_stk_r, use_addend_r, diff_r;
    always @(posedge clk) begin
        sum_r        <= sum_c;
        sign_r       <= sign_c;
        add_stk_r    <= add_stk;
        use_addend_r <= use_addend;
        diff_r       <= diff;
    end
    wire [W-1:0] sum      = sum_r;
    wire         add_stk2 = add_stk_r;

    wire [P:0]        n_sig;
    wire              n_guard, n_round, n_sticky, n_zero;
    wire [CW-1:0]     n_exp;
    aq_rvv_norm_wide #(.W(W), .P(P), .CW(CW), .SHW(SHW)) u_norm(
        .sig(sum), .mode(1'b0), .sig_norm(n_sig), .guard(n_guard),
        .round_bit(n_round), .sticky(n_sticky), .zero(n_zero), .exp_adj(n_exp));

    assign sig_norm  = n_sig;
    assign guard     = n_guard;
    assign round_bit = n_round;
    assign sticky    = n_sticky | add_stk2;
    assign zero      = n_zero && !add_stk2;
    assign exp_adj   = n_exp;
    assign sign      = sign_r;
    assign sticky_ext= add_stk2;
    // Exact cancellation: aligned product and addend annihilated in a
    // sign-differing add.  The caller turns the zero sign into +0 / -0
    // under roundTowardNegative instead of the magnitude-winner sign.
    assign cancel    = use_addend_r && diff_r && n_zero && !add_stk2;
endmodule
