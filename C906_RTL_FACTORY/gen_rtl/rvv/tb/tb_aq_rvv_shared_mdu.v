`timescale 1ns/1ps
`include "aq_rvv_cfig.h"
//------------------------------------------------------------------------------
// aq_rvv_shared_mdu unit test (R3)
//
// One kernel shared by the scalar and vector clients.  Checks
//  - scalar_ready is independent of scalar_valid (no valid -> ready loop)
//  - vec_ready may depend on !scalar_valid
//  - strict scalar priority when both clients are valid in the same cycle
//  - the owner latch blocks a second acceptance until the response is taken
//  - scalar work drains across a multi-cycle back-end (rtu_yy_xx_flush)
//    cancellation, including a
//    request accepted in the flush cycle itself
//  - a vector request and a held vector response die with the flush, and the
//    vector client recovers afterwards
//  - vector acceptance blocked while flush is asserted
//  - independent per-client backpressure and response stability
//  - randomized two-client contention soak
//------------------------------------------------------------------------------
module tb_aq_rvv_shared_mdu;

reg          clk, cpurst_b, flush;
reg          scalar_valid, scalar_resp_ready;
reg  [3:0]   scalar_op;
reg  [2:0]   scalar_sew;
reg  [63:0]  scalar_a, scalar_b, scalar_c;
wire         scalar_ready;
wire         scalar_resp_valid;
wire [63:0]  scalar_resp_data;
reg          vec_valid, vec_resp_ready;
reg  [3:0]   vec_op;
reg  [2:0]   vec_sew;
reg  [63:0]  vec_a, vec_b, vec_c;
wire         vec_ready;
wire         vec_resp_valid;
wire [63:0]  vec_resp_data;

integer errors;
integer n, guard;
reg [63:0] exp64, exp_s, exp_v;
reg        mon_en, soak_run;
reg        ready_s0;
reg [63:0] sq [0:1023];
reg [63:0] vq [0:1023];
integer sw, sr, vw, vr;

aq_rvv_shared_mdu dut(
    .rvv_clk(clk), .cpurst_b(cpurst_b), .flush(flush),
    .scalar_valid(scalar_valid), .scalar_ready(scalar_ready),
    .scalar_op(scalar_op), .scalar_sew(scalar_sew),
    .scalar_a(scalar_a), .scalar_b(scalar_b), .scalar_c(scalar_c),
    .scalar_resp_valid(scalar_resp_valid), .scalar_resp_ready(scalar_resp_ready),
    .scalar_resp_data(scalar_resp_data),
    .vec_valid(vec_valid), .vec_ready(vec_ready),
    .vec_op(vec_op), .vec_sew(vec_sew),
    .vec_a(vec_a), .vec_b(vec_b), .vec_c(vec_c),
    .vec_resp_valid(vec_resp_valid), .vec_resp_ready(vec_resp_ready),
    .vec_resp_data(vec_resp_data)
);

task fail;
    input [511:0] msg;
    begin
        $display("FAIL %s", msg);
        errors = errors + 1;
    end
endtask

