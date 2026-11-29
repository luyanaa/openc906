`timescale 1ns/1ps
`include "aq_rvv_cfig.h"
//------------------------------------------------------------------------------
// aq_rvv_mul64 unit test (P2e-2)
//
//  - two 32x32 tiles, four partials over two cycles, aq_rvv_prod_asm
//  - signed and unsigned 64x64 against a 128-bit reference
//------------------------------------------------------------------------------
module tb_aq_rvv_mul64;

reg          clk, cpurst_b, flush, start, signed_mode;
reg  [63:0]  a, b;
reg  [2:0]   mode;
wire [127:0] prod;
wire         valid, busy, start_ready;

integer errors;
integer n, s;
reg [127:0] a128, b128, exp;
reg [63:0] p0, p1, p2, p3;
reg signed [63:0] sp;

aq_rvv_mul64 dut(
    .rvv_clk(clk), .cpurst_b(cpurst_b), .flush(flush),
    .start(start), .signed_mode(signed_mode), .mode(mode),
    .a(a), .b(b), .prod(prod), .valid(valid), .busy(busy),
    .start_ready(start_ready)
);

task do_single;
    input [2:0]  md;
    input [63:0] av, bv;
    input        sg;
    input [127:0] ev;
    begin
        @(negedge clk);
        mode = md; a = av; b = bv; signed_mode = sg; start = 1'b1;
        @(posedge clk); #1;
        start = 1'b0;
        @(posedge clk); #1;
        if (!valid) begin
            $display("FAIL single no valid mode=%0d a=%h b=%h", md, av, bv);
            errors = errors + 1;
        end
        else if (prod !== ev) begin
            $display("FAIL single mode=%0d a=%h b=%h got=%h exp=%h",
                     md, av, bv, prod, ev);
            errors = errors + 1;
        end
        @(posedge clk); #1;
    end
endtask

task do_mul;
    input [63:0] av;
    input [63:0] bv;
    input        sg;
    input [127:0] ev;
    begin
        a = av; b = bv; signed_mode = sg;
        start = 1'b1;
        @(posedge clk);
        #1;
        start = 1'b0;
        // phase 0 consumed; phase 1 next
        @(posedge clk);
        #1;
        // phase 1 -> output valid on this edge
        @(posedge clk);
        #1;
        if (!valid) begin
            $display("FAIL no valid a=%h b=%h sg=%b", av, bv, sg);
            errors = errors + 1;
        end
        else if (prod !== ev) begin
            $display("FAIL mul64 a=%h b=%h sg=%b got=%h exp=%h",
                     av, bv, sg, prod, ev);
            errors = errors + 1;
        end
        @(posedge clk);
        #1;
    end
endtask

