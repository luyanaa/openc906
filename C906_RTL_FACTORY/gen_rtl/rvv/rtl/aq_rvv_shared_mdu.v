//======================================================================
// aq_rvv_shared_mdu.v -- scalar/vector shared integer MDU (R3)
//
// One aq_rvv_int_mdu instance serves the scalar fixed-point backend (the
// legacy IU MDU) and the vector engine.  Exactly one request is in the
// kernel at a time and the kernel response is routed to its owner, so an
// owner latch is held from acceptance until the response is consumed.
//
// Arbitration
//   - scalar has strict priority when both clients are valid;
//   - scalar_ready never depends combinationally on scalar_valid (the IU
//     EX1 path must not see a valid -> ready loop);
//   - vec_ready may depend on !scalar_valid;
//   - a client fires only when no owner is registered, so a held response
//     can never be overwritten in the same cycle.
//
// Flush (the core-supplied cancellation, rtu_yy_xx_flush back-end edge)
//   - the kernel is flushed only while it is owned by the vector client:
//     a vector request or its pending response is cancelled;
//   - vector acceptance is blocked while flush is asserted;
//   - scalar work survives the cancellation: an accepted scalar request keeps
//     running in the kernel and its response drains normally, matching the
//     legacy contract that the request already completed EX1.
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
    output [63:0]       vec_resp_data
);

    //------------------------------------------------------------------
    // owner latch: the kernel serves one client from accept to response
    //------------------------------------------------------------------
    reg  own_scl_r;
    reg  own_vec_r;
    wire own_none = ~own_scl_r & ~own_vec_r;

    // Only vector-owned kernel state is killed.  own_vec_r is still set
    // during the flush cycle, so a scalar request started in that same
    // cycle is never seen by the kernel flush.
    wire kern_flush = flush & own_vec_r;

    wire scl_fire = scalar_valid & own_none & ~kern_flush;
    wire vec_fire = vec_valid    & own_none & ~kern_flush & ~flush & ~scalar_valid;

    // scalar_ready is a pure state decode: no scalar_valid term.
    assign scalar_ready = own_none & ~kern_flush;
    assign vec_ready    = own_none & ~kern_flush & ~flush & ~scalar_valid;

    //------------------------------------------------------------------
    // the single kernel
    //------------------------------------------------------------------
    wire        kern_valid = scl_fire | vec_fire;
    wire [3:0]  kern_op    = scl_fire ? scalar_op  : vec_op;
    wire [2:0]  kern_sew   = scl_fire ? scalar_sew : vec_sew;
    wire [63:0] kern_a     = scl_fire ? scalar_a   : vec_a;
    wire [63:0] kern_b     = scl_fire ? scalar_b   : vec_b;
    wire [63:0] kern_c     = scl_fire ? scalar_c   : vec_c;

    wire        kern_resp_valid;
    wire [63:0] kern_resp_data;

    wire kern_resp_ready = (own_scl_r & scalar_resp_ready) |
                           (own_vec_r & vec_resp_ready);

    //------------------------------------------------------------------
    // shared raw 128-bit product kernel (A2)
    //   Client 0 is the integer MDU product path.  Client 1 is the raw
    //   product slot reserved for the later widening/FP significand
    //   consumers (A3-A5); until they are wired it is tied off.
    //------------------------------------------------------------------
    wire        prod_req_valid, prod_req_ready;
    wire [2:0]  prod_req_mode;
    wire        prod_req_signed_a, prod_req_signed_b;
    wire [63:0] prod_req_a, prod_req_b;
    wire        prod_resp_valid, prod_resp_ready;
    wire [127:0] prod_resp_prod;

    aq_rvv_prod_kernel #(.TAG_W(4)) u_prod(
        .rvv_clk            (rvv_clk),
        .cpurst_b           (cpurst_b),
        .flush              (kern_flush),
        .c0_req_valid       (prod_req_valid),
        .c0_req_ready       (prod_req_ready),
        .c0_req_mode        (prod_req_mode),
        .c0_req_signed_a    (prod_req_signed_a),
        .c0_req_signed_b    (prod_req_signed_b),
        .c0_req_a           (prod_req_a),
        .c0_req_b           (prod_req_b),
        .c0_req_tag         (4'd0),
        .c0_req_flushable   (1'b1),
        .c0_resp_valid      (prod_resp_valid),
        .c0_resp_ready      (prod_resp_ready),
        .c1_req_valid       (1'b0),
        .c1_req_ready       (),
        .c1_req_mode        (3'd0),
        .c1_req_signed_a    (1'b0),
        .c1_req_signed_b    (1'b0),
        .c1_req_a           (64'd0),
        .c1_req_b           (64'd0),
        .c1_req_tag         (4'd0),
        .c1_req_flushable   (1'b0),
        .c1_resp_valid      (),
        .c1_resp_ready      (1'b0),
        .resp_prod          (prod_resp_prod),
        .resp_mode          (),
        .resp_tag           ()
    );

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
