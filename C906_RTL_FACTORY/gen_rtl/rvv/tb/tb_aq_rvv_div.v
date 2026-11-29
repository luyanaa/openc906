`timescale 1ns/1ps
`include "aq_rvv_cfig.h"
//------------------------------------------------------------------------------
// aq_rvv_div unit test (P2e)
//
//  - SEW 8/16/32/64, signed and unsigned, all elements in parallel
//  - divide by zero, signed INT_MIN / -1, +/- truncation cases
//  - fixed 2-bit/cycle latency; done_mask active fields
//------------------------------------------------------------------------------
module tb_aq_rvv_div;

reg         clk, cpurst_b, flush, start, signed_mode;
reg  [2:0]  sew;
reg  [63:0] dividend, divisor;
wire [63:0] quotient, remainder;
wire [7:0]  done_mask;
wire        valid, busy, start_ready;

integer errors, cycle;
integer i, n, s;
reg [63:0] exp_q, exp_r;
reg [7:0]  exp_dm;
reg [7:0]  q8, r8, da8, va8;
reg [15:0] q16, r16, da16, va16;
reg [31:0] q32, r32, da32, va32;
reg [63:0] q64, r64, da64, va64;

aq_rvv_div dut(
    .rvv_clk(clk), .cpurst_b(cpurst_b), .flush(flush),
    .start(start), .sew(sew), .signed_mode(signed_mode),
    .dividend(dividend), .divisor(divisor),
    .quotient(quotient), .remainder(remainder), .done_mask(done_mask),
    .valid(valid), .busy(busy), .start_ready(start_ready)
);

task do_run;
    input [2:0]  sv;
    input        sg;
    input [63:0] d;
    input [63:0] v;
    input [63:0] eq;
    input [63:0] er;
    begin
        @(negedge clk);
        sew = sv; signed_mode = sg; dividend = d; divisor = v; start = 1'b1;
        @(posedge clk); #1;
        start = 1'b0;
        cycle = 0;
        while (!valid && cycle < 40) begin
            @(posedge clk); #1;
            cycle = cycle + 1;
        end
        if (!valid) begin
            $display("FAIL timeout sew=%0d sg=%b d=%h v=%h", sv, sg, d, v);
            errors = errors + 1;
        end
        else begin
            if (cycle !== (4 << sv)) begin
                $display("FAIL latency sew=%0d cycle=%0d exp=%0d", sv, cycle, 4 << sv);
                errors = errors + 1;
            end
            if (quotient !== eq || remainder !== er) begin
                $display("FAIL sew=%0d sg=%b d=%h v=%h q=%h/%h r=%h/%h",
                         sv, sg, d, v, quotient, eq, remainder, er);
                errors = errors + 1;
            end
            if (done_mask !== exp_dm) begin
                $display("FAIL done sew=%0d mask=%h/%h", sv, done_mask, exp_dm);
                errors = errors + 1;
            end
        end
        @(posedge clk); #1;
    end
endtask