initial begin
    clk = 0; cpurst_b = 0; flush = 0; start = 0;
    signed_mode = 0; mode = 0; a = 0; b = 0; errors = 0;
    repeat (3) @(posedge clk);
    cpurst_b = 1;
    repeat (2) @(posedge clk);
    #1;

    // directed unsigned
    a128 = {64'b0, 64'hFFFFFFFFFFFFFFFF};
    b128 = {64'b0, 64'hFFFFFFFFFFFFFFFF};
    exp = a128 * b128;
    do_mul(64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 1'b0, exp);

    // directed signed
    a128 = {{64{1'b1}}, 64'hFFFFFFFFFFFFFFFF};
    b128 = {{64{1'b1}}, 64'hFFFFFFFFFFFFFFFF};
    exp = a128 * b128;
    do_mul(64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF, 1'b1, exp);

    a128 = {64'b0, 64'h8000000000000000};
    b128 = {64'b0, 64'h8000000000000000};
    exp = a128 * b128;
    do_mul(64'h8000000000000000, 64'h8000000000000000, 1'b0, exp);

    a128 = {{64{1'b1}}, 64'h8000000000000000};
    b128 = {{64{1'b1}}, 64'h8000000000000000};
    exp = a128 * b128;
    do_mul(64'h8000000000000000, 64'h8000000000000000, 1'b1, exp);

    // random
    for (s = 0; s < 2; s = s + 1) begin
        for (n = 0; n < 100; n = n + 1) begin
            a = {$random, $random};
            b = {$random, $random};
            signed_mode = s[0];
            if (signed_mode) begin
                a128 = {{64{a[63]}}, a};
                b128 = {{64{b[63]}}, b};
            end else begin
                a128 = {64'b0, a};
                b128 = {64'b0, b};
            end
            exp = a128 * b128;
            do_mul(a, b, s[0], exp);
        end
    end

    // FP64: raw 53-bit significand product, unsigned 64x64 domain
    mode = 3'd1;
    a = 64'h001FFFFFFFFFFFFF;
    b = 64'h0000000000ABCDEF;
    a128 = {64'b0, a}; b128 = {64'b0, b}; exp = a128 * b128;
    do_mul(a, b, 1'b0, exp);
    mode = 3'd0;

    //--------------------------------------------------------------
    // Unified significand multiplier modes (P2v-3a)
    //--------------------------------------------------------------
    // int32 signed
    a = 64'h0000000080000000; b = 64'h0000000000000002;
    sp = $signed({{32{a[31]}}, a[31:0]}) * $signed({{32{b[31]}}, b[31:0]});
    exp = {64'b0, sp};
    do_single(3'd2, a, b, 1'b1, exp);
    // int32 unsigned
    a = 64'h00000000FFFFFFFF; b = 64'h0000000012345678;
    p0 = {32'b0,a[31:0]} * {32'b0,b[31:0]};
    exp = {64'b0, p0};
    do_single(3'd2, a, b, 1'b0, exp);

    // int16 unsigned: two packed 16x16 products
    a = 64'hFFFF1234; b = 64'h5678ABCD;
    p0 = {16'b0,a[15:0]}  * {16'b0,b[15:0]};
    p1 = {16'b0,a[31:16]} * {16'b0,b[31:16]};
    exp = {64'b0, p1[31:0], p0[31:0]};
    do_single(3'd3, a, b, 1'b0, exp);
    // int16 signed
    a = 64'h80018001; b = 64'h00020002;
    p0 = $signed({{16{a[15]}}, a[15:0]})  * $signed({{16{b[15]}}, b[15:0]});
    p1 = $signed({{16{a[31]}}, a[31:16]}) * $signed({{16{b[31]}}, b[31:16]});
    exp = {64'b0, p1[31:0], p0[31:0]};
    do_single(3'd3, a, b, 1'b1, exp);

    // int8 unsigned: four packed 8x8 products
    a = 64'hFFFFFFFF; b = 64'h01020304;
    p0 = {24'b0,a[7:0]}  * {24'b0,b[7:0]};
    p1 = {24'b0,a[15:8]} * {24'b0,b[15:8]};
    p2 = {24'b0,a[23:16]}* {24'b0,b[23:16]};
    p3 = {24'b0,a[31:24]}* {24'b0,b[31:24]};
    exp = {64'b0, p3[15:0], p2[15:0], p1[15:0], p0[15:0]};
    do_single(3'd4, a, b, 1'b0, exp);
    // int8 signed
    a = 64'h80808080; b = 64'h02020202;
    p0 = $signed({{8{a[7]}}, a[7:0]})   * $signed({{8{b[7]}}, b[7:0]});
    p1 = $signed({{8{a[15]}}, a[15:8]}) * $signed({{8{b[15]}}, b[15:8]});
    p2 = $signed({{8{a[23]}}, a[23:16]})* $signed({{8{b[23]}}, b[23:16]});
    p3 = $signed({{8{a[31]}}, a[31:24]})* $signed({{8{b[31]}}, b[31:24]});
    exp = {64'b0, p3[15:0], p2[15:0], p1[15:0], p0[15:0]};
    do_single(3'd4, a, b, 1'b1, exp);

    // two FP32 24-bit significand products
    a = {32'h0000BEEF, 32'h00123456};
    b = {32'h0000C0DE, 32'h00ABCDEF};
    p0 = {32'b0,a[23:0]} * {32'b0,b[23:0]};
    p1 = {32'b0,a[55:32]} * {32'b0,b[55:32]};
    exp = {16'b0, p1[47:0], 16'b0, p0[47:0]};
    do_single(3'd5, a, b, 1'b0, exp);

    // two FP16 11-bit significand products
    a = {32'b0, 16'h07FF, 16'h03FF};
    b = {32'b0, 16'h02AA, 16'h0155};
    p0 = {16'b0,a[10:0]} * {16'b0,b[10:0]};
    p1 = {16'b0,a[26:16]} * {16'b0,b[26:16]};
    exp = {64'b0, p1[31:0], p0[31:0]};
    do_single(3'd6, a, b, 1'b0, exp);

    if (errors == 0) $display("PASS: aq_rvv_mul64 / significand domain (P2v-3a)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

always #5 clk = ~clk;

endmodule
