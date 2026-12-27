//======================================================================
// aq_rvv_prod_kernel.v -- Unified Math A2 shared 128-bit raw product kernel
//
// One shared multiplier domain around aq_rvv_mul64 serves every consumer
// that needs a raw full product rather than the 64-bit integer MDU view:
//
//   mode 0 : 64x64 integer product (signed_a/signed_b independent)
//   mode 1 : FP64 raw significand product (unsigned)
//   mode 2 : two independent 32x32 integer products (128 bits)
//   mode 3 : four independent 16x16 integer products (128 bits)
//   mode 4 : eight independent 8x8 integer products (128 bits)
//   mode 5 : two FP32 significand products, tile per half
//   mode 6 : two FP16 significand products, both in tile0
//
// Contract:
//   - A request is accepted on req_valid & req_ready.  req_mode,
//     signed_a/signed_b, a/b, tag and flushable are captured on that edge
//     and the full 128-bit product is returned as resp_prod with the same
//     mode/tag.  resp_prod is the raw kernel result; no field extraction
//     or saturation happens here.
//   - Three clients share the kernel with strict priority c0 > c1 > c2
//     when more than one is valid; c0_req_ready is independent of
//     c0_req_valid (c1_req_ready may depend on c0_req_valid, c2_req_ready
//     on c0_req_valid/c1_req_valid), matching the scalar/vector MDU
//     arbitration convention.  Only the owner's resp_valid is asserted;
//     the other clients see resp_valid low.  With client 2 idle the c0/c1
//     behavior is identical to the two-client kernel.
//   - resp_valid is held with a stable resp_prod/mode/tag until
//     resp_ready is taken.  A new request may be accepted on the same
//     edge the previous response is taken (single outstanding transaction
//     with same-cycle refill).
//   - Latency from the accepting edge to resp_valid: modes 2..6 are
//     single-cycle packed modes (resp_valid after the next edge); modes
//     0/1 use the two-cycle P00/P10 -> P01/P11 assembly (resp_valid after
//     the second edge).  The integer MDU registers the response once more,
//     preserving its 2-edge packed / 3-edge e64 vector latency contract.
//   - flush blocks new requests.  An in-flight or held request is killed
//     only when its captured flushable bit is set; a non-flushable request
//     (e.g. already-accepted scalar work) drains to a normal response
//     across the flush and mul64 itself is not cleared for it.
//======================================================================
module aq_rvv_prod_kernel #(
    parameter TAG_W = 4
)(
    input                    rvv_clk,
    input                    cpurst_b,
    input                    flush,

    // client 0 (integer MDU product client)
    input                    c0_req_valid,
    output                   c0_req_ready,
    input      [2:0]         c0_req_mode,
    input                    c0_req_signed_a,
    input                    c0_req_signed_b,
    input      [63:0]        c0_req_a,
    input      [63:0]        c0_req_b,
    input      [TAG_W-1:0]   c0_req_tag,
    input                    c0_req_flushable,
    output                   c0_resp_valid,
    input                    c0_resp_ready,

    // client 1 (future widening / FP significand raw client)
    input                    c1_req_valid,
    output                   c1_req_ready,
    input      [2:0]         c1_req_mode,
    input                    c1_req_signed_a,
    input                    c1_req_signed_b,
    input      [63:0]        c1_req_a,
    input      [63:0]        c1_req_b,
    input      [TAG_W-1:0]   c1_req_tag,
    input                    c1_req_flushable,
    output                   c1_resp_valid,
    input                    c1_resp_ready,

    // client 2 (vector FP significand raw client)
    input                    c2_req_valid,
    output                   c2_req_ready,
    input      [2:0]         c2_req_mode,
    input                    c2_req_signed_a,
    input                    c2_req_signed_b,
    input      [63:0]        c2_req_a,
    input      [63:0]        c2_req_b,
    input      [TAG_W-1:0]   c2_req_tag,
    input                    c2_req_flushable,
    output                   c2_resp_valid,
    input                    c2_resp_ready,

    // shared raw response payload (qualified by the owner's resp_valid)
    output [127:0]           resp_prod,
    output [2:0]             resp_mode,
    output [TAG_W-1:0]       resp_tag
);

    //------------------------------------------------------------------
    // request arbitration and capture
    //------------------------------------------------------------------
    reg                   active_r;        // one outstanding request
    reg                   hold_r;          // result already captured
    reg  [127:0]          hold_prod_r;
    reg  [2:0]            mode_r;
    reg  [TAG_W-1:0]      tag_r;
    reg  [1:0]            owner_r;         // 0 = client 0, 1 = client 1, 2 = client 2
    reg                   flushable_r;

    // raw multiplier interface
    wire [127:0]          mul_prod;
    wire                  mul_valid;
    wire                  mul_start_ready;

    // Response payload is either the fresh mul64 result pulse or the
    // backpressure hold register.  The response valid is independent of
    // the consumer's ready so the handshake can also refill on the same
    // edge.
    wire core_resp_valid_mul = active_r & (hold_r | mul_valid);
    wire kill = flush & active_r & flushable_r;
    wire core_resp_valid = core_resp_valid_mul & ~kill;

    assign c0_resp_valid = core_resp_valid & (owner_r == 2'd0);
    assign c1_resp_valid = core_resp_valid & (owner_r == 2'd1);
    assign c2_resp_valid = core_resp_valid & (owner_r == 2'd2);
    wire core_resp_ready = (owner_r == 2'd0) ? c0_resp_ready :
                           (owner_r == 2'd1) ? c1_resp_ready : c2_resp_ready;
    wire resp_taken = core_resp_valid & core_resp_ready;

    assign resp_prod = hold_r ? hold_prod_r : mul_prod;
    assign resp_mode = mode_r;
    assign resp_tag  = tag_r;

    // Available for a new request when idle, or when the current response
    // is consumed on this edge.  flush blocks new requests.  The mul64
    // start_ready term keeps the kernel from relaunching before the shared
    // multiplier domain has returned to idle.
    wire core_avail = (~active_r | (core_resp_valid & core_resp_ready)) &
                      mul_start_ready;

    assign c0_req_ready = core_avail & ~flush;
    assign c1_req_ready = core_avail & ~flush & ~c0_req_valid;
    assign c2_req_ready = core_avail & ~flush & ~c0_req_valid & ~c1_req_valid;

    wire c0_fire = c0_req_valid & c0_req_ready;
    wire c1_fire = c1_req_valid & c1_req_ready;
    wire c2_fire = c2_req_valid & c2_req_ready;
    wire accept = c0_fire | c1_fire | c2_fire;
    wire [1:0] accept_sel = c0_fire ? 2'd0 : (c1_fire ? 2'd1 : 2'd2);

    wire [2:0]        sel_mode   = c0_fire ? c0_req_mode   :
                                   c1_fire ? c1_req_mode   : c2_req_mode;
    wire              sel_sa     = c0_fire ? c0_req_signed_a :
                                   c1_fire ? c1_req_signed_a : c2_req_signed_a;
    wire              sel_sb     = c0_fire ? c0_req_signed_b :
                                   c1_fire ? c1_req_signed_b : c2_req_signed_b;
    wire [63:0]       sel_a      = c0_fire ? c0_req_a      :
                                   c1_fire ? c1_req_a      : c2_req_a;
    wire [63:0]       sel_b      = c0_fire ? c0_req_b      :
                                   c1_fire ? c1_req_b      : c2_req_b;
    wire [TAG_W-1:0]  sel_tag    = c0_fire ? c0_req_tag    :
                                   c1_fire ? c1_req_tag    : c2_req_tag;
    wire              sel_flush  = c0_fire ? c0_req_flushable :
                                   c1_fire ? c1_req_flushable : c2_req_flushable;

    // A non-flushable in-flight request must survive a core flush, so
    // mul64 is only cleared when no request is active or the active request
    // is cancellable.
    wire mul_flush = flush & (~active_r | flushable_r);

    aq_rvv_mul64 u_mul(
        .rvv_clk     (rvv_clk),
        .cpurst_b    (cpurst_b),
        .flush       (mul_flush),
        .start       (accept),
        .signed_a    (sel_sa),
        .signed_b    (sel_sb),
        .mode        (sel_mode),
        .a           (sel_a),
        .b           (sel_b),
        .prod        (mul_prod),
        .valid       (mul_valid),
        .busy        (),
        .start_ready (mul_start_ready)
    );

    //------------------------------------------------------------------
    // transaction state and held response
    //------------------------------------------------------------------
    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            active_r    <= 1'b0;
            hold_r      <= 1'b0;
            hold_prod_r <= 128'b0;
            mode_r      <= 3'd0;
            tag_r       <= {TAG_W{1'b0}};
            owner_r     <= 2'd0;
            flushable_r <= 1'b0;
        end
        else if (kill) begin
            active_r    <= 1'b0;
            hold_r      <= 1'b0;
        end
        else if (accept) begin
            active_r    <= 1'b1;
            hold_r      <= 1'b0;
            mode_r      <= sel_mode;
            tag_r       <= sel_tag;
            owner_r     <= accept_sel;
            flushable_r <= sel_flush;
        end
        else if (resp_taken) begin
            active_r    <= 1'b0;
            hold_r      <= 1'b0;
        end
        else if (active_r && !hold_r && mul_valid) begin
            hold_r      <= 1'b1;
            hold_prod_r <= mul_prod;
        end
    end

endmodule