//----------------------------------------------------------------------
// per-element reference (same contract as tb_aq_rvv_int_mdu)
//----------------------------------------------------------------------
function [63:0] exp_elem;
    input [3:0]  op;
    input [2:0]  sew;
    input [63:0] eav, ebv, ecv;
    integer      ew;
    reg [127:0]  m, sa, sb, prod, low, lo_bc, res, ua, ub, uq, ur;
    reg          sga, sgb, neg_q;
    begin
        ew    = (sew == 3'd0) ? 8 : (sew == 3'd1) ? 16 : (sew == 3'd2) ? 32 : 64;
        m     = {64'b0, (sew == 3'd3) ? {64{1'b1}}
                                      : ((64'h1 << ew) - 64'h1)};
        exp_elem = 64'b0;

        if (op[3]) begin
            sga = (op == 4'd9) || (op == 4'd11);
            ua  = (sga && eav[ew-1]) ? ((128'h1 << ew) - {64'b0, eav}) : {64'b0, eav};
            ub  = (sga && ebv[ew-1]) ? ((128'h1 << ew) - {64'b0, ebv}) : {64'b0, ebv};
            if (ub == 128'd0) begin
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

function [63:0] rnd64;
    begin
        rnd64 = {$random, $random};
    end
endfunction

//----------------------------------------------------------------------
// soak scoreboard: expected values are pushed on acceptance and compared
// by this monitor on every response handshake
//----------------------------------------------------------------------
always @(posedge clk) begin
    if (mon_en) begin
        if (scalar_resp_valid && vec_resp_valid)
            fail("both clients presented a response");
        if (scalar_resp_valid && scalar_resp_ready) begin
            if (sr >= sw) fail("unexpected scalar response");
            else begin
                if (scalar_resp_data !== sq[sr])
                    $display("FAIL scalar soak op=%0d sew=%0d got=%h exp=%h",
                             scalar_op, scalar_sew, scalar_resp_data, sq[sr]);
                if (scalar_resp_data !== sq[sr]) errors = errors + 1;
                sr = sr + 1;
            end
        end
        if (vec_resp_valid && vec_resp_ready) begin
            if (vr >= vw) fail("unexpected vector response");
            else begin
                if (vec_resp_data !== vq[vr])
                    $display("FAIL vector soak op=%0d sew=%0d got=%h exp=%h",
                             vec_op, vec_sew, vec_resp_data, vq[vr]);
                if (vec_resp_data !== vq[vr]) errors = errors + 1;
                vr = vr + 1;
            end
        end
    end
end

// independent random backpressure per client while the soak runs
always @(negedge clk) begin
    if (soak_run) begin
        scalar_resp_ready = ({$random} & 1);
        vec_resp_ready    = ({$random} & 1);
    end
end

//----------------------------------------------------------------------
// directed helpers
//----------------------------------------------------------------------
task drive_scalar;
    input [3:0] op;
    input [2:0] sew;
    input [63:0] av, bv, cv;
    begin
        @(negedge clk);
        scalar_valid = 1'b1; scalar_op = op; scalar_sew = sew;
        scalar_a = av; scalar_b = bv; scalar_c = cv;
        guard = 0;
        @(posedge clk);
        while (!scalar_ready && guard < 10) begin
            @(posedge clk); guard = guard + 1;
        end
        if (!scalar_ready) $fatal(1, "scalar never ready");
        @(negedge clk);
        scalar_valid = 1'b0;
    end
endtask

task drive_vec;
    input [3:0] op;
    input [2:0] sew;
    input [63:0] av, bv, cv;
    begin
        @(negedge clk);
        vec_valid = 1'b1; vec_op = op; vec_sew = sew;
        vec_a = av; vec_b = bv; vec_c = cv;
        guard = 0;
        @(posedge clk);
        while (!vec_ready && guard < 10) begin
            @(posedge clk); guard = guard + 1;
        end
        if (!vec_ready) $fatal(1, "vector never ready");
        @(negedge clk);
        vec_valid = 1'b0;
    end
endtask

task take_scalar;
    input [63:0] ev;
    input integer hold_cycles;
    reg [63:0] d0;
    integer i;
    begin
        guard = 0;
        while (!scalar_resp_valid && guard < 90) begin
            @(posedge clk); #1; guard = guard + 1;
        end
        if (!scalar_resp_valid) $fatal(1, "no scalar response");
        d0 = scalar_resp_data;
        for (i = 0; i < hold_cycles; i = i + 1) begin
            @(posedge clk); #1;
            if (!scalar_resp_valid) fail("scalar response dropped");
            else if (scalar_resp_data !== d0) fail("scalar response changed");
        end
        @(negedge clk); scalar_resp_ready = 1'b1;
        @(posedge clk); #1;
        if (scalar_resp_valid) fail("scalar response not released");
        @(negedge clk); scalar_resp_ready = 1'b0;
        if (d0 !== ev) begin
            $display("FAIL scalar data got=%h exp=%h", d0, ev);
            errors = errors + 1;
        end
    end
endtask

task take_vec;
    input [63:0] ev;
    input integer hold_cycles;
    reg [63:0] d0;
    integer i;
    begin
        guard = 0;
        while (!vec_resp_valid && guard < 90) begin
            @(posedge clk); #1; guard = guard + 1;
        end
        if (!vec_resp_valid) $fatal(1, "no vector response");
        d0 = vec_resp_data;
        for (i = 0; i < hold_cycles; i = i + 1) begin
            @(posedge clk); #1;
            if (!vec_resp_valid) fail("vector response dropped");
            else if (vec_resp_data !== d0) fail("vector response changed");
        end
        @(negedge clk); vec_resp_ready = 1'b1;
        @(posedge clk); #1;
        if (vec_resp_valid) fail("vector response not released");
        @(negedge clk); vec_resp_ready = 1'b0;
        if (d0 !== ev) begin
            $display("FAIL vector data got=%h exp=%h", d0, ev);
            errors = errors + 1;
        end
    end
endtask

//----------------------------------------------------------------------
// soak
//----------------------------------------------------------------------
task soak_one;
    input integer mode;   // 0 scalar only, 1 vector only, 2 both
    integer   so, vo;
    reg [2:0] ss, vs;
    reg [63:0] sa, sb, sc, va, vb, vc, es, ev;
    reg       s_pending, v_pending;
    begin
        so = {$random} % 12;
        vo = {$random} % 12;
        ss = {$random} % 4;
        vs = {$random} % 4;
        sa = rnd64(); sb = rnd64(); sc = rnd64();
        va = rnd64(); vb = rnd64(); vc = rnd64();
        build_expected(so[3:0], ss, sa, sb, sc); es = exp64;
        build_expected(vo[3:0], vs, va, vb, vc); ev = exp64;

        @(negedge clk);
        s_pending = (mode != 1);
        v_pending = (mode != 0);
        if (s_pending) begin
            scalar_valid = 1'b1; scalar_op = so[3:0]; scalar_sew = ss;
            scalar_a = sa; scalar_b = sb; scalar_c = sc;
        end
        if (v_pending) begin
            vec_valid = 1'b1; vec_op = vo[3:0]; vec_sew = vs;
            vec_a = va; vec_b = vb; vec_c = vc;
        end

        guard = 0;
        while (s_pending || v_pending) begin
            @(posedge clk);
            if (s_pending && scalar_valid && scalar_ready) begin
                sq[sw] = es; sw = sw + 1; s_pending = 1'b0;
            end
            if (v_pending && vec_valid && vec_ready) begin
                vq[vw] = ev; vw = vw + 1; v_pending = 1'b0;
            end
            @(negedge clk);
            if (!s_pending) scalar_valid = 1'b0;
            if (!v_pending) vec_valid    = 1'b0;
            guard = guard + 1;
            if (guard > 300) $fatal(1, "soak stalled");
        end
    end
endtask

initial begin
    clk = 0; cpurst_b = 0; flush = 0;
    scalar_valid = 0; scalar_resp_ready = 0; scalar_op = 0; scalar_sew = 0;
    scalar_a = 0; scalar_b = 0; scalar_c = 0;
    vec_valid = 0; vec_resp_ready = 0; vec_op = 0; vec_sew = 0;
    vec_a = 0; vec_b = 0; vec_c = 0;
    mon_en = 0; soak_run = 0;
    sw = 0; sr = 0; vw = 0; vr = 0; errors = 0;
    repeat (3) @(posedge clk);
    cpurst_b = 1;
    repeat (2) @(posedge clk);
    #1;

    //--------------------------------------------------------------
    // 1. baseline: idle engine is ready for both clients
    //--------------------------------------------------------------
    @(posedge clk); #1;
    if (!scalar_ready) fail("scalar not ready at idle");
    if (!vec_ready)    fail("vector not ready at idle");

    build_expected(4'd9, 3'd3, 64'h123456789ABCDEF0, 64'h0000000000000007, 64'b0);
    drive_scalar(4'd9, 3'd3, 64'h123456789ABCDEF0, 64'h0000000000000007, 64'b0);
    take_scalar(exp64, 4);           // hold the response for 4 cycles

    //--------------------------------------------------------------
    // 2. scalar_ready must not depend on scalar_valid
    //    (vector owns a long divide; toggle scalar_valid around it)
    //--------------------------------------------------------------
    build_expected(4'd9, 3'd3, 64'hFFFFFFFFFFFFFFF1, 64'h0000000000000003, 64'b0);
    drive_vec(4'd9, 3'd3, 64'hFFFFFFFFFFFFFFF1, 64'h0000000000000003, 64'b0);
    @(negedge clk); scalar_valid = 1'b0;
    @(posedge clk); #1;
    if (scalar_ready) fail("scalar_ready high while the kernel is owned");
    ready_s0 = scalar_ready;
    @(negedge clk); scalar_valid = 1'b1;
    @(posedge clk); #1;
    if (scalar_ready !== ready_s0) fail("scalar_ready depends on scalar_valid");
    if (vec_ready) fail("vector_ready high while the kernel is owned");
    @(negedge clk); scalar_valid = 1'b0;
    take_vec(exp64, 2);
    @(posedge clk); #1;
    if (!scalar_ready) fail("scalar not ready after the vector drained");
    if (!vec_ready)    fail("vector not ready after its own drain");

    //--------------------------------------------------------------
    // 3. strict scalar priority: both clients valid in the same cycle
    //--------------------------------------------------------------
    build_expected(4'd2, 3'd2, 64'h8000000080000000, 64'h00000002FFFFFFFF, 64'b0);
    exp_s = exp64;
    build_expected(4'd4, 3'd1, 64'h0102030405060708, 64'h0F0F0F0F0F0F0F0F,
                   64'hFF00FF00FF00FF00);
    exp_v = exp64;
    @(negedge clk);
    scalar_valid = 1'b1; scalar_op = 4'd2; scalar_sew = 3'd2;
    scalar_a = 64'h8000000080000000; scalar_b = 64'h00000002FFFFFFFF;
    scalar_c = 0;
    vec_valid  = 1'b1; vec_op  = 4'd4; vec_sew  = 3'd1;
    vec_a = 64'h0102030405060708; vec_b = 64'h0F0F0F0F0F0F0F0F;
    vec_c = 64'hFF00FF00FF00FF00;
    @(posedge clk);
    if (!scalar_ready) fail("priority: scalar blocked");
    if (vec_ready) fail("priority: vector not blocked by a valid scalar");
    @(negedge clk); scalar_valid = 1'b0;
    take_scalar(exp_s, 0);
    // the vector request is still presented and now takes the kernel
    @(posedge clk);
    if (!vec_ready) fail("priority: vector never granted the kernel");
    @(negedge clk); vec_valid = 1'b0;
    take_vec(exp_v, 0);

    //--------------------------------------------------------------
    // 4. the owner latch blocks a second acceptance of the same client
    //--------------------------------------------------------------
    build_expected(4'd11, 3'd3, 64'h8000000000000000, 64'hFFFFFFFFFFFFFFFE, 64'b0);
    drive_scalar(4'd11, 3'd3, 64'h8000000000000000, 64'hFFFFFFFFFFFFFFFE, 64'b0);
    @(negedge clk); vec_valid = 1'b1; vec_op = 4'd0; vec_sew = 3'd2;
    vec_a = 64'h00000000FFFF0001; vec_b = 64'h00000000FFFF0001; vec_c = 0;
    @(posedge clk); #1;
    if (vec_ready) fail("second client accepted while the kernel is owned");
    @(negedge clk); vec_valid = 1'b0;
    take_scalar(exp64, 0);

    //--------------------------------------------------------------
    // 5. scalar request accepted during a flush still drains correctly
    //--------------------------------------------------------------
    build_expected(4'd9, 3'd3, 64'h7FFFFFFFFFFFFFFF, 64'h0000000000000003, 64'b0);
    exp_s = exp64;
    @(negedge clk); flush = 1'b1;
    drive_scalar(4'd9, 3'd3, 64'h7FFFFFFFFFFFFFFF, 64'h0000000000000003, 64'b0);
    repeat (8) begin
        @(posedge clk); #1;
        if (vec_resp_valid) fail("flush produced a vector response");
    end
    @(negedge clk); flush = 1'b0;
    take_scalar(exp_s, 2);

    //--------------------------------------------------------------
    // 6. scalar work survives a multi-cycle flush in mid-compute
    //--------------------------------------------------------------
    build_expected(4'd9, 3'd3, 64'h00000000FFFFFFFE, 64'h0000000000000003, 64'b0);
    exp_s = exp64;
    drive_scalar(4'd9, 3'd3, 64'h00000000FFFFFFFE, 64'h0000000000000003, 64'b0);
    repeat (10) @(posedge clk);
    @(negedge clk); flush = 1'b1;
    repeat (12) begin
        @(posedge clk); #1;
        if (vec_resp_valid) fail("flush leaked a vector response (scalar owned)");
    end
    @(negedge clk); flush = 1'b0;
    take_scalar(exp_s, 3);

    //--------------------------------------------------------------
    // 7. flush kills the vector request and its pending response
    //--------------------------------------------------------------
    @(negedge clk);
    vec_valid = 1'b1; vec_op = 4'd9; vec_sew = 3'd3;
    vec_a = 64'hFEDCBA9876543210; vec_b = 64'h0000000000000009; vec_c = 0;
    @(posedge clk);
    if (!vec_ready) fail("vector accept before flush");
    @(negedge clk); vec_valid = 1'b0;
    repeat (6) @(posedge clk);
    @(negedge clk); flush = 1'b1;
    repeat (10) begin
        @(posedge clk); #1;
        if (vec_resp_valid) fail("flushed vector work produced a response");
    end
    @(negedge clk); flush = 1'b0;
    @(posedge clk); #1;
    if (!vec_ready) fail("vector engine not recovered after flush");

    // flush while a vector response is held
    build_expected(4'd0, 3'd2, 64'h00000000FFFF0001, 64'h00000000FFFF0001, 64'b0);
    drive_vec(4'd0, 3'd2, 64'h00000000FFFF0001, 64'h00000000FFFF0001, 64'b0);
    guard = 0;
    while (!vec_resp_valid && guard < 60) begin
        @(posedge clk); #1; guard = guard + 1;
    end
    if (!vec_resp_valid) $fatal(1, "held vector response test");
    @(negedge clk); flush = 1'b1;
    @(posedge clk); #1;
    if (vec_resp_valid) fail("held vector response survived the flush");
    @(negedge clk); flush = 1'b0;
    @(posedge clk); #1;
    if (!vec_ready) fail("engine not idle after killing a held response");

    //--------------------------------------------------------------
    // 8. vector acceptance is blocked while flush is asserted
    //--------------------------------------------------------------
    build_expected(4'd3, 3'd1, 64'h8000800080008000, 64'hFFFF0002FFFF0002, 64'b0);
    exp_v = exp64;
    @(negedge clk); flush = 1'b1; vec_valid = 1'b1;
    vec_op = 4'd3; vec_sew = 3'd1;
    vec_a = 64'h8000800080008000; vec_b = 64'hFFFF0002FFFF0002; vec_c = 0;
    repeat (4) begin
        @(posedge clk); #1;
        if (vec_ready)     fail("vector accepted during flush");
        if (vec_resp_valid) fail("vector response during flush");
    end
    @(negedge clk); flush = 1'b0;
    @(posedge clk);
    if (!vec_ready) fail("vector still blocked after flush");
    @(negedge clk); vec_valid = 1'b0;
    take_vec(exp_v, 0);

    //--------------------------------------------------------------
    // 9. two-client contention soak with random backpressure
    //--------------------------------------------------------------
    mon_en  = 1'b1;
    soak_run = 1'b1;
    for (n = 0; n < 120; n = n + 1) begin
        soak_one(n % 3);
    end
    soak_run = 1'b0;
    @(negedge clk);
    scalar_resp_ready = 1'b1; vec_resp_ready = 1'b1;
    guard = 0;
    while ((sr < sw || vr < vw) && guard < 2000) begin
        @(posedge clk); #1;
        guard = guard + 1;
    end
    @(negedge clk);
    scalar_resp_ready = 1'b0; vec_resp_ready = 1'b0;
    if (sr != sw || vr != vw) fail("soak responses left unconsumed");
    if (sw < 40 || vw < 40) fail("soak issued too few requests");

    if (errors == 0) $display("PASS: aq_rvv_shared_mdu (arbitration, flush, soak)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

always #5 clk = ~clk;

endmodule
