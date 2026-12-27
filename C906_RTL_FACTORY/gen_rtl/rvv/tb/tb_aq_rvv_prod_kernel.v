`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_rvv_prod_kernel unit test (Unified Math A2)
//
//  - shared raw 128-bit product kernel around aq_rvv_mul64, two clients
//  - all seven raw modes: 64x64 int (signed/unsigned/mixed), FP64 raw
//    significand, two int32, four int16, eight int8, two FP32 significands,
//    two FP16 significands
//  - full 128-bit resp_prod/mode/tag echo, response hold under backpressure,
//    single outstanding with same-cycle refill (same client and cross client)
//  - strict client-0 priority, c0_req_ready independent of c0_req_valid,
//    owner-only resp_valid routing
//  - flush: blocks new requests, kills flushable in-flight/held work, lets a
//    non-flushable request drain across the flush; recovery afterwards
//  - exact response latency (1 edge packed, 2 edges two-cycle) and random
//    mode/signedness/backpressure sweep on both clients
//------------------------------------------------------------------------------
module tb_aq_rvv_prod_kernel;

localparam TAG_W = 4;

reg          clk, cpurst_b, flush;

reg          c0_req_valid, c0_req_signed_a, c0_req_signed_b, c0_req_flushable;
reg  [2:0]   c0_req_mode;
reg  [63:0]  c0_req_a, c0_req_b;
reg  [TAG_W-1:0] c0_req_tag;
wire         c0_req_ready, c0_resp_valid;
reg          c0_resp_ready;

reg          c1_req_valid, c1_req_signed_a, c1_req_signed_b, c1_req_flushable;
reg  [2:0]   c1_req_mode;
reg  [63:0]  c1_req_a, c1_req_b;
reg  [TAG_W-1:0] c1_req_tag;
wire         c1_req_ready, c1_resp_valid;
reg          c1_resp_ready;

reg          c2_req_valid, c2_req_signed_a, c2_req_signed_b, c2_req_flushable;
reg  [2:0]   c2_req_mode;
reg  [63:0]  c2_req_a, c2_req_b;
reg  [TAG_W-1:0] c2_req_tag;
wire         c2_req_ready, c2_resp_valid;
reg          c2_resp_ready;

wire [127:0] resp_prod;
wire [2:0]   resp_mode;
wire [TAG_W-1:0] resp_tag;

integer errors;
integer n, k, guard, hold;
reg [127:0] exp_prod;
reg [127:0] hold_p;
reg [63:0]  pa, pb;
reg         sa_r, sb_r;
reg [TAG_W-1:0] tg_r;
reg         sel_r;

aq_rvv_prod_kernel #(.TAG_W(TAG_W)) dut(
    .rvv_clk(clk), .cpurst_b(cpurst_b), .flush(flush),
    .c0_req_valid(c0_req_valid), .c0_req_ready(c0_req_ready),
    .c0_req_mode(c0_req_mode),
    .c0_req_signed_a(c0_req_signed_a), .c0_req_signed_b(c0_req_signed_b),
    .c0_req_a(c0_req_a), .c0_req_b(c0_req_b),
    .c0_req_tag(c0_req_tag), .c0_req_flushable(c0_req_flushable),
    .c0_resp_valid(c0_resp_valid), .c0_resp_ready(c0_resp_ready),
    .c1_req_valid(c1_req_valid), .c1_req_ready(c1_req_ready),
    .c1_req_mode(c1_req_mode),
    .c1_req_signed_a(c1_req_signed_a), .c1_req_signed_b(c1_req_signed_b),
    .c1_req_a(c1_req_a), .c1_req_b(c1_req_b),
    .c1_req_tag(c1_req_tag), .c1_req_flushable(c1_req_flushable),
    .c1_resp_valid(c1_resp_valid), .c1_resp_ready(c1_resp_ready),
    .c2_req_valid(c2_req_valid), .c2_req_ready(c2_req_ready),
    .c2_req_mode(c2_req_mode),
    .c2_req_signed_a(c2_req_signed_a), .c2_req_signed_b(c2_req_signed_b),
    .c2_req_a(c2_req_a), .c2_req_b(c2_req_b),
    .c2_req_tag(c2_req_tag), .c2_req_flushable(c2_req_flushable),
    .c2_resp_valid(c2_resp_valid), .c2_resp_ready(c2_resp_ready),
    .resp_prod(resp_prod), .resp_mode(resp_mode), .resp_tag(resp_tag)
);

task fail;
    input [511:0] msg;
    begin
        $display("FAIL %s mode=%0d sa=%0b sb=%0b a=%h b=%h tag=%h got=%h exp=%h",
                 msg, resp_mode, sa_r, sb_r, pa, pb, resp_tag, resp_prod, exp_prod);
        errors = errors + 1;
    end
endtask

//----------------------------------------------------------------------
// raw product reference for all seven kernel modes
//----------------------------------------------------------------------
task calc_expected;
    input [2:0]  md;
    input        sga, sgb;
    input [63:0] av, bv;
    integer      e;
    reg [127:0]  ea, eb, tp;
    reg [63:0]   la, lb, lp;
    begin
        exp_prod = 128'b0;
        case (md)
        3'd0: begin
            ea = sga ? {{64{av[63]}}, av} : {64'b0, av};
            eb = sgb ? {{64{bv[63]}}, bv} : {64'b0, bv};
            exp_prod = ea * eb;
        end
        3'd1: begin
            // FP64 raw significand: unsigned 64x64 product
            ea = {64'b0, av};
            eb = {64'b0, bv};
            exp_prod = ea * eb;
        end
        3'd2: begin
            // two independent 32x32 products
            for (e = 0; e < 2; e = e + 1) begin
                ea = sga ? {{96{av[32*e+31]}}, av[32*e +: 32]}
                         : {96'b0, av[32*e +: 32]};
                eb = sgb ? {{96{bv[32*e+31]}}, bv[32*e +: 32]}
                         : {96'b0, bv[32*e +: 32]};
                tp = ea * eb;
                exp_prod[64*e +: 64] = tp[63:0];
            end
        end
        3'd3: begin
            // four independent 16x16 products
            for (e = 0; e < 4; e = e + 1) begin
                la = sga ? {{48{av[16*e+15]}}, av[16*e +: 16]}
                         : {48'b0, av[16*e +: 16]};
                lb = sgb ? {{48{bv[16*e+15]}}, bv[16*e +: 16]}
                         : {48'b0, bv[16*e +: 16]};
                lp = la * lb;
                exp_prod[32*e +: 32] = lp[31:0];
            end
        end
        3'd4: begin
            // eight independent 8x8 products
            for (e = 0; e < 8; e = e + 1) begin
                la = sga ? {{56{av[8*e+7]}}, av[8*e +: 8]}
                         : {56'b0, av[8*e +: 8]};
                lb = sgb ? {{56{bv[8*e+7]}}, bv[8*e +: 8]}
                         : {56'b0, bv[8*e +: 8]};
                lp = la * lb;
                exp_prod[16*e +: 16] = lp[15:0];
            end
        end
        3'd5: begin
            // two FP32 raw significands: full 32x32 unsigned per tile
            ea = {64'b0, av[31:0]};  eb = {64'b0, bv[31:0]};
            tp = ea * eb;
            exp_prod[63:0] = tp[63:0];
            ea = {64'b0, av[63:32]}; eb = {64'b0, bv[63:32]};
            tp = ea * eb;
            exp_prod[127:64] = tp[63:0];
        end
        3'd6: begin
            // two FP16 raw significands: full 16x16 unsigned in tile0
            la = {48'b0, av[15:0]};  lb = {48'b0, bv[15:0]};
            lp = la * lb;
            exp_prod[31:0] = lp[31:0];
            la = {48'b0, av[31:16]}; lb = {48'b0, bv[31:16]};
            lp = la * lb;
            exp_prod[63:32] = lp[31:0];
            exp_prod[127:64] = 64'b0;
        end
        default: exp_prod = 128'b0;
        endcase
    end
endtask

//----------------------------------------------------------------------
// one request/response transaction with response backpressure
//----------------------------------------------------------------------
task run_one;
    input        sel;
    input [2:0]  md;
    input        sga, sgb;
    input [63:0] av, bv;
    input [TAG_W-1:0] tg;
    input        fl;
    input integer hold_cycles;
    begin
        sa_r = sga; sb_r = sgb; pa = av; pb = bv; tg_r = tg;
        calc_expected(md, sga, sgb, av, bv);

        @(negedge clk);
        if (sel == 1'b0) begin
            c0_req_valid = 1'b1; c0_req_mode = md;
            c0_req_signed_a = sga; c0_req_signed_b = sgb;
            c0_req_a = av; c0_req_b = bv;
            c0_req_tag = tg; c0_req_flushable = fl;
        end else begin
            c1_req_valid = 1'b1; c1_req_mode = md;
            c1_req_signed_a = sga; c1_req_signed_b = sgb;
            c1_req_a = av; c1_req_b = bv;
            c1_req_tag = tg; c1_req_flushable = fl;
        end
        guard = 0;
        while (!(sel ? c1_req_ready : c0_req_ready) && guard < 40) begin
            @(negedge clk);
            guard = guard + 1;
        end
        if (guard >= 40) fail("req_ready timeout");
        else begin
            @(posedge clk); #1;                 // accepting edge
            @(negedge clk);
            if (sel == 1'b0) c0_req_valid = 1'b0;
            else             c1_req_valid = 1'b0;

            guard = 0;
            while (!(sel ? c1_resp_valid : c0_resp_valid) && guard < 80) begin
                @(posedge clk); #1;
                guard = guard + 1;
            end
            if (guard >= 80) fail("no response");
            else begin
                if (sel == 1'b0 && c1_resp_valid) fail("client 1 valid on client 0 response");
                if (sel == 1'b1 && c0_resp_valid) fail("client 0 valid on client 1 response");
                if (resp_prod !== exp_prod) fail("product");
                if (resp_mode !== md)       fail("mode echo");
                if (resp_tag !== tg)        fail("tag echo");
                hold_p = resp_prod;

                for (hold = 0; hold < hold_cycles; hold = hold + 1) begin
                    @(posedge clk); #1;
                    if (!(sel ? c1_resp_valid : c0_resp_valid))
                        fail("response dropped under backpressure");
                    if (resp_prod !== hold_p) fail("response changed under backpressure");
                    if (resp_mode !== md) fail("mode changed under backpressure");
                    if (resp_tag !== tg)  fail("tag changed under backpressure");
                end

                @(negedge clk);
                if (sel == 1'b0) c0_resp_ready = 1'b1;
                else             c1_resp_ready = 1'b1;
                @(posedge clk); #1;             // response taken
                if (sel == 1'b0 ? c0_resp_valid : c1_resp_valid)
                    fail("response not released after take");
                @(negedge clk);
                if (sel == 1'b0) c0_resp_ready = 1'b0;
                else             c1_resp_ready = 1'b0;
            end
        end
    end
endtask

//----------------------------------------------------------------------
// exact latency check: 1 edge for packed modes, 2 for 64x64 modes
//----------------------------------------------------------------------
task check_latency;
    input        sel;
    input [2:0]  md;
    input integer edges;
    input [63:0] av, bv;
    input [TAG_W-1:0] tg;
    begin
        sa_r = 1'b0; sb_r = 1'b0; pa = av; pb = bv; tg_r = tg;
        calc_expected(md, 1'b0, 1'b0, av, bv);
        @(negedge clk);
        if (sel == 1'b0) begin
            c0_req_valid = 1'b1; c0_req_mode = md;
            c0_req_signed_a = 1'b0; c0_req_signed_b = 1'b0;
            c0_req_a = av; c0_req_b = bv;
            c0_req_tag = tg; c0_req_flushable = 1'b1;
        end else begin
            c1_req_valid = 1'b1; c1_req_mode = md;
            c1_req_signed_a = 1'b0; c1_req_signed_b = 1'b0;
            c1_req_a = av; c1_req_b = bv;
            c1_req_tag = tg; c1_req_flushable = 1'b1;
        end
        #1;
        if (!(sel ? c1_req_ready : c0_req_ready)) fail("latency: not ready");
        @(posedge clk); #1;                     // accept edge
        if (c0_resp_valid || c1_resp_valid) fail("latency: response on accept");
        @(negedge clk);
        if (sel == 1'b0) c0_req_valid = 1'b0;
        else             c1_req_valid = 1'b0;
        #1;
        if (c0_resp_valid || c1_resp_valid) fail("latency: response before compute");

        for (k = 1; k <= edges; k = k + 1) begin
            @(posedge clk); #1;
            if (k < edges) begin
                if (sel ? c1_resp_valid : c0_resp_valid)
                    fail("latency: response too early");
            end else begin
                if (!(sel ? c1_resp_valid : c0_resp_valid))
                    fail("latency: response late");
            end
        end
        if (resp_prod !== exp_prod) fail("latency: product");
        if (resp_mode !== md) fail("latency: mode");
        if (resp_tag !== tg)  fail("latency: tag");

        @(negedge clk);
        if (sel == 1'b0) c0_resp_ready = 1'b1;
        else             c1_resp_ready = 1'b1;
        @(posedge clk); #1;
        @(negedge clk);
        if (sel == 1'b0) c0_resp_ready = 1'b0;
        else             c1_resp_ready = 1'b0;
    end
endtask

initial begin
    clk = 0; cpurst_b = 0; flush = 0;
    c0_req_valid = 0; c0_req_mode = 0; c0_req_signed_a = 0; c0_req_signed_b = 0;
    c0_req_a = 0; c0_req_b = 0; c0_req_tag = 0; c0_req_flushable = 0;
    c0_resp_ready = 0;
    c1_req_valid = 0; c1_req_mode = 0; c1_req_signed_a = 0; c1_req_signed_b = 0;
    c1_req_a = 0; c1_req_b = 0; c1_req_tag = 0; c1_req_flushable = 0;
    c1_resp_ready = 0;
    c2_req_valid = 0; c2_req_mode = 0; c2_req_signed_a = 0; c2_req_signed_b = 0;
    c2_req_a = 0; c2_req_b = 0; c2_req_tag = 0; c2_req_flushable = 0;
    c2_resp_ready = 0;
    sa_r = 0; sb_r = 0; pa = 0; pb = 0; tg_r = 0; sel_r = 0;
    errors = 0;

    repeat (3) @(posedge clk);
    cpurst_b = 1;
    repeat (2) @(posedge clk);
    #1;

    if (!c0_req_ready || !c1_req_ready) fail("not ready after reset");
    if (c0_resp_valid || c1_resp_valid)  fail("spurious response after reset");

    //--------------------------------------------------------------
    // 1. ready/valid arbitration convention
    //--------------------------------------------------------------
    @(negedge clk);
    c0_req_valid = 1'b0;
    #1;
    if (!c0_req_ready) fail("c0_ready low while idle");
    if (!c1_req_ready) fail("c1_ready low while c0 invalid");
    c0_req_valid = 1'b1;
    #1;
    if (!c0_req_ready) fail("c0_ready depends on c0_valid");
    if (c1_req_ready)  fail("c1_ready high while c0 valid");
    c0_req_valid = 1'b0;
    #1;
    if (!c1_req_ready) fail("c1_ready did not recover");
    @(posedge clk); #1;
    if (c0_resp_valid || c1_resp_valid) fail("stray request accepted");

    //--------------------------------------------------------------
    // 2. exact latency and full raw product for every mode
    //--------------------------------------------------------------
    check_latency(1'b0, 3'd0, 2, 64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 4'h1);
    check_latency(1'b0, 3'd1, 2, 64'h8000000000000003, 64'hFFFFFFFFFFFFFFFD, 4'h2);
    check_latency(1'b0, 3'd2, 1, 64'h80000000FFFFFFFF, 64'h00000002FFFFFFFF, 4'h3);
    check_latency(1'b1, 3'd3, 1, 64'h8001FFFF8000FFFF, 64'hFFFF000280000002, 4'h4);
    check_latency(1'b1, 3'd4, 1, 64'h80FF7F017F80FF01, 64'hFFFF0201FF800102, 4'h5);
    check_latency(1'b1, 3'd5, 1, 64'h80000001FFFFFFFF, 64'hFFFFFFFF80000002, 4'h6);
    check_latency(1'b1, 3'd6, 1, 64'hFFFFFFFFFFFF8001, 64'h000000008000FFFF, 4'h7);

    //--------------------------------------------------------------
    // 3. directed extremes, both clients, response backpressure
    //--------------------------------------------------------------
    run_one(1'b0, 3'd0, 1'b0, 1'b0, 64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 4'h1, 1'b1, 0);
    run_one(1'b0, 3'd0, 1'b1, 1'b1, 64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 4'h2, 1'b1, 3);
    run_one(1'b1, 3'd0, 1'b1, 1'b1, 64'h8000000000000000, 64'h8000000000000000, 4'h3, 1'b1, 1);
    run_one(1'b1, 3'd0, 1'b1, 1'b0, 64'h8000000000000000, 64'h0000000000000002, 4'h4, 1'b1, 2);
    run_one(1'b0, 3'd0, 1'b0, 1'b1, 64'h0000000000000001, 64'hFFFFFFFFFFFFFFFF, 4'h5, 1'b1, 0);

    run_one(1'b0, 3'd1, 1'b1, 1'b1, 64'h001FFFFFFFFFFFFF, 64'h0000000000ABCDEF, 4'h6, 1'b1, 1);
    run_one(1'b1, 3'd1, 1'b0, 1'b0, 64'hFFFFFFFFFFFFFFFF, 64'h8000000000000001, 4'h7, 1'b1, 2);

    run_one(1'b0, 3'd2, 1'b1, 1'b1, 64'h8000000080000000, 64'hFFFFFFFF00000002, 4'h8, 1'b1, 1);
    run_one(1'b1, 3'd2, 1'b1, 1'b0, 64'h8000000080000000, 64'hFFFFFFFF00000002, 4'h9, 1'b1, 2);
    run_one(1'b0, 3'd2, 1'b0, 1'b0, 64'hFFFFFFFF12345678, 64'hFFFFFFFF9ABCDEF0, 4'hA, 1'b1, 0);

    run_one(1'b0, 3'd3, 1'b1, 1'b1, 64'h8000FFFF80007FFF, 64'hFFFF0002FFFF8001, 4'hB, 1'b1, 2);
    run_one(1'b1, 3'd3, 1'b1, 1'b0, 64'h8000FFFF80007FFF, 64'hFFFF0002FFFF8001, 4'hC, 1'b1, 1);
    run_one(1'b0, 3'd3, 1'b0, 1'b0, 64'hFFFF12345678ABCD, 64'h5678ABCD9ABCDEF0, 4'hD, 1'b1, 0);

    run_one(1'b0, 3'd4, 1'b1, 1'b1, 64'h80FF7F01807F80FF, 64'hFF0201FF02018002, 4'hE, 1'b1, 1);
    run_one(1'b1, 3'd4, 1'b0, 1'b1, 64'h80FF7F01807F80FF, 64'hFF0201FF02018002, 4'hF, 1'b1, 2);
    run_one(1'b0, 3'd4, 1'b0, 1'b0, 64'hFFFFFFFF01020304, 64'h01020304FFFFFFFF, 4'h1, 1'b1, 0);

    run_one(1'b0, 3'd5, 1'b1, 1'b1, 64'h01000001FFFFFFFE, 64'h80000003FFFFFFFD, 4'h2, 1'b1, 1);
    run_one(1'b1, 3'd5, 1'b0, 1'b0, 64'hFFFFFFFF00000001, 64'h80000000FFFF0001, 4'h3, 1'b1, 2);

    run_one(1'b0, 3'd6, 1'b1, 1'b1, 64'hFFFF8001FFFF8000, 64'h0002FFFFFFFF0003, 4'h4, 1'b1, 1);
    run_one(1'b1, 3'd6, 1'b0, 1'b0, 64'hFFFFFFFF1234ABCD, 64'h00000000FEDC8001, 4'h5, 1'b1, 2);

    //--------------------------------------------------------------
    // 4. same-cycle refill on a held response (same client)
    //--------------------------------------------------------------
    calc_expected(3'd2, 1'b0, 1'b0, 64'h123456789ABCDEF0, 64'h0F1E2D3C4B5A6978);
    exp_prod = exp_prod; // keep first expectation in hold_p below
    @(negedge clk);
    c0_req_valid = 1'b1; c0_req_mode = 3'd2;
    c0_req_signed_a = 1'b0; c0_req_signed_b = 1'b0;
    c0_req_a = 64'h123456789ABCDEF0; c0_req_b = 64'h0F1E2D3C4B5A6978;
    c0_req_tag = 4'h6; c0_req_flushable = 1'b1;
    @(posedge clk); #1;
    @(negedge clk); c0_req_valid = 1'b0;
    guard = 0;
    while (!c0_resp_valid && guard < 40) begin @(posedge clk); #1; guard = guard + 1; end
    if (!c0_resp_valid) fail("refill: first response missing");
    if (resp_prod !== exp_prod) fail("refill: first product");
    hold_p = resp_prod;

    // Present R2 and take R1 on the same edge.
    calc_expected(3'd3, 1'b1, 1'b0, 64'h80017FFF8000FFFF, 64'h7FFF8001FFFF0002);
    @(negedge clk);
    c0_resp_ready = 1'b1;
    c0_req_valid = 1'b1; c0_req_mode = 3'd3;
    c0_req_signed_a = 1'b1; c0_req_signed_b = 1'b0;
    c0_req_a = 64'h80017FFF8000FFFF; c0_req_b = 64'h7FFF8001FFFF0002;
    c0_req_tag = 4'h9; c0_req_flushable = 1'b1;
    #1;
    if (!c0_req_ready) fail("refill: c0 not ready on response take");
    if (resp_prod !== hold_p) fail("refill: old response corrupted before take");
    @(posedge clk); #1;
    if (c0_resp_valid) fail("refill: old response still valid after refill");
    @(negedge clk);
    c0_req_valid = 1'b0; c0_resp_ready = 1'b0;
    guard = 0;
    while (!c0_resp_valid && guard < 40) begin @(posedge clk); #1; guard = guard + 1; end
    if (!c0_resp_valid) fail("refill: second response missing");
    if (resp_prod !== exp_prod) fail("refill: second product");
    if (resp_mode !== 3'd3) fail("refill: second mode");
    if (resp_tag !== 4'h9) fail("refill: second tag");
    @(negedge clk); c0_resp_ready = 1'b1;
    @(posedge clk); #1;
    @(negedge clk); c0_resp_ready = 1'b0;

    //--------------------------------------------------------------
    // 5. strict priority + cross-client refill
    //--------------------------------------------------------------
    // c0 = mode 2, c1 = mode 4, both valid
    calc_expected(3'd2, 1'b0, 1'b0, 64'h1111222233334444, 64'h5555666677778888);
    @(negedge clk);
    c0_req_valid = 1'b1; c0_req_mode = 3'd2;
    c0_req_signed_a = 1'b0; c0_req_signed_b = 1'b0;
    c0_req_a = 64'h1111222233334444; c0_req_b = 64'h5555666677778888;
    c0_req_tag = 4'hA; c0_req_flushable = 1'b1;
    c1_req_valid = 1'b1; c1_req_mode = 3'd4;
    c1_req_signed_a = 1'b0; c1_req_signed_b = 1'b0;
    c1_req_a = 64'h0F1E2D3C4B5A6978; c1_req_b = 64'h8090A0B0C0D0E0F0;
    c1_req_tag = 4'hB; c1_req_flushable = 1'b1;
    #1;
    if (!c0_req_ready) fail("priority: c0 not ready");
    if (c1_req_ready)  fail("priority: c1 ready with c0 valid");
    @(posedge clk); #1;
    @(negedge clk); c0_req_valid = 1'b0;
    #1;
    if (c1_req_ready) fail("priority: c1 ready while c0 active");
    guard = 0;
    while (!c0_resp_valid && guard < 40) begin @(posedge clk); #1; guard = guard + 1; end
    if (!c0_resp_valid) fail("priority: c0 response missing");
    if (resp_prod !== exp_prod) fail("priority: c0 product");
    if (resp_tag !== 4'hA) fail("priority: c0 tag");
    if (c1_resp_valid) fail("priority: client 1 response valid");
    // Taking c0's response frees the kernel for the waiting c1 request on
    // the same edge.
    @(negedge clk);
    c0_resp_ready = 1'b1;
    #1;
    if (!c1_req_ready) fail("cross refill: c1 not ready on c0 take");
    @(posedge clk); #1;
    if (c0_resp_valid) fail("cross refill: c0 response not taken");
    @(negedge clk);
    c0_resp_ready = 1'b0; c1_req_valid = 1'b0;
    calc_expected(3'd4, 1'b0, 1'b0, 64'h0F1E2D3C4B5A6978, 64'h8090A0B0C0D0E0F0);
    guard = 0;
    while (!c1_resp_valid && guard < 40) begin @(posedge clk); #1; guard = guard + 1; end
    if (!c1_resp_valid) fail("cross refill: c1 response missing");
    if (resp_prod !== exp_prod) fail("cross refill: c1 product");
    if (resp_mode !== 3'd4) fail("cross refill: c1 mode");
    if (resp_tag !== 4'hB) fail("cross refill: c1 tag");
    if (c0_resp_valid) fail("cross refill: c0 valid during c1 response");
    @(negedge clk); c1_resp_ready = 1'b1;
    @(posedge clk); #1;
    @(negedge clk); c1_resp_ready = 1'b0;

    //--------------------------------------------------------------
    // 6. flush: kill flushable in-flight request
    //--------------------------------------------------------------
    calc_expected(3'd0, 1'b1, 1'b1, 64'h8123456789ABCDEF, 64'hFEDCBA9876543210);
    @(negedge clk);
    c0_req_valid = 1'b1; c0_req_mode = 3'd0;
    c0_req_signed_a = 1'b1; c0_req_signed_b = 1'b1;
    c0_req_a = 64'h8123456789ABCDEF; c0_req_b = 64'hFEDCBA9876543210;
    c0_req_tag = 4'hC; c0_req_flushable = 1'b1;
    @(posedge clk); #1;                         // accept
    @(negedge clk); c0_req_valid = 1'b0;
    @(posedge clk); #1;                         // phase 0
    if (c0_resp_valid) fail("flush: early response");
    @(negedge clk);
    flush = 1'b1;
    #1;
    if (c0_req_ready) fail("flush: ready high during flush");
    if (c0_resp_valid) fail("flush: response visible during flush kill");
    @(posedge clk); #1;                         // flush edge
    @(negedge clk); flush = 1'b0;
    #1;
    if (!c0_req_ready || !c1_req_ready) fail("flush: not ready after flush");
    repeat (3) begin
        @(posedge clk); #1;
        if (c0_resp_valid || c1_resp_valid) fail("flush: killed request leaked");
    end
    run_one(1'b0, 3'd2, 1'b0, 1'b0, 64'h00000000FFFF0001, 64'h00000000FFFF0001, 4'hD, 1'b1, 0);

    //--------------------------------------------------------------
    // 7. flush: kill a held flushable response (client 1)
    //--------------------------------------------------------------
    calc_expected(3'd2, 1'b0, 1'b0, 64'hA5A5A5A55A5A5A5A, 64'h0123456789ABCDEF);
    @(negedge clk);
    c1_req_valid = 1'b1; c1_req_mode = 3'd2;
    c1_req_signed_a = 1'b0; c1_req_signed_b = 1'b0;
    c1_req_a = 64'hA5A5A5A55A5A5A5A; c1_req_b = 64'h0123456789ABCDEF;
    c1_req_tag = 4'hE; c1_req_flushable = 1'b1;
    @(posedge clk); #1;
    @(negedge clk); c1_req_valid = 1'b0;
    guard = 0;
    while (!c1_resp_valid && guard < 40) begin @(posedge clk); #1; guard = guard + 1; end
    if (!c1_resp_valid) fail("flush-held: response missing");
    if (resp_prod !== exp_prod) fail("flush-held: product");
    @(negedge clk); flush = 1'b1;
    #1;
    if (c1_resp_valid) fail("flush-held: response visible during kill");
    @(posedge clk); #1;
    @(negedge clk); flush = 1'b0;
    #1;
    if (!c1_req_ready) fail("flush-held: not ready after kill");
    @(posedge clk); #1;
    if (c1_resp_valid) fail("flush-held: response survived kill");

    //--------------------------------------------------------------
    // 8. non-flushable request drains across flush (client 1)
    //--------------------------------------------------------------
    calc_expected(3'd0, 1'b0, 1'b0, 64'h0F0F0F0F0F0F0F0F, 64'h123456789ABCDEF0);
    @(negedge clk);
    c1_req_valid = 1'b1; c1_req_mode = 3'd0;
    c1_req_signed_a = 1'b0; c1_req_signed_b = 1'b0;
    c1_req_a = 64'h0F0F0F0F0F0F0F0F; c1_req_b = 64'h123456789ABCDEF0;
    c1_req_tag = 4'hF; c1_req_flushable = 1'b0;
    @(posedge clk); #1;                         // accept
    @(negedge clk); c1_req_valid = 1'b0;
    @(posedge clk); #1;                         // phase 0
    if (c1_resp_valid) fail("drain: early response");
    @(negedge clk);
    flush = 1'b1;
    // A new client-0 request offered during the flush must be blocked.
    c0_req_valid = 1'b1; c0_req_mode = 3'd2;
    c0_req_signed_a = 1'b0; c0_req_signed_b = 1'b0;
    c0_req_a = 64'h5555AAAA5555AAAA; c0_req_b = 64'hAAAA5555AAAA5555;
    c0_req_tag = 4'h3; c0_req_flushable = 1'b1;
    #1;
    if (c0_req_ready || c1_req_ready) fail("drain: ready high during flush");
    @(posedge clk); #1;                         // completion edge during flush
    if (!c1_resp_valid) fail("drain: non-flushable response killed");
    if (resp_prod !== exp_prod) fail("drain: product");
    if (resp_mode !== 3'd0) fail("drain: mode");
    if (resp_tag !== 4'hF) fail("drain: tag");
    if (c0_resp_valid) fail("drain: client 0 response during flush");
    if (c0_req_ready) fail("drain: new request accepted during flush");
    // Drain the response while flush is still asserted; new requests stay
    // blocked until flush is released.
    @(negedge clk);
    c1_resp_ready = 1'b1; c0_req_valid = 1'b0;
    #1;
    if (c0_req_ready) fail("drain: new ready during flush take");
    @(posedge clk); #1;
    if (c1_resp_valid) fail("drain: response not taken during flush");
    @(negedge clk);
    c1_resp_ready = 1'b0; flush = 1'b0;
    #1;
    if (!c0_req_ready || !c1_req_ready) fail("drain: not ready after flush");
    @(posedge clk); #1;
    if (c0_resp_valid || c1_resp_valid) fail("drain: stray response");

    //--------------------------------------------------------------
    // 9. random sweep over modes, signedness, clients and backpressure
    //--------------------------------------------------------------
    for (k = 0; k < 7; k = k + 1) begin
        for (n = 0; n < 12; n = n + 1) begin
            pa = {$random, $random};
            pb = {$random, $random};
            sa_r = $random & 1;
            sb_r = $random & 1;
            tg_r = $random;
            sel_r = k[0] ^ n[0];
            run_one(sel_r, k[2:0], sa_r, sb_r, pa, pb, tg_r, 1'b1, n % 3);
        end
    end

    //--------------------------------------------------------------
    // 10. client 2 (c2): priority, mode-3/5 product, flush kill
    //--------------------------------------------------------------
    @(negedge clk);
    #1;
    if (!c2_req_ready) fail("c2 not ready at idle");
    c1_req_valid = 1'b1;
    #1;
    if (!c1_req_ready) fail("c1 not ready");
    if (c2_req_ready)  fail("c2 ready with c1 valid");
    c0_req_valid = 1'b1;
    #1;
    if (!c0_req_ready) fail("c0 not ready");
    if (c1_req_ready)  fail("c1 ready with c0 valid");
    if (c2_req_ready)  fail("c2 ready with c0 valid");
    c0_req_valid = 1'b0; c1_req_valid = 1'b0;
    #1;
    if (!c2_req_ready) fail("c2 not ready after idle");
    @(posedge clk); #1;
    if (c0_resp_valid || c1_resp_valid || c2_resp_valid)
        fail("c2 priority: stray response");

    // basic mode-3 product
    calc_expected(3'd3, 1'b0, 1'b0, 64'h8001FFFF80007FFF, 64'hFFFF0002FFFF8001);
    @(negedge clk);
    c2_req_valid = 1'b1; c2_req_mode = 3'd3;
    c2_req_signed_a = 1'b0; c2_req_signed_b = 1'b0;
    c2_req_a = 64'h8001FFFF80007FFF; c2_req_b = 64'hFFFF0002FFFF8001;
    c2_req_tag = 4'h5; c2_req_flushable = 1'b1;
    #1;
    if (!c2_req_ready) fail("c2 basic: not ready");
    @(posedge clk); #1;
    if (c0_resp_valid || c1_resp_valid || c2_resp_valid)
        fail("c2 basic: response on accept");
    @(negedge clk); c2_req_valid = 1'b0;
    guard = 0;
    while (!c2_resp_valid && guard < 40) begin @(posedge clk); #1; guard = guard + 1; end
    if (!c2_resp_valid) fail("c2 basic: no response");
    if (c0_resp_valid || c1_resp_valid) fail("c2 basic: wrong client valid");
    if (resp_prod !== exp_prod) fail("c2 basic: product");
    if (resp_mode !== 3'd3) fail("c2 basic: mode echo");
    if (resp_tag !== 4'h5) fail("c2 basic: tag echo");
    @(negedge clk); c2_resp_ready = 1'b1;
    @(posedge clk); #1;
    if (c2_resp_valid) fail("c2 basic: response not released");
    @(negedge clk); c2_resp_ready = 1'b0;

    // mode-5 product
    calc_expected(3'd5, 1'b0, 1'b0, 64'h807FFFFF7FFFFFFE, 64'h00000003FFFFFFFD);
    @(negedge clk);
    c2_req_valid = 1'b1; c2_req_mode = 3'd5;
    c2_req_signed_a = 1'b0; c2_req_signed_b = 1'b0;
    c2_req_a = 64'h807FFFFF7FFFFFFE; c2_req_b = 64'h00000003FFFFFFFD;
    c2_req_tag = 4'h6; c2_req_flushable = 1'b1;
    #1;
    if (!c2_req_ready) fail("c2 mode5: not ready");
    @(posedge clk); #1;
    @(negedge clk); c2_req_valid = 1'b0;
    guard = 0;
    while (!c2_resp_valid && guard < 40) begin @(posedge clk); #1; guard = guard + 1; end
    if (!c2_resp_valid) fail("c2 mode5: no response");
    if (resp_prod !== exp_prod) fail("c2 mode5: product");
    if (resp_mode !== 3'd5) fail("c2 mode5: mode echo");
    if (resp_tag !== 4'h6) fail("c2 mode5: tag echo");
    @(negedge clk); c2_resp_ready = 1'b1;
    @(posedge clk); #1;
    if (c2_resp_valid) fail("c2 mode5: response not released");
    @(negedge clk); c2_resp_ready = 1'b0;

    // flush kills an in-flight flushable c2 request (mode 0, 2 edges)
    calc_expected(3'd0, 1'b0, 1'b0, 64'h8123456789ABCDEF, 64'hFEDCBA9876543210);
    @(negedge clk);
    c2_req_valid = 1'b1; c2_req_mode = 3'd0;
    c2_req_signed_a = 1'b0; c2_req_signed_b = 1'b0;
    c2_req_a = 64'h8123456789ABCDEF; c2_req_b = 64'hFEDCBA9876543210;
    c2_req_tag = 4'h7; c2_req_flushable = 1'b1;
    @(posedge clk); #1;
    @(negedge clk); c2_req_valid = 1'b0;
    @(posedge clk); #1;                         // phase 0
    if (c2_resp_valid) fail("c2 flush: early response");
    @(negedge clk); flush = 1'b1;
    #1;
    if (c2_req_ready) fail("c2 flush: ready during flush");
    if (c2_resp_valid) fail("c2 flush: response visible during kill");
    @(posedge clk); #1;
    @(negedge clk); flush = 1'b0;
    #1;
    if (!c2_req_ready) fail("c2 flush: not ready after flush");
    repeat (3) begin
        @(posedge clk); #1;
        if (c2_resp_valid) fail("c2 flush: killed request leaked");
    end

    if (errors == 0)
        $display("PASS: aq_rvv_prod_kernel / raw 128-bit modes, arbitration, flush");
    else
        $display("FAIL: %0d checks failed", errors);
    $finish;
end

always #5 clk = ~clk;

endmodule
