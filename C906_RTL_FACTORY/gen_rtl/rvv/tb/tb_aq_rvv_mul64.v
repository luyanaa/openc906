`timescale 1ns/1ps
`include "aq_rvv_cfig.h"
//------------------------------------------------------------------------------
// aq_rvv_mul64 unit test
//
//  - two 32x32 tiles, four partials over two cycles, aq_rvv_prod_asm
//  - signed_a / signed_b are independent: unsigned, signed and mixed-sign
//    64x64 products against a 128-bit reference
//  - single-cycle packed modes fill BOTH tiles:
//      mode 2 int32 : {A[63:32]*B[63:32], A[31:0]*B[31:0]}
//      mode 3 int16 : 4 elements, tile0 = 0,1  tile1 = 2,3
//      mode 4 int8  : 8 elements, tile0 = 0..3 tile1 = 4..7
//  - FP significand modes preserved (1 FP64, 2 FP32, 2 FP16)
//------------------------------------------------------------------------------
module tb_aq_rvv_mul64;

reg          clk, cpurst_b, flush, start, signed_a, signed_b;
reg  [63:0]  a, b;
reg  [2:0]   mode;
wire [127:0] prod;
wire         valid, busy, start_ready;

integer errors;
integer n, s;
reg [127:0] a128, b128, exp;
reg [127:0] ea, eb, eprod;
reg [63:0] p0, p1, p2, p3;
reg signed [63:0] sp;

aq_rvv_mul64 dut(
    .rvv_clk(clk), .cpurst_b(cpurst_b), .flush(flush),
    .start(start), .signed_a(signed_a), .signed_b(signed_b), .mode(mode),
    .a(a), .b(b), .prod(prod), .valid(valid), .busy(busy),
    .start_ready(start_ready)
);

task fail;
    input [511:0] msg;
    begin
        $display("FAIL %s a=%h b=%h sa=%b sb=%b mode=%0d got=%h exp=%h",
                 msg, a, b, signed_a, signed_b, mode, prod, exp);
        errors = errors + 1;
    end
endtask

// two-cycle 64x64 modes (0 integer, 1 FP64 significand)
task do_mul;
    input [2:0]   md;
    input [63:0]  av;
    input [63:0]  bv;
    input         sga, sgb;
    input [127:0] ev;
    begin
        a = av; b = bv; signed_a = sga; signed_b = sgb; mode = md;
        start = 1'b1;
        @(posedge clk); #1;
        start = 1'b0;
        @(posedge clk); #1;   // phase 0 -> P00/P10
        @(posedge clk); #1;   // phase 1 -> assembled product
        if (!valid)            fail("no valid");
        else if (prod !== ev)  fail("mul64");
        @(posedge clk); #1;
    end
endtask

// single-cycle packed modes (2..6)
task do_single;
    input [2:0]   md;
    input [63:0]  av, bv;
    input         sga, sgb;
    input [127:0] ev;
    begin
        @(negedge clk);
        mode = md; a = av; b = bv; signed_a = sga; signed_b = sgb; start = 1'b1;
        @(posedge clk); #1;
        start = 1'b0;
        @(posedge clk); #1;
        if (!valid)            fail("single no valid");
        else if (prod !== ev)  fail("single");
        @(posedge clk); #1;
    end
endtask