task run_ref;
    input [2:0]  sv;
    input        sg;
    input [63:0] d;
    input [63:0] v;
    begin
        exp_q = 64'b0; exp_r = 64'b0;
        exp_dm = (sv == 0) ? 8'hFF : (sv == 1) ? 8'h0F : (sv == 2) ? 8'h03 : 8'h01;
        case (sv)
        3'd0: for (i = 0; i < 8; i = i + 1) begin
            da8 = d[8*i +: 8]; va8 = v[8*i +: 8];
            if (sg) begin
                if (va8 == 8'd0) begin q8 = 8'hFF; r8 = da8; end
                else if (da8 == 8'h80 && va8 == 8'hFF) begin q8 = 8'h80; r8 = 8'd0; end
                else begin q8 = $signed(da8) / $signed(va8);
                           r8 = $signed(da8) % $signed(va8); end
            end else begin
                if (va8 == 8'd0) begin q8 = 8'hFF; r8 = da8; end
                else begin q8 = da8 / va8; r8 = da8 % va8; end
            end
            exp_q[8*i +: 8] = q8; exp_r[8*i +: 8] = r8;
        end
        3'd1: for (i = 0; i < 4; i = i + 1) begin
            da16 = d[16*i +: 16]; va16 = v[16*i +: 16];
            if (sg) begin
                if (va16 == 16'd0) begin q16 = 16'hFFFF; r16 = da16; end
                else if (da16 == 16'h8000 && va16 == 16'hFFFF) begin q16 = 16'h8000; r16 = 16'd0; end
                else begin q16 = $signed(da16) / $signed(va16);
                           r16 = $signed(da16) % $signed(va16); end
            end else begin
                if (va16 == 16'd0) begin q16 = 16'hFFFF; r16 = da16; end
                else begin q16 = da16 / va16; r16 = da16 % va16; end
            end
            exp_q[16*i +: 16] = q16; exp_r[16*i +: 16] = r16;
        end
        3'd2: for (i = 0; i < 2; i = i + 1) begin
            da32 = d[32*i +: 32]; va32 = v[32*i +: 32];
            if (sg) begin
                if (va32 == 32'd0) begin q32 = 32'hFFFFFFFF; r32 = da32; end
                else if (da32 == 32'h80000000 && va32 == 32'hFFFFFFFF) begin q32 = 32'h80000000; r32 = 32'd0; end
                else begin q32 = $signed(da32) / $signed(va32);
                           r32 = $signed(da32) % $signed(va32); end
            end else begin
                if (va32 == 32'd0) begin q32 = 32'hFFFFFFFF; r32 = da32; end
                else begin q32 = da32 / va32; r32 = da32 % va32; end
            end
            exp_q[32*i +: 32] = q32; exp_r[32*i +: 32] = r32;
        end
        default: begin
            da64 = d; va64 = v;
            if (sg) begin
                if (va64 == 64'd0) begin q64 = 64'hFFFFFFFFFFFFFFFF; r64 = da64; end
                else if (da64 == 64'h8000000000000000 && va64 == 64'hFFFFFFFFFFFFFFFF) begin
                    q64 = 64'h8000000000000000; r64 = 64'd0;
                end
                else begin q64 = $signed(da64) / $signed(va64);
                           r64 = $signed(da64) % $signed(va64); end
            end else begin
                if (va64 == 64'd0) begin q64 = 64'hFFFFFFFFFFFFFFFF; r64 = da64; end
                else begin q64 = da64 / va64; r64 = da64 % va64; end
            end
            exp_q = q64; exp_r = r64;
        end
        endcase
        do_run(sv, sg, d, v, exp_q, exp_r);
    end
endtask

initial begin
    clk = 0; cpurst_b = 0; flush = 0; start = 0;
    signed_mode = 0; sew = 0; dividend = 0; divisor = 0;
    errors = 0;
    repeat (3) @(posedge clk);
    cpurst_b = 1;
    repeat (2) @(posedge clk);
    #1;

    // directed: zero, divide by zero, min/-1, signs
    for (s = 0; s < 4; s = s + 1) begin
        run_ref(s[2:0], 0, 64'h0, 64'h0);
        run_ref(s[2:0], 0, 64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF);
        run_ref(s[2:0], 1, 64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF);
        run_ref(s[2:0], 0, 64'h0, 64'hFFFFFFFFFFFFFFFF);
        run_ref(s[2:0], 1, 64'h0, 64'hFFFFFFFFFFFFFFFF);
        if (s == 0) begin
            run_ref(3'd0, 1, 64'h8080808080808080, 64'h0101010101010101);
            run_ref(3'd0, 1, 64'hFFFFFFFFFFFFFFFF, 64'h0202020202020202);
        end
        if (s == 1) begin
            run_ref(3'd1, 1, 64'h8000800080008000, 64'h0001000100010001);
            run_ref(3'd1, 1, 64'hFFFFFFFFFFFFFFFF, 64'h0002000200020002);
        end
        if (s == 2) begin
            run_ref(3'd2, 1, 64'h8000000080000000, 64'h0000000100000001);
            run_ref(3'd2, 1, 64'hFFFFFFFFFFFFFFFF, 64'h0000000200000002);
        end
        if (s == 3) begin
            run_ref(3'd3, 1, 64'h8000000000000000, 64'h1);
            run_ref(3'd3, 1, 64'hFFFFFFFFFFFFFFFF, 64'h2);
        end
    end

    // random: 20 vectors per width and sign
    for (s = 0; s < 4; s = s + 1) begin
        for (n = 0; n < 20; n = n + 1) begin
            run_ref(s[2:0], 0, {$random, $random}, {$random, $random});
            run_ref(s[2:0], 1, {$random, $random}, {$random, $random});
        end
    end

    if (errors == 0) $display("PASS: aq_rvv_div (P2e)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

always #5 clk = ~clk;

endmodule
