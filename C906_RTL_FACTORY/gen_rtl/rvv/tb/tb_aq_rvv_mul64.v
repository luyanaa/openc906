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
wire [127:0] prod;
wire         valid, busy;

integer errors;
integer n, s;
reg [127:0] a128, b128, exp;

aq_rvv_mul64 dut(
    .rvv_clk(clk), .cpurst_b(cpurst_b), .flush(flush),
    .start(start), .signed_mode(signed_mode),
    .a(a), .b(b), .prod(prod), .valid(valid), .busy(busy)
);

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
    signed_mode = 0; a = 0; b = 0; errors = 0;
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
        for (n = 0; n < 500; n = n + 1) begin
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

    if (errors == 0) $display("PASS: aq_rvv_mul64 (P2e-2)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

always #5 clk = ~clk;

endmodule
