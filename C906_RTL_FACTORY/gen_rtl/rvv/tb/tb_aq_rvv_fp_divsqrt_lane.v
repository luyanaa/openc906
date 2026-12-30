`timescale 1ns/1ps
`include "fp_divsqrt_lane_vectors_sv.h"
module tb_aq_rvv_fp_divsqrt_lane;
    reg clk, rst, flush;
    always #5 clk = ~clk;
    reg st16, md16; reg [2:0] rm16; reg [15:0] a16, b16;
    wire [15:0] r16; wire [4:0] f16; wire v16, bz16, sr16;
    reg st32, md32; reg [2:0] rm32; reg [31:0] a32, b32;
    wire [31:0] r32; wire [4:0] f32; wire v32, bz32, sr32;
    reg st64, md64; reg [2:0] rm64; reg [63:0] a64, b64;
    wire [63:0] r64; wire [4:0] f64; wire v64, bz64, sr64;
    integer errors, n, i, cyc;

    aq_rvv_fp_divsqrt_lane #(.EXP_W(5), .FRAC_W(10)) u16(
        .rvv_clk(clk), .cpurst_b(rst), .flush(flush), .start(st16),
        .mode(md16), .rm(rm16), .a_fp(a16), .b_fp(b16),
        .result(r16), .fflags(f16), .valid(v16), .busy(bz16), .start_ready(sr16));
    aq_rvv_fp_divsqrt_lane #(.EXP_W(8), .FRAC_W(23)) u32(
        .rvv_clk(clk), .cpurst_b(rst), .flush(flush), .start(st32),
        .mode(md32), .rm(rm32), .a_fp(a32), .b_fp(b32),
        .result(r32), .fflags(f32), .valid(v32), .busy(bz32), .start_ready(sr32));
    aq_rvv_fp_divsqrt_lane #(.EXP_W(11), .FRAC_W(52)) u64(
        .rvv_clk(clk), .cpurst_b(rst), .flush(flush), .start(st64),
        .mode(md64), .rm(rm64), .a_fp(a64), .b_fp(b64),
        .result(r64), .fflags(f64), .valid(v64), .busy(bz64), .start_ready(sr64));

    task run16;
        input mode_i;
        input [15:0] av, bv, ev;
        input [4:0] ef;
        input [2:0] rmv;
        input integer idx;
        begin
            @(negedge clk);
            while (!sr16) @(negedge clk);
            a16 = av; b16 = bv; md16 = mode_i; rm16 = rmv; st16 = 1'b1;
            @(negedge clk); st16 = 1'b0;
            cyc = 0;
            while (!v16 && cyc < 100) begin @(negedge clk); cyc = cyc + 1; end
            #1;
            if (!v16) begin
                $display("FAIL16 timeout mode=%b idx=%0d a=%04x b=%04x", mode_i, idx, av, bv);
                errors = errors + 1;
            end else if (r16 !== ev || f16 !== ef) begin
                $display("FAIL16 mode=%b idx=%0d rm=%0d a=%04x b=%04x got=%04x fl=%02x exp=%04x fl=%02x",
                         mode_i, idx, rmv, av, bv, r16, f16, ev, ef);
                errors = errors + 1;
            end else n = n + 1;
        end
    endtask

    task run32;
        input mode_i;
        input [31:0] av, bv, ev;
        input [4:0] ef;
        input [2:0] rmv;
        input integer idx;
        begin
            @(negedge clk);
            while (!sr32) @(negedge clk);
            a32 = av; b32 = bv; md32 = mode_i; rm32 = rmv; st32 = 1'b1;
            @(negedge clk); st32 = 1'b0;
            cyc = 0;
            while (!v32 && cyc < 150) begin @(negedge clk); cyc = cyc + 1; end
            #1;
            if (!v32) begin
                $display("FAIL32 timeout mode=%b idx=%0d a=%08x b=%08x", mode_i, idx, av, bv);
                errors = errors + 1;
            end else if (r32 !== ev || f32 !== ef) begin
                $display("FAIL32 mode=%b idx=%0d rm=%0d a=%08x b=%08x got=%08x fl=%02x exp=%08x fl=%02x",
                         mode_i, idx, rmv, av, bv, r32, f32, ev, ef);
                errors = errors + 1;
            end else n = n + 1;
        end
    endtask

    task run64;
        input mode_i;
        input [63:0] av, bv, ev;
        input [4:0] ef;
        input [2:0] rmv;
        input integer idx;
        begin
            @(negedge clk);
            while (!sr64) @(negedge clk);
            a64 = av; b64 = bv; md64 = mode_i; rm64 = rmv; st64 = 1'b1;
            @(negedge clk); st64 = 1'b0;
            cyc = 0;
            while (!v64 && cyc < 220) begin @(negedge clk); cyc = cyc + 1; end
            #1;
            if (!v64) begin
                $display("FAIL64 timeout mode=%b idx=%0d a=%016x b=%016x", mode_i, idx, av, bv);
                errors = errors + 1;
            end else if (r64 !== ev || f64 !== ef) begin
                $display("FAIL64 mode=%b idx=%0d rm=%0d a=%016x b=%016x got=%016x fl=%02x exp=%016x fl=%02x",
                         mode_i, idx, rmv, av, bv, r64, f64, ev, ef);
                errors = errors + 1;
            end else n = n + 1;
        end
    endtask

    initial begin
        clk = 0; rst = 0; flush = 0;
        st16=0; md16=0; rm16=0; a16=0; b16=0;
        st32=0; md32=0; rm32=0; a32=0; b32=0;
        st64=0; md64=0; rm64=0; a64=0; b64=0;
        errors = 0; n = 0; cyc = 0;
        repeat (3) @(posedge clk);
        rst = 1'b1;
        repeat (2) @(posedge clk);
        for (i = 0; i < NDIV16; i = i + 1)
            run16(1'b0, DIVA16[i*16+:16], DIVB16[i*16+:16], DIVE16[i*16+:16],
                  DIVF16[i*5+:5], DIVRM16[i*3+:3], i);
        for (i = 0; i < NSQ16; i = i + 1)
            run16(1'b1, SQA16[i*16+:16], 16'd0, SQE16[i*16+:16],
                  SQF16[i*5+:5], SQRM16[i*3+:3], i);
        for (i = 0; i < NDIV32; i = i + 1)
            run32(1'b0, DIVA32[i*32+:32], DIVB32[i*32+:32], DIVE32[i*32+:32],
                  DIVF32[i*5+:5], DIVRM32[i*3+:3], i);
        for (i = 0; i < NSQ32; i = i + 1)
            run32(1'b1, SQA32[i*32+:32], 32'd0, SQE32[i*32+:32],
                  SQF32[i*5+:5], SQRM32[i*3+:3], i);
        for (i = 0; i < NDIV64; i = i + 1)
            run64(1'b0, DIVA64[i*64+:64], DIVB64[i*64+:64], DIVE64[i*64+:64],
                  DIVF64[i*5+:5], DIVRM64[i*3+:3], i);
        for (i = 0; i < NSQ64; i = i + 1)
            run64(1'b1, SQA64[i*64+:64], 64'd0, SQE64[i*64+:64],
                  SQF64[i*5+:5], SQRM64[i*3+:3], i);
        if (errors == 0) $display("PASS: FP divsqrt lane (%0d vectors)", n);
        else $display("FAIL: FP divsqrt lane (%0d errors / %0d vectors)", errors, n);
        $finish;
    end
endmodule
