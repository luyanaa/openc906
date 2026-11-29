`timescale 1ns/1ps
module tb_aq_rvv_lzc;
reg [63:0] src;
reg [2:0] sew;
reg mode;
wire [63:0] counts;
wire [6:0] count64;
integer errors, i, n, s, m;
reg [7:0] c8;
reg [15:0] c16;
reg [31:0] c32;
reg [63:0] c64;
reg [63:0] exp;
reg [6:0] exp64;

aq_rvv_lzc dut(.src(src), .sew(sew), .mode(mode), .counts(counts), .count64(count64));

function [7:0] ref8;
    input [7:0] x;
    input       md;
    integer j;
    reg f;
    begin
        ref8 = 0; f = 0;
        for (j = 7; j >= 0; j = j - 1)
            if (!f) begin
                if (x[j] === md) ref8 = ref8 + 1;
                else f = 1;
            end
    end
endfunction
function [15:0] ref16;
    input [15:0] x; input md; integer j; reg f; begin
        ref16 = 0; f = 0;
        for (j = 15; j >= 0; j = j - 1)
            if (!f) begin if (x[j] === md) ref16 = ref16 + 1; else f = 1; end
    end
endfunction
function [31:0] ref32;
    input [31:0] x; input md; integer j; reg f; begin
        ref32 = 0; f = 0;
        for (j = 31; j >= 0; j = j - 1)
            if (!f) begin if (x[j] === md) ref32 = ref32 + 1; else f = 1; end
    end
endfunction
function [63:0] ref64;
    input [63:0] x; input md; integer j; reg f; begin
        ref64 = 0; f = 0;
        for (j = 63; j >= 0; j = j - 1)
            if (!f) begin if (x[j] === md) ref64 = ref64 + 1; else f = 1; end
    end
endfunction

task check;
    input [127:0] nm;
    begin
        #1;
        if (counts !== exp || count64 !== exp64) begin
            $display("FAIL %0s src=%h sew=%0d mode=%b got=%h/%0d exp=%h/%0d",
                     nm, src, sew, mode, counts, count64, exp, exp64);
            errors = errors + 1;
        end
    end
endtask

initial begin
    errors = 0; src = 0; sew = 0; mode = 0;

    // directed all-zero / all-one / high-bit / low-bit
    sew = 3'd0; mode = 0; src = 64'h0;
    for (i=0;i<8;i=i+1) exp[8*i+:8] = 8; exp64 = 64; check("e8 zeros");
    mode = 1; src = 64'hFFFFFFFFFFFFFFFF;
    for (i=0;i<8;i=i+1) exp[8*i+:8] = 8; exp64 = 64; check("e8 ones");
    mode = 0; src = 64'h8080808080808080;
    for (i=0;i<8;i=i+1) exp[8*i+:8] = 0; exp64 = 0; check("e8 high");
    mode = 0; src = 64'h0101010101010101;
    for (i=0;i<8;i=i+1) exp[8*i+:8] = 7; exp64 = 7; check("e8 low");

    sew = 3'd1; mode = 0; src = 64'h0;
    for (i=0;i<4;i=i+1) exp[16*i+:16] = 16; exp64 = 64; check("e16 zeros");
    mode = 0; src = 64'h8000800080008000;
    for (i=0;i<4;i=i+1) exp[16*i+:16] = 0; exp64 = 0; check("e16 high");

    sew = 3'd2; mode = 0; src = 64'h0;
    for (i=0;i<2;i=i+1) exp[32*i+:32] = 32; exp64 = 64; check("e32 zeros");
    mode = 1; src = 64'hFFFFFFFFFFFFFFFF;
    for (i=0;i<2;i=i+1) exp[32*i+:32] = 32; exp64 = 64; check("e32 ones");

    sew = 3'd3; mode = 0; src = 64'h0;
    exp = {57'b0, 7'd64}; exp64 = 64; check("e64 zeros");
    mode = 1; src = 64'hFFFFFFFFFFFFFFFF;
    exp = {57'b0, 7'd64}; exp64 = 64; check("e64 ones");
    mode = 0; src = 64'h0000000100000000;
    exp = {57'b0, 7'd31}; exp64 = 31; check("e64 2^32");

    // random per SEW/mode
    for (s = 0; s < 4; s = s + 1) begin
        for (m = 0; m < 2; m = m + 1) begin
            sew = s[2:0]; mode = m[0];
            for (n = 0; n < 100; n = n + 1) begin
                src = {$random, $random};
                exp64 = mode ? ref64(src, 1'b1) : ref64(src, 1'b0);
                case (sew)
                0: for (i=0;i<8;i=i+1) exp[8*i+:8] = mode ? ref8(src[8*i+:8],1'b1) : ref8(src[8*i+:8],1'b0);
                1: for (i=0;i<4;i=i+1) exp[16*i+:16] = mode ? ref16(src[16*i+:16],1'b1) : ref16(src[16*i+:16],1'b0);
                2: for (i=0;i<2;i=i+1) exp[32*i+:32] = mode ? ref32(src[32*i+:32],1'b1) : ref32(src[32*i+:32],1'b0);
                default: exp = {57'b0, exp64};
                endcase
                check("random");
            end
        end
    end

    if (errors == 0) $display("PASS: aq_rvv_lzc (P2v-2)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end
endmodule