// 128-bit reference of a 64x64 product with per-operand signedness
task ref64;
    input [63:0]  av, bv;
    input         sga, sgb;
    begin
        a128 = sga ? {{64{av[63]}}, av} : {64'b0, av};
        b128 = sgb ? {{64{bv[63]}}, bv} : {64'b0, bv};
        exp  = a128 * b128;
    end
endtask

// expected dual-tile int32 product
task ref32;
    input [63:0]  av, bv;
    input         sga, sgb;
    reg [127:0] lo, hi;
    begin
        ea = sga ? {{96{av[31]}}, av[31:0]} : {96'b0, av[31:0]};
        eb = sgb ? {{96{bv[31]}}, bv[31:0]} : {96'b0, bv[31:0]};
        lo = ea * eb;
        ea = sga ? {{96{av[63]}}, av[63:32]} : {96'b0, av[63:32]};
        eb = sgb ? {{96{bv[63]}}, bv[63:32]} : {96'b0, bv[63:32]};
        hi = ea * eb;
        exp = {hi[63:0], lo[63:0]};
    end
endtask

// expected 4-element int16 product
task ref16;
    input [63:0]  av, bv;
    input         sga, sgb;
    integer e;
    reg [63:0] pp;
    begin
        exp = 128'b0;
        for (e = 0; e < 4; e = e + 1) begin
            ea = sga ? {{112{av[16*e+15]}}, av[16*e +: 16]} : {112'b0, av[16*e +: 16]};
            eb = sgb ? {{112{bv[16*e+15]}}, bv[16*e +: 16]} : {112'b0, bv[16*e +: 16]};
            pp = ea * eb;
            exp[32*e +: 32] = pp[31:0];
        end
    end
endtask

// expected 8-element int8 product
task ref8;
    input [63:0]  av, bv;
    input         sga, sgb;
    integer e;
    reg [63:0] pp;
    begin
        exp = 128'b0;
        for (e = 0; e < 8; e = e + 1) begin
            ea = sga ? {{120{av[8*e+7]}}, av[8*e +: 8]} : {120'b0, av[8*e +: 8]};
            eb = sgb ? {{120{bv[8*e+7]}}, bv[8*e +: 8]} : {120'b0, bv[8*e +: 8]};
            pp = ea * eb;
            exp[16*e +: 16] = pp[15:0];
        end
    end
endtask

initial begin
    clk = 0; cpurst_b = 0; flush = 0; start = 0;
    signed_a = 0; signed_b = 0; mode = 0; a = 0; b = 0; errors = 0;
    repeat (3) @(posedge clk);
    cpurst_b = 1;
    repeat (2) @(posedge clk);
    #1;

    //--------------------------------------------------------------
    // 64x64 directed: unsigned and signed extremes
    //--------------------------------------------------------------
    ref64(64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 1'b0, 1'b0);
    do_mul(3'd0, 64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 1'b0, 1'b0, exp);

    ref64(64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 1'b1, 1'b1);
    do_mul(3'd0, 64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 1'b1, 1'b1, exp);

    ref64(64'h8000000000000000, 64'h8000000000000000, 1'b0, 1'b0);
    do_mul(3'd0, 64'h8000000000000000, 64'h8000000000000000, 1'b0, 1'b0, exp);

    ref64(64'h8000000000000000, 64'h8000000000000000, 1'b1, 1'b1);
    do_mul(3'd0, 64'h8000000000000000, 64'h8000000000000000, 1'b1, 1'b1, exp);

    ref64(64'h8000000000000000, 64'hFFFFFFFFFFFFFFFF, 1'b1, 1'b1);
    do_mul(3'd0, 64'h8000000000000000, 64'hFFFFFFFFFFFFFFFF, 1'b1, 1'b1, exp);

    //--------------------------------------------------------------
    // mixed-sign 64x64 (MULHSU: A signed, B unsigned; and the mirror)
    //--------------------------------------------------------------
    ref64(64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 1'b1, 1'b0);
    do_mul(3'd0, 64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 1'b1, 1'b0, exp);

    ref64(64'h8000000000000000, 64'h0000000000000002, 1'b1, 1'b0);
    do_mul(3'd0, 64'h8000000000000000, 64'h0000000000000002, 1'b1, 1'b0, exp);

    ref64(64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 1'b0, 1'b1);
    do_mul(3'd0, 64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 1'b0, 1'b1, exp);

    ref64(64'h8000000000000000, 64'hFFFFFFFFFFFFFFFF, 1'b0, 1'b1);
    do_mul(3'd0, 64'h8000000000000000, 64'hFFFFFFFFFFFFFFFF, 1'b0, 1'b1, exp);

    ref64(64'h0000000000000001, 64'hFFFFFFFFFFFFFFFF, 1'b1, 1'b0);
    do_mul(3'd0, 64'h0000000000000001, 64'hFFFFFFFFFFFFFFFF, 1'b1, 1'b0, exp);

    ref64(64'h8000000000000000, 64'h0000000000000001, 1'b1, 1'b0);
    do_mul(3'd0, 64'h8000000000000000, 64'h0000000000000001, 1'b1, 1'b0, exp);

    // random sweep over all four signedness combinations
    for (s = 0; s < 4; s = s + 1) begin
        for (n = 0; n < 60; n = n + 1) begin
            a = {$random, $random};
            b = {$random, $random};
            ref64(a, b, s[0], s[1]);
            do_mul(3'd0, a, b, s[0], s[1], exp);
        end
    end

    //--------------------------------------------------------------
    // FP64 significand: raw 53-bit product, always unsigned domain
    //--------------------------------------------------------------
    a = 64'h001FFFFFFFFFFFFF;
    b = 64'h0000000000ABCDEF;
    ref64(a, b, 1'b1, 1'b1);          // forced unsigned inside the DUT
    a128 = {64'b0, a}; b128 = {64'b0, b}; exp = a128 * b128;
    do_mul(3'd1, a, b, 1'b1, 1'b1, exp);

    //--------------------------------------------------------------
    // int32 dual tile (mode 2): both halves produce a 64-bit product
    //--------------------------------------------------------------
    ref32(64'h0000000080000000, 64'h0000000000000002, 1'b1, 1'b1);
    do_single(3'd2, 64'h0000000080000000, 64'h0000000000000002, 1'b1, 1'b1, exp);

    ref32(64'h00000000FFFFFFFF, 64'h0000000012345678, 1'b0, 1'b0);
    do_single(3'd2, 64'h00000000FFFFFFFF, 64'h0000000012345678, 1'b0, 1'b0, exp);

    // upper half active: this is what the old single-tile build dropped
    ref32(64'h80000000FFFFFFFF, 64'h0000000212345678, 1'b1, 1'b1);
    do_single(3'd2, 64'h80000000FFFFFFFF, 64'h0000000212345678, 1'b1, 1'b1, exp);

    ref32(64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 1'b1, 1'b1);
    do_single(3'd2, 64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 1'b1, 1'b1, exp);

    ref32(64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 1'b0, 1'b0);
    do_single(3'd2, 64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 1'b0, 1'b0, exp);

    ref32(64'h8000000080000000, 64'hFFFFFFFF00000001, 1'b1, 1'b0);   // MULHSU pack
    do_single(3'd2, 64'h8000000080000000, 64'hFFFFFFFF00000001, 1'b1, 1'b0, exp);

    for (s = 0; s < 4; s = s + 1) begin
        for (n = 0; n < 40; n = n + 1) begin
            a = {$random, $random};
            b = {$random, $random};
            ref32(a, b, s[0], s[1]);
            do_single(3'd2, a, b, s[0], s[1], exp);
        end
    end

    //--------------------------------------------------------------
    // int16 quad tile (mode 3)
    //--------------------------------------------------------------
    ref16(64'hFFFF1234, 64'h5678ABCD, 1'b0, 1'b0);
    do_single(3'd3, 64'hFFFF1234, 64'h5678ABCD, 1'b0, 1'b0, exp);

    ref16(64'h80018001, 64'h00020002, 1'b1, 1'b1);
    do_single(3'd3, 64'h80018001, 64'h00020002, 1'b1, 1'b1, exp);

    ref16(64'hFFFF80008000FFFF, 64'h8000FFFF80000002, 1'b1, 1'b1);
    do_single(3'd3, 64'hFFFF80008000FFFF, 64'h8000FFFF80000002, 1'b1, 1'b1, exp);

    ref16(64'hFFFF80008000FFFF, 64'h8000FFFF80000002, 1'b0, 1'b0);
    do_single(3'd3, 64'hFFFF80008000FFFF, 64'h8000FFFF80000002, 1'b0, 1'b0, exp);

    ref16(64'h8000800080008000, 64'hFFFF0002FFFF0002, 1'b1, 1'b0);
    do_single(3'd3, 64'h8000800080008000, 64'hFFFF0002FFFF0002, 1'b1, 1'b0, exp);

    for (s = 0; s < 4; s = s + 1) begin
        for (n = 0; n < 40; n = n + 1) begin
            a = {$random, $random};
            b = {$random, $random};
            ref16(a, b, s[0], s[1]);
            do_single(3'd3, a, b, s[0], s[1], exp);
        end
    end

    //--------------------------------------------------------------
    // int8 octal tile (mode 4)
    //--------------------------------------------------------------
    ref8(64'hFFFFFFFF, 64'h01020304, 1'b0, 1'b0);
    do_single(3'd4, 64'hFFFFFFFF, 64'h01020304, 1'b0, 1'b0, exp);

    ref8(64'h80808080, 64'h02020202, 1'b1, 1'b1);
    do_single(3'd4, 64'h80808080, 64'h02020202, 1'b1, 1'b1, exp);

    ref8(64'h80FF80FF80FF80FF, 64'h0201FFFF0201FF7F, 1'b1, 1'b1);
    do_single(3'd4, 64'h80FF80FF80FF80FF, 64'h0201FFFF0201FF7F, 1'b1, 1'b1, exp);

    ref8(64'h80FF80FF80FF80FF, 64'h0201FFFF0201FF7F, 1'b1, 1'b0);
    do_single(3'd4, 64'h80FF80FF80FF80FF, 64'h0201FFFF0201FF7F, 1'b1, 1'b0, exp);

    for (s = 0; s < 4; s = s + 1) begin
        for (n = 0; n < 40; n = n + 1) begin
            a = {$random, $random};
            b = {$random, $random};
            ref8(a, b, s[0], s[1]);
            do_single(3'd4, a, b, s[0], s[1], exp);
        end
    end

    //--------------------------------------------------------------
    // two FP32 24-bit significand products (tile per half)
    //--------------------------------------------------------------
    a = {32'h0000BEEF, 32'h00123456};
    b = {32'h0000C0DE, 32'h00ABCDEF};
    p0 = {32'b0,a[23:0]}  * {32'b0,b[23:0]};
    p1 = {32'b0,a[55:32]} * {32'b0,b[55:32]};
    exp = {16'b0, p1[47:0], 16'b0, p0[47:0]};
    do_single(3'd5, a, b, 1'b1, 1'b0, exp);   // significands stay unsigned

    //--------------------------------------------------------------
    // two FP16 11-bit significand products (both inside tile0)
    //--------------------------------------------------------------
    a = {32'b0, 16'h07FF, 16'h03FF};
    b = {32'b0, 16'h02AA, 16'h0155};
    p0 = {16'b0,a[10:0]}  * {16'b0,b[10:0]};
    p1 = {16'b0,a[26:16]} * {16'b0,b[26:16]};
    exp = {64'b0, p1[31:0], p0[31:0]};
    do_single(3'd6, a, b, 1'b1, 1'b1, exp);

    if (errors == 0) $display("PASS: aq_rvv_mul64 / packed + mixed-sign domain");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

always #5 clk = ~clk;

endmodule
