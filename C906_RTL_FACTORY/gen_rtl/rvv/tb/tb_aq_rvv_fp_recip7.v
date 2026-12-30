`timescale 1ns/1ps
`include "fp_recip7_vectors_sv.h"
module tb_aq_rvv_fp_recip7;
    reg  [15:0] a16; reg [2:0] rm16; reg md16;
    wire [15:0] r16; wire [4:0] f16;
    reg  [31:0] a32; reg [2:0] rm32; reg md32;
    wire [31:0] r32; wire [4:0] f32;
    reg  [63:0] a64; reg [2:0] rm64; reg md64;
    wire [63:0] r64; wire [4:0] f64;
    integer errors, n, i;
    aq_rvv_fp_recip7 #(.EXP_W(5), .FRAC_W(10)) u16(
        .a_fp(a16), .rm(rm16), .mode(md16), .result(r16), .fflags(f16));
    aq_rvv_fp_recip7 #(.EXP_W(8), .FRAC_W(23)) u32(
        .a_fp(a32), .rm(rm32), .mode(md32), .result(r32), .fflags(f32));
    aq_rvv_fp_recip7 #(.EXP_W(11), .FRAC_W(52)) u64(
        .a_fp(a64), .rm(rm64), .mode(md64), .result(r64), .fflags(f64));

    task rec16;
        input integer idx;
        reg [15:0] er; reg [4:0] ef;
        begin
            a16 = RECA16[idx*16 +: 16]; rm16 = RECRM16[idx*3 +: 3]; md16 = 1'b0;
            #1; er = RECE16[idx*16 +: 16]; ef = RECF16[idx*5 +: 5];
            if (r16 !== er || f16 !== ef) begin
                $display("FAIL rec16 idx=%0d a=%04x rm=%0d got=%04x fl=%02x exp=%04x fl=%02x",
                         idx, a16, rm16, r16, f16, er, ef);
                errors = errors + 1;
            end else n = n + 1;
        end
    endtask

    task rsq16;
        input integer idx;
        reg [15:0] er; reg [4:0] ef;
        begin
            a16 = RSQA16[idx*16 +: 16]; rm16 = 0; md16 = 1'b1;
            #1; er = RSQE16[idx*16 +: 16]; ef = RSQF16[idx*5 +: 5];
            if (r16 !== er || f16 !== ef) begin
                $display("FAIL rsq16 idx=%0d a=%04x got=%04x fl=%02x exp=%04x fl=%02x",
                         idx, a16, r16, f16, er, ef);
                errors = errors + 1;
            end else n = n + 1;
        end
    endtask

    task rec32;
        input integer idx;
        reg [31:0] er; reg [4:0] ef;
        begin
            a32 = RECA32[idx*32 +: 32]; rm32 = RECRM32[idx*3 +: 3]; md32 = 1'b0;
            #1; er = RECE32[idx*32 +: 32]; ef = RECF32[idx*5 +: 5];
            if (r32 !== er || f32 !== ef) begin
                $display("FAIL rec32 idx=%0d a=%08x rm=%0d got=%08x fl=%02x exp=%08x fl=%02x",
                         idx, a32, rm32, r32, f32, er, ef);
                errors = errors + 1;
            end else n = n + 1;
        end
    endtask

    task rsq32;
        input integer idx;
        reg [31:0] er; reg [4:0] ef;
        begin
            a32 = RSQA32[idx*32 +: 32]; rm32 = 0; md32 = 1'b1;
            #1; er = RSQE32[idx*32 +: 32]; ef = RSQF32[idx*5 +: 5];
            if (r32 !== er || f32 !== ef) begin
                $display("FAIL rsq32 idx=%0d a=%08x got=%08x fl=%02x exp=%08x fl=%02x",
                         idx, a32, r32, f32, er, ef);
                errors = errors + 1;
            end else n = n + 1;
        end
    endtask

    task rec64;
        input integer idx;
        reg [63:0] er; reg [4:0] ef;
        begin
            a64 = RECA64[idx*64 +: 64]; rm64 = RECRM64[idx*3 +: 3]; md64 = 1'b0;
            #1; er = RECE64[idx*64 +: 64]; ef = RECF64[idx*5 +: 5];
            if (r64 !== er || f64 !== ef) begin
                $display("FAIL rec64 idx=%0d a=%016x rm=%0d got=%016x fl=%02x exp=%016x fl=%02x",
                         idx, a64, rm64, r64, f64, er, ef);
                errors = errors + 1;
            end else n = n + 1;
        end
    endtask

    task rsq64;
        input integer idx;
        reg [63:0] er; reg [4:0] ef;
        begin
            a64 = RSQA64[idx*64 +: 64]; rm64 = 0; md64 = 1'b1;
            #1; er = RSQE64[idx*64 +: 64]; ef = RSQF64[idx*5 +: 5];
            if (r64 !== er || f64 !== ef) begin
                $display("FAIL rsq64 idx=%0d a=%016x got=%016x fl=%02x exp=%016x fl=%02x",
                         idx, a64, r64, f64, er, ef);
                errors = errors + 1;
            end else n = n + 1;
        end
    endtask

    initial begin
        errors = 0; n = 0;
        a16=0; rm16=0; md16=0; a32=0; rm32=0; md32=0; a64=0; rm64=0; md64=0;
        for (i = 0; i < NREC16; i = i + 1) rec16(i);
        for (i = 0; i < NRSQ16; i = i + 1) rsq16(i);
        for (i = 0; i < NREC32; i = i + 1) rec32(i);
        for (i = 0; i < NRSQ32; i = i + 1) rsq32(i);
        for (i = 0; i < NREC64; i = i + 1) rec64(i);
        for (i = 0; i < NRSQ64; i = i + 1) rsq64(i);
        if (errors == 0) $display("PASS: FP recip7 (%0d checks)", n);
        else $display("FAIL: FP recip7 (%0d errors / %0d checks)", errors, n);
        $finish;
    end
endmodule
