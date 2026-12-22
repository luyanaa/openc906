`timescale 1ns/1ps
`include "aq_rvv_cfig.h"
//------------------------------------------------------------------------------
// aq_rvv_int_mdu unit test (R3)
//
// Reference model: an independent per-element 128-bit computation of every
// op (MUL/MULHU/MULH/MULHSU/MAC/NMSAC/MADD/NMSUB/DIVU/DIV/REMU/REM) at every
// SEW (e8/e16/e32/e64).  resp_data carries all packed elements of the beat.
//
// Coverage
//  - all 12 ops x all 4 SEWs x directed extreme patterns + random patterns
//  - packed low/high half extraction per element
//  - mixed-sign MULHSU
//  - MAC family modulo-2^SEW wrap
//  - division: zero divisor, INT_MIN/-1, signed truncation toward zero,
//    remainder sign = dividend sign
//  - response held until handshake, backpressure, data stability
//  - request accepted in the same cycle the previous response is consumed
//  - flush kills the engine and any held response, engine recovers
//------------------------------------------------------------------------------
module tb_aq_rvv_int_mdu;

reg          clk, cpurst_b, flush;
reg          req_valid, resp_ready;
reg  [3:0]   req_op;
reg  [2:0]   req_sew;
reg  [63:0]  req_a, req_b, req_c;
wire         req_ready;
wire         resp_valid;
wire [63:0]  resp_data;

integer errors;
integer n, s, k, guard, hold;
reg [63:0] pa [0:7], pb [0:7], pc [0:7];
reg [63:0] exp64, got64;

wire         p_req_valid, p_req_ready;
wire [2:0]   p_req_mode;
wire         p_req_signed_a, p_req_signed_b;
wire [63:0]  p_req_a, p_req_b;
wire         p_resp_valid, p_resp_ready;
wire [127:0] p_resp_prod;

