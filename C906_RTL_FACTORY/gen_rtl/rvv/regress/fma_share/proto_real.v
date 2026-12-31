//======================================================================
// proto_real.v -- faithful scalar/vector FP64 sharing prototype.
//
//   proto_dup    : today's structure (the scalar unit owns ufma32 and
//                  ufma64; the vector engine owns its own FP64 core)
//   proto_shared : the 4-layer split candidate (one shared FP64 core
//                  serving both clients, a registered grant arbitrates)
//
// Both prototypes drive their clients from the same stimulus module, so
// the measured difference is the price of the sharing itself.
//======================================================================
module proto_stim(
    input clk, input cpurst_b,
    output reg [63:0]  a_r, b_r, c_r,
    output reg [2:0]   rm_r,
    output reg         fused_r, dqnan_r,
    output reg [127:0] prod_r
);
    always @(posedge clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            a_r <= 64'd0; b_r <= 64'd0; c_r <= 64'd0;
            rm_r <= 3'd0; fused_r <= 1'b0; dqnan_r <= 1'b0; prod_r <= 128'd0;
        end else begin
            a_r <= a_r + 64'd1; b_r <= b_r + 64'd3; c_r <= c_r + 64'd5;
            rm_r <= rm_r + 3'd1; fused_r <= ~fused_r; dqnan_r <= 1'b0;
            prod_r <= {a_r[63:0], b_r[63:0]};
        end
    end
endmodule

// ---------------------------------------------------------------------
module proto_dup(
    input clk, input cpurst_b,
    output [63:0] scalar_wb_data, output [4:0] scalar_fflags,
    output [63:0] vector_result, output [4:0] vector_fflags
);
    wire [63:0]  a_r, b_r, c_r;
    wire [2:0]   rm_r;
    wire         fused_r, dqnan_r;
    wire [127:0] prod_r;
    proto_stim u_stim(.clk(clk), .cpurst_b(cpurst_b), .a_r(a_r), .b_r(b_r),
                       .c_r(c_r), .rm_r(rm_r), .fused_r(fused_r),
                       .dqnan_r(dqnan_r), .prod_r(prod_r));

    // scalar client: the real unit, with its own ufma32 and ufma64
    wire        s_busy;
    wire        s_fp_req_valid, s_fp_resp_ready;
    wire [2:0]  s_fp_req_mode;
    wire [63:0] s_fp_req_a, s_fp_req_b;
    wire        s_wb_req, s_fflags_vld;
    wire        s_wb_grnt = s_wb_req;

    aq_rvv_scalar_fma u_scalar (
        .clk(clk), .cpurst_b(cpurst_b), .kill(1'b0),
        .capture(1'b1), .func(20'd0), .rm(rm_r), .dst(5'd1),
        .srcv0(a_r), .srcv1(b_r), .srcv2(c_r), .dqnan(dqnan_r),
        .busy(s_busy),
        .fp_req_valid(s_fp_req_valid), .fp_req_ready(1'b1),
        .fp_req_mode(s_fp_req_mode), .fp_req_a(s_fp_req_a), .fp_req_b(s_fp_req_b),
        .fp_resp_valid(1'b1), .fp_resp_ready(s_fp_resp_ready),
        .fp_resp_prod(prod_r),
        .ufma_rbus_fpr_wb_req(s_wb_req), .ufma_rbus_fpr_wb_grnt(s_wb_grnt),
        .ufma_rbus_fpr_wb_index(), .ufma_rbus_fpr_wb_data(scalar_wb_data),
        .ufma_rbus_fflags(scalar_fflags), .ufma_rbus_fflags_vld(s_fflags_vld));

    // vector client: its own FP64 core
    wire [63:0] v_res;
    wire [4:0]  v_fl;
    aq_rvv_fp_fma_top #(.EXP_W(11), .FRAC_W(52), .W(162)) u_vec_core (
        .a_fp(a_r), .b_fp(b_r), .c_fp(c_r),
        .prod(prod_r[105:0]), .fma(fused_r), .rm(rm_r),
        .result(v_res), .fflags(v_fl));
    assign vector_result = v_res;
    assign vector_fflags = v_fl;
endmodule

// ---------------------------------------------------------------------
module proto_shared(
    input clk, input cpurst_b,
    output [63:0] scalar_wb_data, output [4:0] scalar_fflags,
    output [63:0] vector_result, output [4:0] vector_fflags
);
    wire [63:0]  a_r, b_r, c_r;
    wire [2:0]   rm_r;
    wire         fused_r, dqnan_r;
    wire [127:0] prod_r;
    proto_stim u_stim(.clk(clk), .cpurst_b(cpurst_b), .a_r(a_r), .b_r(b_r),
                       .c_r(c_r), .rm_r(rm_r), .fused_r(fused_r),
                       .dqnan_r(dqnan_r), .prod_r(prod_r));

    // ---- scalar client: the real unit without its own FP64 core ------
    wire        s_busy;
    wire        s_fp_req_valid, s_fp_resp_ready;
    wire [2:0]  s_fp_req_mode;
    wire [63:0] s_fp_req_a, s_fp_req_b;
    wire        s_wb_req, s_fflags_vld;
    wire        s_wb_grnt = s_wb_req;
    wire [63:0] s_core_a, s_core_b, s_core_c;
    wire [105:0] s_core_prod;
    wire        s_core_fma;
    wire [2:0]  s_core_rm;
    wire [63:0] s_res;
    wire [4:0]  s_fl;

    aq_rvv_scalar_fma_nocore64 u_scalar (
        .clk(clk), .cpurst_b(cpurst_b), .kill(1'b0),
        .capture(1'b1), .func(20'd0), .rm(rm_r), .dst(5'd1),
        .srcv0(a_r), .srcv1(b_r), .srcv2(c_r), .dqnan(dqnan_r),
        .busy(s_busy),
        .fp_req_valid(s_fp_req_valid), .fp_req_ready(1'b1),
        .fp_req_mode(s_fp_req_mode), .fp_req_a(s_fp_req_a), .fp_req_b(s_fp_req_b),
        .fp_resp_valid(1'b1), .fp_resp_ready(s_fp_resp_ready),
        .fp_resp_prod(prod_r),
        .ufma_rbus_fpr_wb_req(s_wb_req), .ufma_rbus_fpr_wb_grnt(s_wb_grnt),
        .ufma_rbus_fpr_wb_index(), .ufma_rbus_fpr_wb_data(scalar_wb_data),
        .ufma_rbus_fflags(scalar_fflags), .ufma_rbus_fflags_vld(s_fflags_vld),
        .core_a(s_core_a), .core_b(s_core_b), .core_c(s_core_c),
        .core_prod(s_core_prod), .core_fma(s_core_fma), .core_rm(s_core_rm),
        .core_res(s_res), .core_fl(s_fl));

    // ---- vector client operands (held by the engine until granted) ---
    wire [63:0]  v_a = a_r, v_b = b_r, v_c = c_r;
    wire [105:0] v_prod = prod_r[105:0];
    wire         v_fma = fused_r;
    wire [2:0]   v_rm  = rm_r;

    // ---- grant: a flop output, as the real arbitration would be ------
    reg  sel_r;   // 1 = the vector client owns the shared core
    always @(posedge clk or negedge cpurst_b) begin
        if (!cpurst_b) sel_r <= 1'b0;
        else           sel_r <= ~sel_r;
    end

    // ---- shared layer-3 core ----------------------------------------
    wire [63:0]  core_a  = sel_r ? v_a    : s_core_a;
    wire [63:0]  core_b  = sel_r ? v_b    : s_core_b;
    wire [63:0]  core_c  = sel_r ? v_c    : s_core_c;
    wire [105:0] core_p  = sel_r ? v_prod : s_core_prod;
    wire         core_f  = sel_r ? v_fma  : s_core_fma;
    wire [2:0]   core_rm = sel_r ? v_rm   : s_core_rm;

    wire [63:0] core_res;
    wire [4:0]  core_fl;

    aq_rvv_fp_fma_top #(.EXP_W(11), .FRAC_W(52), .W(162)) u_shared_core (
        .a_fp(core_a), .b_fp(core_b), .c_fp(core_c),
        .prod(core_p), .fma(core_f), .rm(core_rm),
        .result(core_res), .fflags(core_fl));

    // ---- layer-4 result adapters (per domain) ------------------------
    assign s_res = sel_r ? 64'd0 : core_res;
    assign s_fl  = sel_r ? 5'd0  : core_fl;
    assign vector_result = sel_r ? core_res : 64'd0;
    assign vector_fflags = sel_r ? core_fl  : 5'd0;
endmodule
