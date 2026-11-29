`timescale 1ns/1ps
`include "sqrt_vectors_sv.h"
module tb_aq_rvv_fp_sqrt_top;
reg [31:0] a32; reg [63:0] a64; reg [2:0] rm;
wire [31:0] r32; wire [4:0] f32;
wire [63:0] r64; wire [4:0] f64;
reg [49:0] root32,rem32; reg [107:0] root64,rem64;
integer errors, n;
wire s32; wire [7:0] e32; wire [22:0] f32a; wire [23:0] ma32; wire [2:0] ca32;
wire z32,su32,no32,in32,na32;
aq_rvv_fp_unpack #(.EXP_W(8),.FRAC_W(23)) u32(.fp(a32),.sign(s32),.exp(e32),.frac(f32a),.sig(ma32),.cls(ca32),.is_zero(z32),.is_sub(su32),.is_norm(no32),.is_inf(in32),.is_nan(na32));
wire s64; wire [10:0] e64; wire [51:0] f64a; wire [52:0] ma64; wire [2:0] ca64;
wire z64,su64,no64,in64,na64;
aq_rvv_fp_unpack #(.EXP_W(11),.FRAC_W(52)) u64(.fp(a64),.sign(s64),.exp(e64),.frac(f64a),.sig(ma64),.cls(ca64),.is_zero(z64),.is_sub(su64),.is_norm(no64),.is_inf(in64),.is_nan(na64));
aq_rvv_fp_sqrt_top #(.EXP_W(8),.FRAC_W(23)) dut32(.a_fp(a32),.root(root32),.rem(rem32),.rm(rm),.result(r32),.fflags(f32));
aq_rvv_fp_sqrt_top #(.EXP_W(11),.FRAC_W(52)) dut64(.a_fp(a64),.root(root64),.rem(rem64),.rm(rm),.result(r64),.fflags(f64));

function [49:0] isqrt50(input [49:0] x);
  reg [49:0] remv, rootv, workv, trialv; integer i;
  begin
    remv=0; rootv=0; workv=x;
    for(i=0;i<25;i=i+1) begin
      remv=(remv<<2)|workv[49:48]; workv=workv<<2;
      trialv=(rootv<<2)|1;
      if(remv>=trialv) begin remv=remv-trialv; rootv=(rootv<<1)|1; end else rootv=rootv<<1;
    end
    isqrt50=rootv;
  end
endfunction
function [49:0] rem50(input [49:0] x);
  reg [49:0] remv, rootv, workv, trialv; integer i;
  begin
    remv=0; rootv=0; workv=x;
    for(i=0;i<25;i=i+1) begin
      remv=(remv<<2)|workv[49:48]; workv=workv<<2;
      trialv=(rootv<<2)|1;
      if(remv>=trialv) begin remv=remv-trialv; rootv=(rootv<<1)|1; end else rootv=rootv<<1;
    end
    rem50=remv;
  end
endfunction
function [107:0] isqrt108(input [107:0] x);
  reg [107:0] remv, rootv, workv, trialv; integer i;
  begin
    remv=0; rootv=0; workv=x;
    for(i=0;i<54;i=i+1) begin
      remv=(remv<<2)|workv[107:106]; workv=workv<<2;
      trialv=(rootv<<2)|1;
      if(remv>=trialv) begin remv=remv-trialv; rootv=(rootv<<1)|1; end else rootv=rootv<<1;
    end
    isqrt108=rootv;
  end
endfunction
function [107:0] rem108(input [107:0] x);
  reg [107:0] remv, rootv, workv, trialv; integer i;
  begin
    remv=0; rootv=0; workv=x;
    for(i=0;i<54;i=i+1) begin
      remv=(remv<<2)|workv[107:106]; workv=workv<<2;
      trialv=(rootv<<2)|1;
      if(remv>=trialv) begin remv=remv-trialv; rootv=(rootv<<1)|1; end else rootv=rootv<<1;
    end
    rem108=remv;
  end
endfunction

task run32(input [31:0] av, input [31:0] ev, input [4:0] ef, input integer idx);
  reg signed [8:0] eav, tv; reg scale; reg [6:0] lzv; reg [49:0] rad; integer jj;
  begin
    a32=av; rm=3'b000;
    #1;
    if (ca32==3'd1 || ca32==3'd2) begin
      if (!s32) begin
        eav = (e32==0) ? (1-127) : ($signed({1'b0,e32})-127);
        lzv=24; for(jj=0;jj<24;jj=jj+1) if(ma32[jj]) lzv=23-jj;
        tv = eav - lzv - 23;
        scale = tv[0];
        rad = ({{26{1'b0}},ma32} << lzv) << (24 + scale);
        root32 = isqrt50(rad); rem32 = rem50(rad);
      end else begin root32=0; rem32=0; end
    end else begin root32=0; rem32=0; end
    #1;
    if (r32 !== ev || f32 !== ef) begin
      $display("FAIL s32_%0d: a=%08x got r=%08x f=%02x exp r=%08x f=%02x rad=%010x root=%010x rem=%010x",idx,av,r32,f32,ev,ef,rad,root32,rem32);
      errors=errors+1;
    end else n=n+1;
  end
endtask
task run64(input [63:0] av, input [63:0] ev, input [4:0] ef, input integer idx);
  reg signed [11:0] eav, tv; reg scale; reg [6:0] lzv; reg [107:0] rad; integer jj;
  begin
    a64=av; rm=3'b000;
    #1;
    if (ca64==3'd1 || ca64==3'd2) begin
      if (!s64) begin
        eav = (e64==0) ? (1-1023) : ($signed({1'b0,e64})-1023);
        lzv=53; for(jj=0;jj<53;jj=jj+1) if(ma64[jj]) lzv=52-jj;
        tv = eav - lzv - 52;
        scale = tv[0];
        rad = ({{55{1'b0}},ma64} << lzv) << (53 + 1 + scale);
        root64 = isqrt108(rad); rem64 = rem108(rad);
      end else begin root64=0; rem64=0; end
    end else begin root64=0; rem64=0; end
    #1;
    if (r64 !== ev || f64 !== ef) begin
      $display("FAIL s64_%0d: a=%016x got r=%016x f=%02x exp r=%016x f=%02x rad=%028x root=%028x rem=%028x",idx,av,r64,f64,ev,ef,rad,root64,rem64);
      errors=errors+1;
    end else n=n+1;
  end
endtask
integer i;
initial begin
  errors=0; n=0; rm=0; a32=0;a64=0; root32=0;rem32=0;root64=0;rem64=0;
  for(i=0;i<NS32;i++) run32(S32_A[i*32 +: 32], S32_E[i*32 +: 32], S32_FL[i*5 +: 5], i);
  for(i=0;i<NS64;i++) run64(S64_A[i*64 +: 64], S64_E[i*64 +: 64], S64_FL[i*5 +: 5], i);
  if(errors==0) $display("PASS: FP sqrt top (%0d vectors)", n);
  else $display("FAIL: FP sqrt top %0d errors / %0d vectors", errors, n);
  $finish;
end
endmodule
