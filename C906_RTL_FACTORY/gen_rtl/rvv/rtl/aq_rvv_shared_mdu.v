//======================================================================
// aq_rvv_shared_mdu.v -- scalar/vector shared integer MDU (R3)
//
// One aq_rvv_int_mdu instance serves the scalar fixed-point backend (the
// legacy IU MDU) and the vector engine.  Exactly one request is in the
// kernel at a time and the kernel response is routed to its owner, so an
// owner latch is held from acceptance until the response is consumed.
//
// A second, independent raw product client (kernel c1) is exported as a
// plain valid/ready handshake for the scalar FP significand path (A4
// lane A4): fp_req_* -> kernel c1 request, kernel c1 response ->
// fp_resp_valid/fp_resp_prod.  c1 always carries signed_a/b = 0, tag = 0
// and flushable = 0: an accepted scalar FP product drains across a flush
// and the FP unit owns the c1 response backpressure.
//
// A third, independent raw product client (kernel c2) is exported with a
// matching vf_* handshake for the vector FP significand path.  c2 always
// carries signed_a/b = 0, tag = 0 and flushable = 1: vector FP work is
// cancelled by the core flush, while scalar c0/c1 work drains.
//
// Arbitration
//   - scalar has strict priority when both clients are valid;
//   - scalar_ready never depends combinationally on scalar_valid (the IU
//     EX1 path must not see a valid -> ready loop);
//   - vec_ready may depend on !scalar_valid;
//   - a client fires only when no owner is registered, so a held response
//     can never be overwritten in the same cycle.
//
// Acceptance handshake
//   - a client is acknowledged (ready) only in a cycle where the shared
//     aq_rvv_int_mdu will actually accept it: scalar_ready/vec_ready are
//     qualified by the int-MDU base readiness and, for multiply ops, by
//     the kernel client-0 request being ready.  Divide ops do not use the
//     product kernel and only need base readiness;
//   - the owner latch is set only on a true acceptance (fire);
//   - aq_rvv_int_mdu.req_ready depends on the request op, so the op of
//     the client being evaluated is used (scalar and vector op bits are
//     distinct inputs; only one client can fire in a cycle).  scalar_ready
//     uses scalar_op, never scalar_valid;
//   - aq_rvv_int_mdu does not export base_ready, so its busy state is
//     mirrored from the public handshake (set on fire, cleared when its
//     response becomes visible or on its flush).  busy and resp_valid are
//     mutually exclusive in int_mdu, so a stale mirror bit is masked while
//     resp_valid is high.
//
// Flush (the core-supplied cancellation, rtu_yy_xx_flush back-end edge)
//   - the product kernel sees the plain flush and kills exactly the
//     requests captured with flushable=1 (vector c0 work, selected at
//     acceptance time from vec_fire); scalar c0 work (flushable=0) and
//     scalar FP c1 work (flushable=0) drain across the flush;
//   - the int-MDU is flushed only while vector-owned (flush & own_vec_r):
//     vector-owned int-MDU/divider state dies with the flush, while
//     scalar-owned MDU state is never flushed;
//   - vector acceptance is blocked while flush is asserted;
//   - scalar work survives the cancellation: an accepted scalar request
//     keeps running in the MDU/kernel and its response drains normally,
//     matching the legacy contract that the request already completed EX1.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_shared_mdu(
    input               rvv_clk,
    input               cpurst_b,
    input               flush,

    // scalar client (IU fixed-point backend)
    input               scalar_valid,
    output              scalar_ready,
    input  [3:0]        scalar_op,
    input  [2:0]        scalar_sew,
    input  [63:0]       scalar_a,
    input  [63:0]       scalar_b,
    input  [63:0]       scalar_c,
    output              scalar_resp_valid,
    input               scalar_resp_ready,
    output [63:0]       scalar_resp_data,

    // vector client
    input               vec_valid,
    output              vec_ready,
    input  [3:0]        vec_op,
    input  [2:0]        vec_sew,
    input  [63:0]       vec_a,
    input  [63:0]       vec_b,
    input  [63:0]       vec_c,
    output              vec_resp_valid,
    input               vec_resp_ready,
    output [63:0]       vec_resp_data,

    // scalar FP raw significand product client (kernel c1, A4)
    input               fp_req_valid,
    output              fp_req_ready,
    input  [2:0]        fp_req_mode,
    input  [63:0]       fp_req_a,
    input  [63:0]       fp_req_b,
    output              fp_resp_valid,
    input               fp_resp_ready,
    output [127:0]      fp_resp_prod,

    // vector FP raw significand product client (kernel c2)
    input               vf_req_valid,
    output              vf_req_ready,
    input  [2:0]        vf_req_mode,
    input  [63:0]       vf_req_a,
    input  [63:0]       vf_req_b,
    output              vf_resp_valid,
    input               vf_resp_ready,
    output [127:0]      vf_resp_prod
);

    //------------------------------------------------------------------
    // owner latch: the kernel serves one client from accept to response
    //------------------------------------------------------------------
    reg  own_scl_r;
    reg  own_vec_r;
    wire own_none = ~own_scl_r & ~own_vec_r;

    // Only vector-owned int-MDU state is killed.  The product kernel gets
    // the plain flush and relies on the per-request flushable bit instead.
    wire kern_flush = flush & own_vec_r;

    //------------------------------------------------------------------
    // shared kernel / int-MDU wires
    //------------------------------------------------------------------
    wire        kern_resp_valid;
    wire [63:0] kern_resp_data;

    wire kern_resp_ready = (own_scl_r & scalar_resp_ready) |
                           (own_vec_r & vec_resp_ready);

    wire        prod_req_valid, prod_req_ready;
    wire [2:0]  prod_req_mode;
    wire        prod_req_signed_a, prod_req_signed_b;
    wire [63:0] prod_req_a, prod_req_b;
    wire        prod_resp_valid, prod_resp_ready;
    wire [127:0] prod_resp_prod;

    //------------------------------------------------------------------
    // acceptance handshake
    //------------------------------------------------------------------
    // busy mirror of aq_rvv_int_mdu.busy_r (not exported by the frozen
    // int_mdu block): set on our accepted fire, cleared when the int-MDU
    // response becomes visible or on the int-MDU flush.
    reg  mdu_busy_r;
    wire mdu_busy = mdu_busy_r & ~kern_resp_valid;

    // Equivalent of int_mdu.base_ready: ~busy & ~flush & (~resp_valid |
    // resp_ready).  int_mdu keeps busy_r and resp_valid mutually exclusive,
    // so mdu_busy masks the one-cycle lag of the mirror after a divider
    // completion.
    wire mdu_base_ready = ~mdu_busy & ~kern_flush &
                          (~kern_resp_valid | kern_resp_ready);

    // int_mdu op decode bit: op_div = req_op[3] & ~req_op[2].
    wire scalar_op_div = scalar_op[3] & ~scalar_op[2];
    wire vec_op_div    = vec_op[3]    & ~vec_op[2];

    // A client is acknowledged only when int_mdu would accept its op:
    // base readiness AND (divide OR kernel c0 request ready).
    wire scalar_accept = mdu_base_ready & (scalar_op_div | prod_req_ready);
    wire vec_accept    = mdu_base_ready & (vec_op_div    | prod_req_ready);

    // scalar_ready is a pure function of owner/flush/MDU/kernel state and
    // scalar_op: no scalar_valid term (no valid -> ready loop).
    assign scalar_ready = own_none & ~kern_flush & scalar_accept;
    assign vec_ready    = own_none & ~kern_flush & ~flush & ~scalar_valid &
                          vec_accept;

    wire scl_fire = scalar_valid & scalar_ready;
    wire vec_fire = vec_valid    & vec_ready;

    //------------------------------------------------------------------
    // the single kernel request mux
    //------------------------------------------------------------------
    wire        kern_valid = scl_fire | vec_fire;
    wire [3:0]  kern_op    = scl_fire ? scalar_op  : vec_op;
    wire [2:0]  kern_sew   = scl_fire ? scalar_sew : vec_sew;
    wire [63:0] kern_a     = scl_fire ? scalar_a   : vec_a;
    wire [63:0] kern_b     = scl_fire ? scalar_b   : vec_b;
    wire [63:0] kern_c     = scl_fire ? scalar_c   : vec_c;

    //------------------------------------------------------------------
    // shared raw 128-bit product kernel (A2)
    //   Client 0 is the integer MDU product path; its flushable bit is the
    //   accept-time client select (vector -> 1, scalar -> 0).  Client 1 is
    //   the scalar FP significand raw client (flushable = 0 always).
    //   The kernel gets the plain tap flush and kills only flushable work.
    //------------------------------------------------------------------
    aq_rvv_prod_kernel #(.TAG_W(4)) u_prod(
        .rvv_clk            (rvv_clk),
        .cpurst_b           (cpurst_b),
        .flush              (flush),
        .c0_req_valid       (prod_req_valid),
        .c0_req_ready       (prod_req_ready),
        .c0_req_mode        (prod_req_mode),
        .c0_req_signed_a    (prod_req_signed_a),
        .c0_req_signed_b    (prod_req_signed_b),
        .c0_req_a           (prod_req_a),
        .c0_req_b           (prod_req_b),
        .c0_req_tag         (4'd0),
        .c0_req_flushable   (vec_fire),
        .c0_resp_valid      (prod_resp_valid),
        .c0_resp_ready      (prod_resp_ready),
        .c1_req_valid       (fp_req_valid),
        .c1_req_ready       (fp_req_ready),
        .c1_req_mode        (fp_req_mode),
        .c1_req_signed_a    (1'b0),
        .c1_req_signed_b    (1'b0),
        .c1_req_a           (fp_req_a),
        .c1_req_b           (fp_req_b),
        .c1_req_tag         (4'd0),
        .c1_req_flushable   (1'b0),
        .c1_resp_valid      (fp_resp_valid),
        .c1_resp_ready      (fp_resp_ready),
        .c2_req_valid       (vf_req_valid),
        .c2_req_ready       (vf_req_ready),
        .c2_req_mode        (vf_req_mode),
        .c2_req_signed_a    (1'b0),
        .c2_req_signed_b    (1'b0),
        .c2_req_a           (vf_req_a),
        .c2_req_b           (vf_req_b),
        .c2_req_tag         (4'd0),
        .c2_req_flushable   (1'b1),
        .c2_resp_valid      (vf_resp_valid),
        .c2_resp_ready      (vf_resp_ready),
        .resp_prod          (prod_resp_prod),
        .resp_mode          (),
        .resp_tag           ()
    );

    assign fp_resp_prod = prod_resp_prod;
    assign vf_resp_prod = prod_resp_prod;

    aq_rvv_int_mdu u_mdu(
        .rvv_clk     (rvv_clk),
        .cpurst_b    (cpurst_b),
        .flush       (kern_flush),
        .req_valid   (kern_valid),
        .req_ready   (),
        .req_op      (kern_op),
        .req_sew     (kern_sew),
        .req_a       (kern_a),
        .req_b       (kern_b),
        .req_c       (kern_c),
        .prod_req_valid    (prod_req_valid),
        .prod_req_ready    (prod_req_ready),
        .prod_req_mode     (prod_req_mode),
        .prod_req_signed_a (prod_req_signed_a),
        .prod_req_signed_b (prod_req_signed_b),
        .prod_req_a        (prod_req_a),
        .prod_req_b        (prod_req_b),
        .prod_resp_valid   (prod_resp_valid),
        .prod_resp_ready   (prod_resp_ready),
        .prod_resp_prod    (prod_resp_prod),
        .resp_valid  (kern_resp_valid),
        .resp_ready  (kern_resp_ready),
        .resp_data   (kern_resp_data)
    );

    assign scalar_resp_valid = kern_resp_valid & own_scl_r;
    assign scalar_resp_data  = kern_resp_data;
    assign vec_resp_valid    = kern_resp_valid & own_vec_r;
    assign vec_resp_data     = kern_resp_data;

    wire resp_taken = kern_resp_valid & kern_resp_ready;

    //------------------------------------------------------------------
    // int-MDU busy mirror
    //------------------------------------------------------------------
    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            mdu_busy_r <= 1'b0;
        end
        else if (kern_flush) begin
            mdu_busy_r <= 1'b0;
        end
        else if (scl_fire | vec_fire) begin
            mdu_busy_r <= 1'b1;
        end
        else if (kern_resp_valid) begin
            mdu_busy_r <= 1'b0;
        end
    end

    //------------------------------------------------------------------
    // owner latch
    //------------------------------------------------------------------
    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            own_scl_r <= 1'b0;
            own_vec_r <= 1'b0;
        end
        else if (kern_flush) begin
            own_scl_r <= 1'b0;
            own_vec_r <= 1'b0;
        end
        else if (scl_fire) begin
            own_scl_r <= 1'b1;
            own_vec_r <= 1'b0;
        end
        else if (vec_fire) begin
            own_scl_r <= 1'b0;
            own_vec_r <= 1'b1;
        end
        else if (resp_taken) begin
            own_scl_r <= 1'b0;
            own_vec_r <= 1'b0;
        end
    end

endmodule
