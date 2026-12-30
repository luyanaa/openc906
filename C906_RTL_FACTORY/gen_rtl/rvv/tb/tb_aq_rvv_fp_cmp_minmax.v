`timescale 1ns/1ps
`include "fp_cmp_minmax_vectors_sv.h"
module tb_aq_rvv_fp_cmp_minmax;
    reg  [15:0] a16, b16; reg [2:0] op16; wire [15:0] r16; wire c16; wire [4:0] fl16;
    reg  [31:0] a32, b32; reg [2:0] op32; wire [31:0] r32; wire c32; wire [4:0] fl32;
    reg  [63:0] a64, b64; reg [2:0] op64; wire [63:0] r64; wire c64; wire [4:0] fl64;
    integer errors, n, i, op;

    aq_rvv_fp_cmp_minmax #(.EXP_W(5),  .FRAC_W(10)) u16(
        .a_fp(a16), .b_fp(b16), .op(op16), .result(r16), .cmp(c16), .fflags(fl16));
    aq_rvv_fp_cmp_minmax #(.EXP_W(8),  .FRAC_W(23)) u32(
        .a_fp(a32), .b_fp(b32), .op(op32), .result(r32), .cmp(c32), .fflags(fl32));
    aq_rvv_fp_cmp_minmax #(.EXP_W(11), .FRAC_W(52)) u64(
        .a_fp(a64), .b_fp(b64), .op(op64), .result(r64), .cmp(c64), .fflags(fl64));

    task check16;
        input integer idx;
        reg [15:0] er; reg ec; reg [4:0] ef;
        begin
            a16 = CMA16[idx*16 +: 16];
            b16 = CMB16[idx*16 +: 16];
            for (op = 0; op < 8; op = op + 1) begin
                op16 = op[2:0];
                #1;
                case (op)
                0: begin er=CME0_16[idx*16+:16]; ec=CMC0_16[idx]; ef=CMF0_16[idx*5+:5]; end
                1: begin er=CME1_16[idx*16+:16]; ec=CMC1_16[idx]; ef=CMF1_16[idx*5+:5]; end
                2: begin er=CME2_16[idx*16+:16]; ec=CMC2_16[idx]; ef=CMF2_16[idx*5+:5]; end
                3: begin er=CME3_16[idx*16+:16]; ec=CMC3_16[idx]; ef=CMF3_16[idx*5+:5]; end
                4: begin er=CME4_16[idx*16+:16]; ec=CMC4_16[idx]; ef=CMF4_16[idx*5+:5]; end
                5: begin er=CME5_16[idx*16+:16]; ec=CMC5_16[idx]; ef=CMF5_16[idx*5+:5]; end
                6: begin er=CME6_16[idx*16+:16]; ec=1'b0; ef=CMF6_16[idx*5+:5]; end
                default: begin er=CME7_16[idx*16+:16]; ec=1'b0; ef=CMF7_16[idx*5+:5]; end
                endcase
                if (r16 !== er || fl16 !== ef || (op <= 5 && c16 !== ec) ||
                    (op >= 6 && c16 !== 1'b0)) begin
                    $display("FAIL16 idx=%0d op=%0d a=%04x b=%04x got r=%04x c=%b fl=%02x exp r=%04x c=%b fl=%02x",
                             idx, op, a16, b16, r16, c16, fl16, er, ec, ef);
                    errors = errors + 1;
                end else n = n + 1;
            end
        end
    endtask

    task check32;
        input integer idx;
        reg [31:0] er; reg ec; reg [4:0] ef;
        begin
            a32 = CMA32[idx*32 +: 32];
            b32 = CMB32[idx*32 +: 32];
            for (op = 0; op < 8; op = op + 1) begin
                op32 = op[2:0];
                #1;
                case (op)
                0: begin er=CME0_32[idx*32+:32]; ec=CMC0_32[idx]; ef=CMF0_32[idx*5+:5]; end
                1: begin er=CME1_32[idx*32+:32]; ec=CMC1_32[idx]; ef=CMF1_32[idx*5+:5]; end
                2: begin er=CME2_32[idx*32+:32]; ec=CMC2_32[idx]; ef=CMF2_32[idx*5+:5]; end
                3: begin er=CME3_32[idx*32+:32]; ec=CMC3_32[idx]; ef=CMF3_32[idx*5+:5]; end
                4: begin er=CME4_32[idx*32+:32]; ec=CMC4_32[idx]; ef=CMF4_32[idx*5+:5]; end
                5: begin er=CME5_32[idx*32+:32]; ec=CMC5_32[idx]; ef=CMF5_32[idx*5+:5]; end
                6: begin er=CME6_32[idx*32+:32]; ec=1'b0; ef=CMF6_32[idx*5+:5]; end
                default: begin er=CME7_32[idx*32+:32]; ec=1'b0; ef=CMF7_32[idx*5+:5]; end
                endcase
                if (r32 !== er || fl32 !== ef || (op <= 5 && c32 !== ec) ||
                    (op >= 6 && c32 !== 1'b0)) begin
                    $display("FAIL32 idx=%0d op=%0d a=%08x b=%08x got r=%08x c=%b fl=%02x exp r=%08x c=%b fl=%02x",
                             idx, op, a32, b32, r32, c32, fl32, er, ec, ef);
                    errors = errors + 1;
                end else n = n + 1;
            end
        end
    endtask

    task check64;
        input integer idx;
        reg [63:0] er; reg ec; reg [4:0] ef;
        begin
            a64 = CMA64[idx*64 +: 64];
            b64 = CMB64[idx*64 +: 64];
            for (op = 0; op < 8; op = op + 1) begin
                op64 = op[2:0];
                #1;
                case (op)
                0: begin er=CME0_64[idx*64+:64]; ec=CMC0_64[idx]; ef=CMF0_64[idx*5+:5]; end
                1: begin er=CME1_64[idx*64+:64]; ec=CMC1_64[idx]; ef=CMF1_64[idx*5+:5]; end
                2: begin er=CME2_64[idx*64+:64]; ec=CMC2_64[idx]; ef=CMF2_64[idx*5+:5]; end
                3: begin er=CME3_64[idx*64+:64]; ec=CMC3_64[idx]; ef=CMF3_64[idx*5+:5]; end
                4: begin er=CME4_64[idx*64+:64]; ec=CMC4_64[idx]; ef=CMF4_64[idx*5+:5]; end
                5: begin er=CME5_64[idx*64+:64]; ec=CMC5_64[idx]; ef=CMF5_64[idx*5+:5]; end
                6: begin er=CME6_64[idx*64+:64]; ec=1'b0; ef=CMF6_64[idx*5+:5]; end
                default: begin er=CME7_64[idx*64+:64]; ec=1'b0; ef=CMF7_64[idx*5+:5]; end
                endcase
                if (r64 !== er || fl64 !== ef || (op <= 5 && c64 !== ec) ||
                    (op >= 6 && c64 !== 1'b0)) begin
                    $display("FAIL64 idx=%0d op=%0d a=%016x b=%016x got r=%016x c=%b fl=%02x exp r=%016x c=%b fl=%02x",
                             idx, op, a64, b64, r64, c64, fl64, er, ec, ef);
                    errors = errors + 1;
                end else n = n + 1;
            end
        end
    endtask

    initial begin
        errors = 0; n = 0; op = 0;
        a16=0; b16=0; op16=0; a32=0; b32=0; op32=0; a64=0; b64=0; op64=0;
        for (i = 0; i < NCM16; i = i + 1) check16(i);
        for (i = 0; i < NCM32; i = i + 1) check32(i);
        for (i = 0; i < NCM64; i = i + 1) check64(i);
        if (errors == 0) $display("PASS: FP cmp/minmax (%0d checks)", n);
        else $display("FAIL: FP cmp/minmax (%0d errors / %0d checks)", errors, n);
        $finish;
    end
endmodule
