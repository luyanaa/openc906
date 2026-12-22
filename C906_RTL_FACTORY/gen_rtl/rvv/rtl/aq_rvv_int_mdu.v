//======================================================================
// aq_rvv_int_mdu.v -- vector integer multiply / divide engine (R3)
//
// Single-outstanding valid/ready engine.  A request is accepted when the
// engine is idle and no response is held; the response is then held
// unchanged until the consumer handshakes it.
//
//   req_op  0 MUL    low  bits of a*b
//           1 MULHU  high bits of a*b, both operands unsigned
//           2 MULH   high bits of a*b, both operands signed
//           3 MULHSU high bits of a*b, a signed / b unsigned
//           4 MAC    c + a*b   (low product)
//           5 NMSAC  c - a*b   (low product)
//           6 MADD   a + b*c   (low product)
//           7 NMSUB  a - b*c   (low product)
//           8 DIVU   a / b  unsigned quotient
//           9 DIV    a / b  signed quotient (truncate toward zero)
//           10 REMU  a % b  unsigned remainder
//           11 REM   a % b  signed remainder (sign of the dividend)
//
//   req_sew 0 e8, 1 e16, 2 e32, 3 e64.  Every SEW element of the 64-bit
//   beat is computed independently: element k of a beat is a[SEW*k +: SEW]
//   and its 2*SEW product occupies prod[2*SEW*k +: 2*SEW].
//
// Datapath: one shared aq_rvv_prod_kernel raw product client (which owns
// the sole aq_rvv_mul64 with its packed tile modes 4x8 / 2x16 / 2x(1x32) /
// two-cycle 64x64), one aq_rvv_div (all element fields in parallel) and
// one aq_rvv_adder64 for the MAC family.  There is no behavioral '*'
// anywhere: nothing here can synthesize a multiplier.
//
// Product-kernel contract (A2):
//   - prod_req_valid launches the raw product request when a multiply op
//     is accepted; prod_req_mode/signed/a/b are valid on that edge.
//   - prod_resp_valid returns the full raw 128-bit product; this engine
//     extracts the SEW fields, does the MAC add/sub and holds the 64-bit
//     response until resp_ready.  The kernel response is consumed on the
//     edge the engine captures it (prod_resp_ready), so the external
//     latency below is unchanged.
//
// Latency, relative to the posedge that closes the accepting handshake
// (cycle 0 = that edge; a new request can be accepted by the same edge
// that a held response is taken):
//   mul packed e8/e16/e32 : 2 edges      mul e64 : 3 edges
//   div e8/e16/e32/e64    : 5/9/17/33 edges
//
// flush is the core-supplied cancellation (rtu_yy_xx_flush, back-end edge):
// it kills this engine and any response it is holding.  The engine only
// ever carries vector work here, so this is vector cancellation -- scalar
// traffic routed through aq_rvv_shared_mdu is never flushed and drains.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_int_mdu(
    input               rvv_clk,
    input               cpurst_b,
    input               flush,
    input               req_valid,
    output              req_ready,
    input  [3:0]        req_op,
    input  [2:0]        req_sew,
    input  [63:0]       req_a,
    input  [63:0]       req_b,
    input  [63:0]       req_c,
    // shared raw product kernel client
    output              prod_req_valid,
    input               prod_req_ready,
    output    [2:0]     prod_req_mode,
    output              prod_req_signed_a,
    output              prod_req_signed_b,
    output    [63:0]    prod_req_a,
    output    [63:0]    prod_req_b,
    input               prod_resp_valid,
    output              prod_resp_ready,
    input     [127:0]   prod_resp_prod,
    output reg          resp_valid,
    input               resp_ready,
    output reg [63:0]   resp_data
);

    //------------------------------------------------------------------
    // op decode
    //------------------------------------------------------------------
    wire op_wide   = req_op[3] &  req_op[2];                      // 12..15
    wire op_div    = req_op[3] & ~req_op[2];                      // 8..11
    wire op_bc     = (req_op == 4'd6) || (req_op == 4'd7);        // product is b*c
    wire [63:0] mdu_a = op_bc ? req_b : req_a;
    wire [63:0] mdu_b = op_bc ? req_c : req_b;

    wire op_sgn_a  = op_wide ? ((req_op == 4'd13) || (req_op == 4'd14)) :
                               ((req_op == 4'd2) || (req_op == 4'd3));
    wire op_sgn_b  = op_wide ? ((req_op == 4'd13) || (req_op == 4'd15)) :
                               (req_op == 4'd2);
    wire op_div_sg = (req_op == 4'd9) || (req_op == 4'd11);

    // SEW -> aq_rvv_mul64 mode: e8 4x8, e16 2x16, e32/e64 1x32 tiles,
    // e64 the two-cycle 64x64 assembly.  Widening uses the packed modes
    // only (base SEW <= 32); req_sew[2] is the destination beat phase.
    wire [2:0] mdu_mode = op_wide ?
                          ((req_sew[1:0] == 2'd2) ? 3'd2 :
                           (req_sew[1:0] == 2'd1) ? 3'd3 : 3'd4) :
                          (req_sew == 3'd3) ? 3'd0 :
                          (req_sew == 3'd2) ? 3'd2 :
                          (req_sew == 3'd1) ? 3'd3 : 3'd4;

    //------------------------------------------------------------------
    // handshake / ownership of the single outstanding request
    //------------------------------------------------------------------
    wire resp_taken = resp_valid & resp_ready;
    wire base_ready = ~busy_r & ~flush & (~resp_valid | resp_taken);
    assign req_ready = base_ready & (op_div | prod_req_ready);
    wire accept = req_valid & req_ready;

    assign prod_req_valid    = req_valid & ~op_div & base_ready;
    wire   start_div         = accept & op_div;

    //------------------------------------------------------------------
    // latched request metadata (operands live inside the kernels)
    //------------------------------------------------------------------
    reg         busy_r;
    reg  [3:0]  op_r;
    reg         op_wide_r;
    reg  [2:0]  sew_r;
    reg  [63:0] addend_r;

    wire op_addsub = (op_r == 4'd4) || (op_r == 4'd5) ||
                     (op_r == 4'd6) || (op_r == 4'd7);
    wire op_sub    = (op_r == 4'd5) || (op_r == 4'd7);
    wire op_high   = (op_r == 4'd1) || (op_r == 4'd2) || (op_r == 4'd3);
    wire op_rem    = op_r[1];

    //------------------------------------------------------------------
    // raw product kernel client
    //------------------------------------------------------------------
    assign prod_req_mode     = mdu_mode;
    assign prod_req_signed_a = op_sgn_a;
    assign prod_req_signed_b = op_sgn_b;
    assign prod_req_a        = mdu_a;
    assign prod_req_b        = mdu_b;
    // Capture the raw result on the edge it is presented; the engine's
    // own resp_valid/resp_data register holds it until the consumer takes
    // it.  Only a multiply request can produce a kernel response.
    assign prod_resp_ready   = busy_r & (op_wide_r | ~op_r[3]);

    // Field extraction: element k's product is the 2*SEW-bit field
    // prod[2*SEW*k +: 2*SEW]; the SEW-bit halves are the low/high result.
    function [63:0] sel_low;
        input [127:0] p;
        input [2:0]   sew;
        integer k;
        begin
            sel_low = 64'b0;
            case (sew)
            3'd0:    for (k = 0; k < 8; k = k + 1) sel_low[8*k  +: 8]  = p[16*k      +: 8];
            3'd1:    for (k = 0; k < 4; k = k + 1) sel_low[16*k +: 16] = p[32*k      +: 16];
            3'd2:    for (k = 0; k < 2; k = k + 1) sel_low[32*k +: 32] = p[64*k      +: 32];
            default: sel_low = p[63:0];
            endcase
        end
    endfunction

    function [63:0] sel_high;
        input [127:0] p;
        input [2:0]   sew;
        integer k;
        begin
            sel_high = 64'b0;
            case (sew)
            3'd0:    for (k = 0; k < 8; k = k + 1) sel_high[8*k  +: 8]  = p[16*k + 8  +: 8];
            3'd1:    for (k = 0; k < 4; k = k + 1) sel_high[16*k +: 16] = p[32*k + 16 +: 16];
            3'd2:    for (k = 0; k < 2; k = k + 1) sel_high[32*k +: 32] = p[64*k + 32 +: 32];
            default: sel_high = p[127:64];
            endcase
        end
    endfunction

    wire [63:0] prod_low  = sel_low(prod_resp_prod, sew_r);
    wire [63:0] prod_high = sel_high(prod_resp_prod, sew_r);

    //------------------------------------------------------------------
    // MAC family adder: one partitioned adder, per-element carry seeds
    //   MAC   : addend + product_low      seed 0
    //   NMSAC : addend - product_low      seed 1 per element
    // The addend was c for ops 4/5 and a for ops 6/7 (latched at accept).
    //------------------------------------------------------------------
    wire [63:0] add_sum;
    aq_rvv_adder64 u_add(
        .a           (addend_r),
        .b           (prod_low),
        .sew         (sew_r),
        .sub         (op_sub),
        .seed        (op_sub ? 8'hFF : 8'h00),
        .sum         (add_sum),
        .elem_cout   (),
        .slice_cout  ()
    );

    wire [63:0] mul_result = op_addsub ? add_sum :
                             (op_high  ? prod_high : prod_low);
    // Widening packed result: destination beat phase selects the low/high
    // 64-bit half of the raw 128-bit product.
    wire [63:0] wide_result = sew_r[2] ? prod_resp_prod[127:64]
                                       : prod_resp_prod[63:0];

    //------------------------------------------------------------------
    // divider
    //------------------------------------------------------------------
    wire [63:0] div_quotient, div_remainder;
    wire        div_valid, div_busy, div_start_ready;

    aq_rvv_div u_div(
        .rvv_clk     (rvv_clk),
        .cpurst_b    (cpurst_b),
        .flush       (flush),
        .start       (start_div),
        .sew         (req_sew),
        .signed_mode (op_div_sg),
        .dividend    (req_a),
        .divisor     (req_b),
        .quotient    (div_quotient),
        .remainder   (div_remainder),
        .done_mask   (),
        .valid       (div_valid),
        .busy        (div_busy),
        .start_ready (div_start_ready)
    );

    wire [63:0] div_result = op_rem ? div_remainder : div_quotient;

    //------------------------------------------------------------------
    // control
    //------------------------------------------------------------------
    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            busy_r     <= 1'b0;
            op_r       <= 4'd0;
            op_wide_r  <= 1'b0;
            sew_r      <= 3'd0;
            addend_r   <= 64'b0;
            resp_valid <= 1'b0;
            resp_data  <= 64'b0;
        end
        else if (flush) begin
            busy_r     <= 1'b0;
            op_wide_r  <= 1'b0;
            resp_valid <= 1'b0;
        end
        else begin
            if (accept) begin
                busy_r    <= 1'b1;
                op_r      <= req_op;
                op_wide_r <= op_wide;
                sew_r     <= req_sew;
                addend_r <= op_bc ? req_a : req_c;
            end

            if (prod_resp_valid) begin
                resp_data  <= op_wide_r ? wide_result : mul_result;
                resp_valid <= 1'b1;
                busy_r     <= 1'b0;
            end
            else if (div_valid) begin
                resp_data  <= div_result;
                resp_valid <= 1'b1;
                busy_r     <= 1'b0;
            end
            else if (resp_taken) begin
                resp_valid <= 1'b0;
            end
        end
    end

endmodule
