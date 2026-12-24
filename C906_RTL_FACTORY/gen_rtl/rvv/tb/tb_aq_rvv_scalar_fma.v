`timescale 1ns/1ps
//======================================================================
// tb_aq_rvv_scalar_fma.v -- A4 scalar FP unit testbench
//
// Emulates the shared product kernel client-1 handshake (raw product
// computed in the TB), drives captures of FMUL/FMADD/FMSUB/FNMSUB/
// FNMADD in single and double precision, and checks the writeback data,
// NaN-boxing, legacy NaN propagation, flags and the kill/drain contract.
// Golden references are precomputed bit patterns derived from IEEE
// semantics and the legacy vfmau propagation rules.
//======================================================================
module tb_aq_rvv_scalar_fma;

reg clk, cpurst_b;
reg kill, capture;
reg [19:0] func;
reg [2:0] rm;
reg [4:0] dst;
reg [63:0] s0, s1, s2;
reg dqnan;
wire busy;
wire fp_req_valid;
reg fp_req_ready;
assign fp_resp_valid = kresp_valid;
wire [2:0] fp_req_mode;
wire [63:0] fp_req_a, fp_req_b;
wire fp_resp_valid;
wire fp_resp_ready;
reg kresp_valid;
reg [127:0] fp_resp_prod;
wire wb_req;
reg wb_grnt;
wire [4:0] wb_index;
wire [63:0] wb_data;
wire [4:0] wb_fflags;
wire wb_fflags_vld;

aq_rvv_scalar_fma dut(
    .clk(clk), .cpurst_b(cpurst_b), .kill(kill),
    .capture(capture), .func(func), .rm(rm), .dst(dst),
    .srcv0(s0), .srcv1(s1), .srcv2(s2), .dqnan(dqnan), .busy(busy),
    .fp_req_valid(fp_req_valid), .fp_req_ready(fp_req_ready),
    .fp_req_mode(fp_req_mode), .fp_req_a(fp_req_a), .fp_req_b(fp_req_b),
    .fp_resp_valid(fp_resp_valid), .fp_resp_ready(fp_resp_ready),
    .fp_resp_prod(fp_resp_prod),
    .ufma_rbus_fpr_wb_req(wb_req), .ufma_rbus_fpr_wb_grnt(wb_grnt),
    .ufma_rbus_fpr_wb_index(wb_index), .ufma_rbus_fpr_wb_data(wb_data),
    .ufma_rbus_fflags(wb_fflags), .ufma_rbus_fflags_vld(wb_fflags_vld));

always #5 clk = ~clk;

integer errors = 0;
integer tests = 0;

// kernel emulation: accept after 0-2 idle cycles, respond after `klat`
// cycles with the exact raw product of the requested mode.
integer klat;
reg [127:0] kprod;
reg [2:0] kmode;
integer kcnt;
reg kpeng;

always @(posedge clk) begin
    if (!cpurst_b) begin
        kresp_valid <= 0; kcnt <= 0; kpeng <= 0; kprod <= 0;
    end
    else begin
        if (fp_req_valid && fp_req_ready && !kpeng) begin
            kpeng <= 1;
            kcnt <= 0;
            kmode <= fp_req_mode;
            if (fp_req_mode == 3'd1) begin
                // fp64: 53x53 in low bits
                kprod <= {22'b0, fp_req_a[52:0]} * {22'b0, fp_req_b[52:0]};
            end
            else begin
                // fp32 tile0 low: 32x32 unsigned
                kprod <= {64'b0, {32'b0, fp_req_a[31:0]} * {32'b0, fp_req_b[31:0]}};
            end
        end
        else if (kpeng) begin
            if (kcnt >= klat && !kresp_valid) begin
                kresp_valid <= 1;
                fp_resp_prod <= kprod;
            end
            else if (kresp_valid && fp_resp_ready) begin
                kresp_valid <= 0;
                kpeng <= 0;
            end
            kcnt <= kcnt + 1;
        end
    end
end

// writeback grant: default immediate
task automatic do_capture(
    input [19:0] f, input [2:0] rmv, input [4:0] d,
    input [63:0] a, input [63:0] b, input [63:0] c);
    begin
        @(negedge clk);
        func = f; rm = rmv; dst = d; s0 = a; s1 = b; s2 = c;
        capture = 1;
        @(negedge clk);
        capture = 0;
    end
endtask

task automatic await_wb(input integer timeout);
    integer t;
    begin
        t = 0;
        while (!wb_req && t < timeout) begin
            @(negedge clk); t = t + 1;
        end
        if (!wb_req) begin
            $display("FAIL timeout waiting for wb_req");
            errors = errors + 1;
        end
    end
endtask

task automatic ck_wb(
    input [127:0] nm, input [63:0] exp_data, input [4:0] exp_ff,
    input [4:0] exp_idx);
    begin
        tests = tests + 1;
        await_wb(100);
        if (wb_req) begin
            if (wb_data !== exp_data || wb_fflags !== exp_ff || wb_index !== exp_idx) begin
                $display("FAIL %0s got=%h/%b idx=%0d exp=%h/%b idx=%0d",
                         nm, wb_data, wb_fflags, wb_index, exp_data, exp_ff, exp_idx);
                errors = errors + 1;
            end
            // grant and check retirement
            wb_grnt = 1;
            @(negedge clk);
            wb_grnt = 0;
            repeat (2) @(negedge clk);
            if (busy) begin
                $display("FAIL %0s busy not cleared after grant", nm);
                errors = errors + 1;
            end
        end
    end
endtask

// func encodings (aq_idu_cfig.h): bit5 single, bit6 double;
// bit0 fused, bit1 sub, bit2 neg
localparam [19:0] FMULS   = 20'b0000000000000010_0_000;
localparam [19:0] FMADDS  = 20'b0000000000000010_0_001;
localparam [19:0] FMSUBS  = 20'b0000000000000010_0_011;
localparam [19:0] FNMSUBS = 20'b0000000000000010_0_111;
localparam [19:0] FNMADDS = 20'b0000000000000010_0_101;
localparam [19:0] FMULD   = 20'b0000000000000100_0_000;
localparam [19:0] FMADDD  = 20'b0000000000000100_0_001;
localparam [19:0] FMSUBD  = 20'b0000000000000100_0_011;
localparam [19:0] FNMSUBD = 20'b0000000000000100_0_111;
localparam [19:0] FNMADDD = 20'b0000000000000100_0_101;

// boxed single helpers
function [63:0] box; input [31:0] x; box = {32'hffffffff, x}; endfunction

initial begin
    clk = 0; cpurst_b = 0; kill = 0; capture = 0;
    fp_req_ready = 1; wb_grnt = 0; dqnan = 1;
    func = 0; rm = 0; dst = 0; s0 = 0; s1 = 0; s2 = 0;
    klat = 1;
    repeat (4) @(negedge clk);
    cpurst_b = 1;
    repeat (2) @(negedge clk);

    //------------------------------------------------------------------
    // basic FP32 multiply: 1.5 * 2.0 = 3.0, boxed writeback
    //------------------------------------------------------------------
    do_capture(FMULS, 3'b000, 5'd7, box(32'h3fc00000), box(32'h40000000), 64'b0);
    ck_wb("fmul.s 1.5*2.0", {32'hffffffff, 32'h40400000}, 5'b00000, 5'd7);

    // fmul.d 1.5 * 2.0 = 3.0
    do_capture(FMULD, 3'b000, 5'd9, 64'h3ff8000000000000, 64'h4000000000000000, 64'b0);
    ck_wb("fmul.d 1.5*2.0", 64'h4008000000000000, 5'b00000, 5'd9);

    // fmadd.s 1.5*2.0 + (-1.0) = 2.0
    do_capture(FMADDS, 3'b000, 5'd3, box(32'h3fc00000), box(32'h40000000), box(32'hbf800000));
    ck_wb("fmadd.s", {32'hffffffff, 32'h40000000}, 5'b00000, 5'd3);

    // fmsub.s 1.5*2.0 - 4.0 = -1.0  (c flipped by sub)
    do_capture(FMSUBS, 3'b000, 5'd4, box(32'h3fc00000), box(32'h40000000), box(32'h40800000));
    ck_wb("fmsub.s", {32'hffffffff, 32'hbf800000}, 5'b00000, 5'd4);

    // fnmadd.s -(1.5*2.0) - 1.0 = -4.0
    do_capture(FNMADDS, 3'b000, 5'd5, box(32'h3fc00000), box(32'h40000000), box(32'h3f800000));
    ck_wb("fnmadd.s", {32'hffffffff, 32'hc0800000}, 5'b00000, 5'd5);

    // fnmsub.s -(1.5*2.0) + 4.0 = +1.0
    do_capture(FNMSUBS, 3'b000, 5'd6, box(32'h3fc00000), box(32'h40000000), box(32'h40800000));
    ck_wb("fnmsub.s", {32'hffffffff, 32'h3f800000}, 5'b00000, 5'd6);

    // fnmadd.d check: -(1.5*2.0) - 1.0 = -4.0
    do_capture(FNMADDD, 3'b000, 5'd8, 64'h3ff8000000000000, 64'h4000000000000000, 64'h3ff0000000000000);
    ck_wb("fnmadd.d", 64'hc010000000000000, 5'b00000, 5'd8);

    //------------------------------------------------------------------
    // exact cancellation sign: fmadd x*y + (-x*y) -> +0 (RNE), -0 (RDN)
    //------------------------------------------------------------------
    do_capture(FMADDD, 3'b000, 5'd1, 64'h3ff0000000000000, 64'h3ff0000000000000, 64'hbff0000000000000);
    ck_wb("fmadd.d cancel rne +0", 64'h0000000000000000, 5'b00000, 5'd1);
    do_capture(FMADDD, 3'b010, 5'd1, 64'h3ff0000000000000, 64'h3ff0000000000000, 64'hbff0000000000000);
    ck_wb("fmadd.d cancel rdn -0", 64'h8000000000000000, 5'b00000, 5'd1);

    //------------------------------------------------------------------
    // legacy NaN propagation, dqnan=1:
    // qnan in operand a (payload sign set) must propagate with sign
    //------------------------------------------------------------------
    do_capture(FMULD, 3'b000, 5'd2, 64'hfff8000000001234, 64'h3ff0000000000000, 64'b0);
    ck_wb("fmul.d qnan prop sign", 64'hfff8000000001234, 5'b00000, 5'd2);

    // qnan in a vs qnan in b: operand 0 wins
    do_capture(FMULD, 3'b000, 5'd2, 64'h7ff8000000001111, 64'hfff8000000002222, 64'b0);
    ck_wb("fmul.d qnan0 priority", 64'h7ff8000000001111, 5'b00000, 5'd2);

    // snan in b only: propagates b payload with quiet bit forced, NV set
    do_capture(FMULD, 3'b000, 5'd2, 64'h3ff0000000000000, 64'hfff0000000000042, 64'b0);
    ck_wb("fmul.d snan b", 64'hfff8000000000042, 5'b10000, 5'd2);

    // snan priority: snan1 (b) beats qnan0 (a)
    do_capture(FMULD, 3'b000, 5'd2, 64'h7ff800000000aaaa, 64'hfff0000000000042, 64'b0);
    ck_wb("fmul.d snan1 beats qnan0", 64'hfff8000000000042, 5'b10000, 5'd2);

    // fma c-operand NaN: qnan c propagates when a/b numeric
    do_capture(FMADDD, 3'b000, 5'd2, 64'h3ff0000000000000, 64'h3ff0000000000000, 64'hfff8000000009999);
    ck_wb("fmadd.d qnan c prop", 64'hfff8000000009999, 5'b00000, 5'd2);

    // fmul must ignore c entirely (c NaN, no fusion): numeric result
    do_capture(FMULD, 3'b000, 5'd2, 64'h3ff8000000000000, 64'h4000000000000000, 64'h7ff8000000000001);
    ck_wb("fmul.d ignores c nan", 64'h4008000000000000, 5'b00000, 5'd2);

    // invalid-op inf*0 with NO nan input: canonical positive qnan + NV
    do_capture(FMULD, 3'b000, 5'd2, 64'h7ff0000000000000, 64'h0000000000000000, 64'b0);
    ck_wb("fmul.d inf*0 canonical", 64'h7ff8000000000000, 5'b10000, 5'd2);

    // inf*0 WITH a qnan input: qnan propagates, NV set
    do_capture(FMADDD, 3'b000, 5'd2, 64'hfff8000000007777, 64'h0000000000000000, 64'h7ff0000000000000);
    // a is qnan (not inf) so no invalid from multiply; but c inf, a nan:
    // product nan -> result nan propagation of a, no NV
    ck_wb("fmadd.d qnan+inf", 64'hfff8000000007777, 5'b00000, 5'd2);

    // dqnan=0: canonical positive qnan regardless of input payload
    dqnan = 0;
    do_capture(FMULD, 3'b000, 5'd2, 64'hfff8000000001234, 64'h3ff0000000000000, 64'b0);
    ck_wb("fmul.d dqnan0 canonical", 64'h7ff8000000000000, 5'b00000, 5'd2);
    dqnan = 1;

    //------------------------------------------------------------------
    // FP32 NaN propagation and boxing
    //------------------------------------------------------------------
    do_capture(FMULS, 3'b000, 5'd2, box(32'hffc01234), box(32'h3f800000), 64'b0);
    ck_wb("fmul.s qnan prop", {32'hffffffff, 32'hffc01234}, 5'b00000, 5'd2);

    // misboxed input: upper bits not all-ones -> canonical qnan
    do_capture(FMULS, 3'b000, 5'd2, {32'hdeadbeef, 32'hffc01234}, box(32'h3f800000), 64'b0);
    ck_wb("fmul.s misboxed canonical", {32'hffffffff, 32'h7fc00000}, 5'b00000, 5'd2);

    // snan single: quiet bit forced, NV set
    do_capture(FMULS, 3'b000, 5'd2, box(32'h3f800000), box(32'hff800042), 64'b0);
    ck_wb("fmul.s snan", {32'hffffffff, 32'hffc00042}, 5'b10000, 5'd2);

    //------------------------------------------------------------------
    // backpressure: writeback held stable until grant
    //------------------------------------------------------------------
    do_capture(FMULD, 3'b000, 5'd10, 64'h3ff8000000000000, 64'h4000000000000000, 64'b0);
    await_wb(100);
    repeat (5) begin
        @(negedge clk);
        if (!wb_req || wb_data !== 64'h4008000000000000) begin
            $display("FAIL wb hold stable got=%h req=%b", wb_data, wb_req);
            errors = errors + 1;
        end
    end
    tests = tests + 1;
    wb_grnt = 1; @(negedge clk); wb_grnt = 0;
    repeat (2) @(negedge clk);

    //------------------------------------------------------------------
    // kill contract: kill before acceptance cancels outright (no wb)
    //------------------------------------------------------------------
    fp_req_ready = 0;   // kernel never accepts
    do_capture(FMULD, 3'b000, 5'd11, 64'h3ff8000000000000, 64'h4000000000000000, 64'b0);
    @(negedge clk); kill = 1;
    @(negedge clk); kill = 0;
    fp_req_ready = 1;
    repeat (6) @(negedge clk);
    tests = tests + 1;
    if (busy || wb_req) begin
        $display("FAIL kill-before-accept did not cancel: busy=%b wb=%b", busy, wb_req);
        errors = errors + 1;
    end

    // kill while in flight: response still drains, no writeback, kernel unstuck
    klat = 4;
    do_capture(FMULD, 3'b000, 5'd12, 64'h3ff8000000000000, 64'h4000000000000000, 64'b0);
    repeat (3) @(negedge clk);   // request accepted, response pending
    kill = 1; @(negedge clk); kill = 0;
    repeat (12) @(negedge clk);
    tests = tests + 1;
    if (busy || wb_req) begin
        $display("FAIL kill-drain: busy=%b wb_req=%b after drain", busy, wb_req);
        errors = errors + 1;
    end
    // kernel must be usable again afterwards
    klat = 1;
    do_capture(FMULD, 3'b000, 5'd13, 64'h3ff8000000000000, 64'h4000000000000000, 64'b0);
    ck_wb("post-kill fmul.d", 64'h4008000000000000, 5'b00000, 5'd13);

    if (errors == 0)
        $display("PASS: aq_rvv_scalar_fma (%0d checks)", tests);
    else
        $display("FAIL: %0d of %0d checks failed", errors, tests);
    $finish;
end

endmodule
