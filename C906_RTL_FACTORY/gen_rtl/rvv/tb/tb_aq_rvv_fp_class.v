`timescale 1ns/1ps
`include "fp_class_vectors_sv.h"
module tb_aq_rvv_fp_class;
    reg  [15:0] a16; wire [9:0] c16;
    reg  [31:0] a32; wire [9:0] c32;
    reg  [63:0] a64; wire [9:0] c64;
    integer errors, n, i;
    aq_rvv_fp_class #(.EXP_W(5),  .FRAC_W(10)) u16(.a_fp(a16), .cls(c16));
    aq_rvv_fp_class #(.EXP_W(8),  .FRAC_W(23)) u32(.a_fp(a32), .cls(c32));
    aq_rvv_fp_class #(.EXP_W(11), .FRAC_W(52)) u64(.a_fp(a64), .cls(c64));
    task check16;
        input integer idx;
        reg [9:0] ec;
        begin
            a16 = CLA16[idx*16 +: 16]; #1;
            ec = CLE16[idx*10 +: 10];
            if (c16 !== ec) begin
                $display("FAIL16 idx=%0d a=%04x got=%03x exp=%03x", idx, a16, c16, ec);
                errors = errors + 1;
            end else n = n + 1;
        end
    endtask
    task check32;
        input integer idx;
        reg [9:0] ec;
        begin
            a32 = CLA32[idx*32 +: 32]; #1;
            ec = CLE32[idx*10 +: 10];
            if (c32 !== ec) begin
                $display("FAIL32 idx=%0d a=%08x got=%03x exp=%03x", idx, a32, c32, ec);
                errors = errors + 1;
            end else n = n + 1;
        end
    endtask
    task check64;
        input integer idx;
        reg [9:0] ec;
        begin
            a64 = CLA64[idx*64 +: 64]; #1;
            ec = CLE64[idx*10 +: 10];
            if (c64 !== ec) begin
                $display("FAIL64 idx=%0d a=%016x got=%03x exp=%03x", idx, a64, c64, ec);
                errors = errors + 1;
            end else n = n + 1;
        end
    endtask
    initial begin
        errors = 0; n = 0; a16=0; a32=0; a64=0;
        for (i = 0; i < NCL16; i = i + 1) check16(i);
        for (i = 0; i < NCL32; i = i + 1) check32(i);
        for (i = 0; i < NCL64; i = i + 1) check64(i);
        if (errors == 0) $display("PASS: FP class (%0d vectors)", n);
        else $display("FAIL: FP class (%0d errors / %0d vectors)", errors, n);
        $finish;
    end
endmodule
