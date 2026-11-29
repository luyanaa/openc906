`timescale 1ns/1ps
module tb_aq_rvv_fp_pack;
localparam EW32=8, FW32=23; localparam EW64=11, FW64=52;
reg [EW32-1:0] e32; reg s32; reg [FW32:0] m32; reg g32,r32,st32; reg [2:0] rm32;
wire [EW32+FW32:0] fp32; wire ov32,uf32,ix32;
reg [EW64-1:0] e64; reg s64; reg [FW64:0] m64; reg g64,r64,st64; reg [2:0] rm64;
wire [EW64+FW64:0] fp64; wire ov64,uf64,ix64;
integer errors,n;
reg [22:0] fr32;
reg [51:0] fr64;
reg [32:0] exp32; reg [64:0] exp64;
reg inc,carry; reg [FW32:0] sm32; reg [FW64:0] sm64;
reg [EW32+FW32:0] ef32; reg [EW64+FW64:0] ef64;
reg eov32,euf32,eix32,eov64,euf64,eix64;
reg [EW32-1:0] EMAX32; reg [EW64-1:0] EMAX64;

aq_rvv_fp_pack #(.EXP_W(EW32), .FRAC_W(FW32)) u32(
    .exp(e32), .sign(s32), .sig(m32), .guard(g32), .round_bit(r32), .sticky(st32), .rm(rm32),
    .fp(fp32), .overflow(ov32), .underflow(uf32), .inexact(ix32));
aq_rvv_fp_pack #(.EXP_W(EW64), .FRAC_W(FW64)) u64(
    .exp(e64), .sign(s64), .sig(m64), .guard(g64), .round_bit(r64), .sticky(st64), .rm(rm64),
    .fp(fp64), .overflow(ov64), .underflow(uf64), .inexact(ix64));

function round_inc;
    input [2:0] r;
    input sg,g,rb,st,lsb;
    begin
        case(r)
        0: round_inc = g & (rb|st|lsb);
        1: round_inc = 0;
        2: round_inc = sg & (g|rb|st);
        3: round_inc = (~sg) & (g|rb|st);
        4: round_inc = g;
        default: round_inc=0;
        endcase
    end
endfunction

task calc32; begin
    EMAX32 = 8'hFE;
    inc = round_inc(rm32,s32,g32,r32,st32,m32[0]);
    sm32 = m32 + inc;
    carry = inc && (&m32);
    exp32 = {1'b0,e32} + carry;
    eov32 = (exp32 > {1'b0,EMAX32});
    euf32 = (e32 == 0);
    eix32 = g32|r32|st32|eov32|euf32;
    if (eov32) ef32 = ((rm32==0)||(rm32==4)||(rm32==3&&!s32)||(rm32==2&&s32)) ? {s32,8'hFF,23'h0} : {s32,8'hFE,23'h7FFFFF};
    else if (euf32) ef32 = {s32,8'h0,23'h0};
    else ef32 = {s32, exp32[7:0], sm32[22:0]};
    #1;
    if (fp32!==ef32||ov32!==eov32||uf32!==euf32||ix32!==eix32) begin
        $display("FAIL32 exp=%h s=%b m=%h grs=%b%b%b rm=%0d got=%h/%b%b%b exp=%h/%b%b%b",e32,s32,m32,g32,r32,st32,rm32,fp32,ov32,uf32,ix32,ef32,eov32,euf32,eix32);
        errors=errors+1;
    end
end endtask

task calc64; begin
    EMAX64 = 11'h7FE;
    inc = round_inc(rm64,s64,g64,r64,st64,m64[0]);
    sm64 = m64 + inc;
    carry = inc && (&m64);
    exp64 = {1'b0,e64} + carry;
    eov64 = (exp64 > {1'b0,EMAX64});
    euf64 = (e64 == 0);
    eix64 = g64|r64|st64|eov64|euf64;
    if (eov64) ef64 = ((rm64==0)||(rm64==4)||(rm64==3&&!s64)||(rm64==2&&s64)) ? {s64,11'h7FF,52'h0} : {s64,11'h7FE,52'hFFFFFFFFFFFFF};
    else if (euf64) ef64 = {s64,11'h0,52'h0};
    else ef64 = {s64, exp64[10:0], sm64[51:0]};
    #1;
    if (fp64!==ef64||ov64!==eov64||uf64!==euf64||ix64!==eix64) begin
        $display("FAIL64 exp=%h s=%b m=%h grs=%b%b%b rm=%0d got=%h/%b%b%b exp=%h/%b%b%b",e64,s64,m64,g64,r64,st64,rm64,fp64,ov64,uf64,ix64,ef64,eov64,euf64,eix64);
        errors=errors+1;
    end
end endtask

initial begin
    errors=0; e32=0;s32=0;m32=0;g32=0;r32=0;st32=0;rm32=0;
    e64=0;s64=0;m64=0;g64=0;r64=0;st64=0;rm64=0;
    e32=8'h7F; s32=0; m32=24'h800000; g32=0;r32=0;st32=0; rm32=0; calc32();
    e32=8'h7F; s32=0; m32=24'hFFFFFF; g32=1;r32=0;st32=0; rm32=0; calc32();
    e32=8'hFE; s32=0; m32=24'hFFFFFF; g32=1;r32=0;st32=0; rm32=0; calc32();
    e32=8'h0;  s32=1; m32=24'h800000; g32=1;r32=1;st32=0; rm32=0; calc32();
    e64=11'h3FF; s64=0; m64=53'h10000000000000; g64=0;r64=0;st64=0; rm64=0; calc64();
    e64=11'h7FE; s64=0; m64=53'h1FFFFFFFFFFFFF; g64=1;r64=0;st64=0; rm64=0; calc64();
    e64=11'h000; s64=1; m64=53'h10000000000000; g64=0;r64=1;st64=1; rm64=1; calc64();
    for (n=0;n<200;n=n+1) begin
        e32 = 8'h1 + ({$random} % 8'hFD);
        s32 = $random; fr32 = $random; m32 = {1'b1, fr32};
        g32=$random; r32=$random; st32=$random; rm32=$random%5;
        calc32();
        e64 = 11'h1 + ({$random} % 11'h7FD);
        s64 = $random; fr64 = {$random, $random}; m64 = {1'b1, fr64[51:0]};
        g64=$random; r64=$random; st64=$random; rm64=$random%5;
        calc64();
    end
    if(errors==0)$display("PASS: aq_rvv_fp_pack (P2v-3b-2b)");else $display("FAIL %0d",errors);
    $finish;
end
endmodule