aq_rvv_prod_kernel #(.TAG_W(4)) u_prod(
    .rvv_clk(clk), .cpurst_b(cpurst_b), .flush(flush),
    .c0_req_valid(p_req_valid), .c0_req_ready(p_req_ready),
    .c0_req_mode(p_req_mode),
    .c0_req_signed_a(p_req_signed_a), .c0_req_signed_b(p_req_signed_b),
    .c0_req_a(p_req_a), .c0_req_b(p_req_b),
    .c0_req_tag(4'd0), .c0_req_flushable(1'b1),
    .c0_resp_valid(p_resp_valid), .c0_resp_ready(p_resp_ready),
    .c1_req_valid(1'b0), .c1_req_ready(),
    .c1_req_mode(3'd0), .c1_req_signed_a(1'b0), .c1_req_signed_b(1'b0),
    .c1_req_a(64'd0), .c1_req_b(64'd0),
    .c1_req_tag(4'd0), .c1_req_flushable(1'b0),
    .c1_resp_valid(), .c1_resp_ready(1'b0),
    .resp_prod(p_resp_prod), .resp_mode(), .resp_tag()
);

aq_rvv_int_mdu dut(
    .rvv_clk(clk), .cpurst_b(cpurst_b), .flush(flush),
    .req_valid(req_valid), .req_ready(req_ready),
    .req_op(req_op), .req_sew(req_sew),
    .req_a(req_a), .req_b(req_b), .req_c(req_c),
    .prod_req_valid(p_req_valid), .prod_req_ready(p_req_ready),
    .prod_req_mode(p_req_mode),
    .prod_req_signed_a(p_req_signed_a), .prod_req_signed_b(p_req_signed_b),
    .prod_req_a(p_req_a), .prod_req_b(p_req_b),
    .prod_resp_valid(p_resp_valid), .prod_resp_ready(p_resp_ready),
    .prod_resp_prod(p_resp_prod),
    .resp_valid(resp_valid), .resp_ready(resp_ready), .resp_data(resp_data)
);

task fail;
    input [511:0] msg;
    begin
        $display("FAIL %s op=%0d sew=%0d a=%h b=%h c=%h got=%h exp=%h",
                 msg, req_op, req_sew, req_a, req_b, req_c, resp_data, exp64);
        errors = errors + 1;
    end
endtask

//----------------------------------------------------------------------
// per-element reference
//----------------------------------------------------------------------
function [63:0] exp_elem;
    input [3:0]  op;
    input [2:0]  sew;
    input [63:0] eav, ebv, ecv;   // element value already in the low bits
    integer      ew;
    reg [127:0]  m, sa, sb, prod, low, lo_bc, res, ua, ub, uq, ur;
    reg          sga, sgb, neg_q;
    begin
        ew    = (sew == 3'd0) ? 8 : (sew == 3'd1) ? 16 : (sew == 3'd2) ? 32 : 64;
        m     = {64'b0, (sew == 3'd3) ? {64{1'b1}}
                                      : ((64'h1 << ew) - 64'h1)};
        exp_elem = 64'b0;

        if (op[3]) begin
            // division: magnitude division plus sign restoration
            sga = (op == 4'd9) || (op == 4'd11);
            ua  = (sga && eav[ew-1]) ? ((128'h1 << ew) - {64'b0, eav}) : {64'b0, eav};
            ub  = (sga && ebv[ew-1]) ? ((128'h1 << ew) - {64'b0, ebv}) : {64'b0, ebv};
            if (ub == 128'd0) begin
                // divide by zero: quotient all ones, remainder = dividend
                exp_elem = op[1] ? (eav & m[63:0]) : {64{1'b1}};
            end
            else begin
                uq    = ua / ub;
                ur    = ua % ub;
                neg_q = sga && (eav[ew-1] ^ ebv[ew-1]);
                res   = op[1] ? (sga && eav[ew-1] ? (~ur + 128'h1) : ur)
                              : (neg_q ? (~uq + 128'h1) : uq);
                exp_elem = res & m[63:0];
            end
        end
        else begin
            sga = (op == 4'd2) || (op == 4'd3);
            sgb = (op == 4'd2);
            sa  = {64'b0, eav};
            sb  = {64'b0, ebv};
            if (sga && eav[ew-1]) sa = sa - (128'h1 << ew);
            if (sgb && ebv[ew-1]) sb = sb - (128'h1 << ew);
            prod  = sa * sb;
            low   = prod & m;
            lo_bc = {64'b0, ebv} * {64'b0, ecv};
            case (op)
            4'd0:    res = low;
            4'd1,
            4'd2,
            4'd3:    res = (prod >> ew) & m;
            4'd4:    res = {64'b0, ecv} + low;
            4'd5:    res = {64'b0, ecv} - low;
            4'd6:    res = {64'b0, eav} + (lo_bc & m);
            4'd7:    res = {64'b0, eav} - (lo_bc & m);
            default: res = 128'b0;
            endcase
            exp_elem = res & m[63:0];
        end
    end
endfunction

task build_expected;
    input [3:0] op;
    input [2:0] sew;
    input [63:0] av, bv, cv;
    integer e, ew;
    reg [63:0] mask, a_elem, b_elem, c_elem;
    begin
        exp64 = 64'b0;
        ew = 8 << sew;
        mask = ~64'b0 >> (64-ew);
        for (e = 0; e < 64/ew; e = e + 1) begin
            a_elem = (av >> (ew*e)) & mask;
            b_elem = (bv >> (ew*e)) & mask;
            c_elem = (cv >> (ew*e)) & mask;
            exp64 = exp64 | ((exp_elem(op, sew, a_elem, b_elem, c_elem) & mask) << (ew*e));
        end
    end
endtask

//----------------------------------------------------------------------
// Widening raw product requests (req_op 12..15):
//   req_sew[1:0] = base SEW (0..2 -> e8/e16/e32)
//   req_sew[2]   = destination beat phase (low/high 64-bit half)
// The signed pair is encoded in req_op:
//   12 u*u, 13 s*s, 14 s*u, 15 u*s.
//----------------------------------------------------------------------
task do_wide;
    input [3:0]  op;
    input [2:0]  base_sew;
    input        phase;
    input [63:0] av, bv;
    integer ew, nf, e;
    reg [127:0] tot, p, pa, pb, pmask;
    reg [63:0] ae, be, msk, data0;
    reg [2:0] sew3;
    begin
        ew = 8 << base_sew;
        nf = 64 / ew;
        tot = 128'b0;
        for (e = 0; e < nf; e = e + 1) begin
            msk = ~64'b0 >> (64 - ew);
            ae = (av >> (ew*e)) & msk;
            be = (bv >> (ew*e)) & msk;
            pa = {64'b0, ae};
            pb = {64'b0, be};
            if (((op == 4'd13) || (op == 4'd14)) && ae[ew-1])
                pa = pa - (128'd1 << ew);
            if (((op == 4'd13) || (op == 4'd15)) && be[ew-1])
                pb = pb - (128'd1 << ew);
            p = pa * pb;
            pmask = (128'd1 << (2*ew)) - 128'd1;
            p = p & pmask;
            tot = tot | (p << (2*ew*e));
        end
        exp64 = phase ? tot[127:64] : tot[63:0];
        sew3 = {phase, base_sew[1:0]};
        @(negedge clk);
        req_valid = 1'b1; req_op = op; req_sew = sew3;
        req_a = av; req_b = bv; req_c = 64'b0;
        guard = 0;
        @(posedge clk);
        while (!req_ready && guard < 10) begin
            @(posedge clk); guard = guard + 1;
        end
        if (!req_ready) $fatal(1, "wide req_ready stuck");
        @(negedge clk); req_valid = 1'b0;
        guard = 0;
        while (!resp_valid && guard < 80) begin
            @(posedge clk); #1; guard = guard + 1;
        end
        if (!resp_valid) $fatal(1, "no wide MDU response");
        data0 = resp_data;
        @(negedge clk); resp_ready = 1'b1;
        @(posedge clk); #1;
        @(negedge clk); resp_ready = 1'b0;
        @(posedge clk); #1;
        if (resp_valid) fail("wide response not released");
        if (data0 !== exp64) fail("wide data");
    end
endtask

//----------------------------------------------------------------------
// issue / consume with handshake checking and optional backpressure
//----------------------------------------------------------------------
task do_op;
    input [3:0]  op;
    input [2:0]  sew;
    input [63:0] av, bv, cv;
    input integer hold_resp;
    reg [63:0] data0;
    begin
        build_expected(op, sew, av, bv, cv);
        @(negedge clk);
        req_valid = 1'b1; req_op = op; req_sew = sew;
        req_a = av; req_b = bv; req_c = cv;
        guard = 0;
        @(posedge clk);
        while (!req_ready && guard < 10) begin
            @(posedge clk); guard = guard + 1;
        end
        if (!req_ready) $fatal(1, "req_ready stuck");
        @(negedge clk); req_valid = 1'b0;
        guard = 0;
        while (!resp_valid && guard < 80) begin
            @(posedge clk); #1; guard = guard + 1;
        end
        if (!resp_valid) $fatal(1, "no MDU response");
        data0 = resp_data;
        for (hold = 0; hold < hold_resp; hold = hold + 1) begin
            @(posedge clk); #1;
            if (!resp_valid) fail("response dropped");
            else if (resp_data !== data0) fail("response changed");
        end
        @(negedge clk); resp_ready = 1'b1;
        @(posedge clk); #1;
        if (resp_data !== data0) fail("response changed at take");
        @(negedge clk); resp_ready = 1'b0;
        @(posedge clk); #1;
        if (resp_valid) fail("response not released");
        if (resp_data !== data0) fail("resp_data clobbered");
        if (data0 !== exp64) fail("data");
    end
endtask

initial begin
    clk = 0; cpurst_b = 0; flush = 0;
    req_valid = 0; resp_ready = 0; req_op = 0; req_sew = 0;
    req_a = 0; req_b = 0; req_c = 0; errors = 0;
    repeat (3) @(posedge clk);
    cpurst_b = 1;
    repeat (2) @(posedge clk);
    #1;

    // directed operand beats (per-element extremes packed together)
    pa[0] = 64'h017F80FF02FE0081;  pb[0] = 64'hFF807F0102FE0181;  pc[0] = 64'h0001FFFF7F800002;
    pa[1] = 64'h0000000000000000;  pb[1] = 64'h0000000000000001;  pc[1] = 64'h0000000000000000;
    pa[2] = 64'hFFFFFFFFFFFFFFFF;  pb[2] = 64'hFFFFFFFFFFFFFFFF;  pc[2] = 64'hFFFFFFFFFFFFFFFF;
    pa[3] = 64'h8000000000000000;  pb[3] = 64'hFFFFFFFFFFFFFFFF;  pc[3] = 64'h0000000000000001;
    pa[4] = 64'h7FFFFFFFFFFFFFFF;  pb[4] = 64'h0000000000000002;  pc[4] = 64'h7FFFFFFFFFFFFFFF;
    pa[5] = 64'h0000000080000000;  pb[5] = 64'h0000000000000002;  pc[5] = 64'h0000000000000003;
    pa[6] = 64'hAAAA5555A55AA55A;  pb[6] = 64'h5555AAAA5AA5A5A5;  pc[6] = 64'h123456789ABCDEF0;
    pa[7] = 64'hFFFFFFFF00000001;  pb[7] = 64'h00000001FFFFFFFF;  pc[7] = 64'h800000007FFFFFFF;

    for (s = 0; s < 4; s = s + 1) begin
        for (n = 0; n < 8; n = n + 1) begin
            for (k = 0; k < 12; k = k + 1) begin
                do_op(k[3:0], s[2:0], pa[n], pb[n], pc[n], (k == 0) ? 3 : 0);
            end
        end
    end

    // random sweep
    for (s = 0; s < 4; s = s + 1) begin
        for (n = 0; n < 15; n = n + 1) begin
            for (k = 0; k < 12; k = k + 1) begin
                do_op(k[3:0], s[2:0], {$random, $random}, {$random, $random},
                      {$random, $random}, 0);
            end
        end
    end

    // widening raw product opcodes (A3): all sign combinations, all base
    // SEWs and both destination phases
    for (s = 0; s < 3; s = s + 1) begin
        for (k = 12; k < 16; k = k + 1) begin
            for (n = 0; n < 8; n = n + 1) begin
                do_wide(k[3:0], s[2:0], 1'b0, pa[n], pb[n]);
                do_wide(k[3:0], s[2:0], 1'b1, pa[n], pb[n]);
            end
        end
    end
    for (s = 0; s < 3; s = s + 1) begin
        for (k = 12; k < 16; k = k + 1) begin
            for (n = 0; n < 12; n = n + 1) begin
                do_wide(k[3:0], s[2:0], n[0],
                        {$random, $random}, {$random, $random});
            end
        end
    end

    //--------------------------------------------------------------
    // back-to-back: new request accepted the same cycle the previous
    // response is consumed
    //--------------------------------------------------------------
    build_expected(4'd9, 3'd3, 64'h8000000000000000, 64'hFFFFFFFFFFFFFFFE, 64'b0);
    @(negedge clk);
    req_valid = 1'b1; req_op = 4'd9; req_sew = 3'd3;
    req_a = 64'h8000000000000000; req_b = 64'hFFFFFFFFFFFFFFFE; req_c = 0;
    @(posedge clk);
    if (!req_ready) fail("b2b first accept");
    #1;
    @(negedge clk); req_valid = 1'b0;
    guard = 0;
    while (!resp_valid && guard < 80) begin
        @(posedge clk); #1; guard = guard + 1;
    end
    if (!resp_valid) $fatal(1, "b2b first response");
    got64 = resp_data;
    if (got64 !== exp64) begin
        $display("FAIL b2b first op=%0d sew=%0d a=%h b=%h got=%h exp=%h",
                 4'd9, 3'd3, 64'h8000000000000000, 64'hFFFFFFFFFFFFFFFE, got64, exp64);
        errors = errors + 1;
    end
    // issue op2 while the previous response is taken in the same cycle
    build_expected(4'd4, 3'd1, 64'h0102030405060708, 64'h0F0F0F0F0F0F0F0F,
                   64'hFF00FF00FF00FF00);
    @(negedge clk);
    req_valid = 1'b1; req_op = 4'd4; req_sew = 3'd1;
    req_a = 64'h0102030405060708; req_b = 64'h0F0F0F0F0F0F0F0F;
    req_c = 64'hFF00FF00FF00FF00;
    resp_ready = 1'b1;
    @(posedge clk);
    if (!req_ready) fail("b2b second blocked");
    #1;
    if (resp_data !== got64) fail("b2b response clobbered");
    @(negedge clk);
    req_valid = 1'b0; resp_ready = 1'b0;
    guard = 0;
    while (!resp_valid && guard < 80) begin
        @(posedge clk); #1; guard = guard + 1;
    end
    if (!resp_valid) $fatal(1, "b2b second response");
    if (resp_data !== exp64) fail("b2b second data");
    @(negedge clk); resp_ready = 1'b1;
    @(posedge clk); #1;
    @(negedge clk); resp_ready = 1'b0;

    //--------------------------------------------------------------
    // flush mid-operation kills the vector work
    //--------------------------------------------------------------
    @(negedge clk);
    req_valid = 1'b1; req_op = 4'd9; req_sew = 3'd3;
    req_a = 64'h123456789ABCDEF0; req_b = 64'h0000000000000007; req_c = 0;
    @(posedge clk);
    if (!req_ready) fail("flush test accept");
    #1;
    @(negedge clk); req_valid = 1'b0;
    repeat (6) begin
        @(posedge clk); #1;
        if (resp_valid) fail("early response");
    end
    @(negedge clk); flush = 1'b1;
    repeat (4) begin
        @(posedge clk); #1;
        if (resp_valid) fail("flush leaked a response");
    end
    @(negedge clk); flush = 1'b0;
    do_op(4'd0, 3'd2, 64'h00000000FFFF0001, 64'h00000000FFFF0001, 64'b0, 0);

    //--------------------------------------------------------------
    // flush while a response is held
    //--------------------------------------------------------------
    @(negedge clk);
    req_valid = 1'b1; req_op = 4'd2; req_sew = 3'd2;
    req_a = 64'h8000000080000000; req_b = 64'h00000002FFFFFFFF; req_c = 0;
    @(posedge clk); #1;
    @(negedge clk); req_valid = 1'b0;
    guard = 0;
    while (!resp_valid && guard < 80) begin
        @(posedge clk); #1; guard = guard + 1;
    end
    if (!resp_valid) $fatal(1, "held-response test");
    @(negedge clk); flush = 1'b1;
    @(posedge clk); #1;
    if (resp_valid) fail("held response survived flush");
    @(negedge clk); flush = 1'b0;
    @(posedge clk); #1;
    if (!req_ready) fail("engine not recovered after flush");

    if (errors == 0) $display("PASS: aq_rvv_int_mdu (all ops, all SEWs)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

always #5 clk = ~clk;

endmodule
