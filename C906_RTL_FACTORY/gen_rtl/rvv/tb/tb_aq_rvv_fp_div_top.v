`timescale 1ns/1ps
`include "div_vectors_sv.h"
module tb_aq_rvv_fp_div_top;
reg [31:0] a32,b32; reg [63:0] a64,b64;
reg [2:0] rm;
wire [31:0] r32; wire [4:0] f32;
wire [63:0] r64; wire [4:0] f64;
reg [47:0] q32,rem32; reg [105:0] q64,rem64;
integer errors, n;
reg [5:0] lza, lzb;
reg [23:0] ma32n, mb32n;
reg [52:0] ma64n, mb64n;
integer jj;
wire s32; wire [7:0] e32; wire [22:0] f32a; wire [23:0] ma32a,mb32; wire [2:0] ca32,cb32;
wire z32a,su32a,no32a,in32a,na32a,z32b,su32b,no32b,in32b,na32b;
aq_rvv_fp_unpack #(.EXP_W(8),.FRAC_W(23)) u32a(.fp(a32),.sign(s32),.exp(e32),.frac(f32a),.sig(ma32a),.cls(ca32),.is_zero(z32a),.is_sub(su32a),.is_norm(no32a),.is_inf(in32a),.is_nan(na32a));
aq_rvv_fp_unpack #(.EXP_W(8),.FRAC_W(23)) u32b(.fp(b32),.sign(),.exp(),.frac(),.sig(mb32),.cls(cb32),.is_zero(z32b),.is_sub(su32b),.is_norm(no32b),.is_inf(in32b),.is_nan(na32b));
wire s64; wire [10:0] e64; wire [51:0] f64a; wire [52:0] ma64,mb64; wire [2:0] ca64,cb64;
wire z64a,su64a,no64a,in64a,na64a,z64b,su64b,no64b,in64b,na64b;
aq_rvv_fp_unpack #(.EXP_W(11),.FRAC_W(52)) u64a(.fp(a64),.sign(s64),.exp(e64),.frac(f64a),.sig(ma64),.cls(ca64),.is_zero(z64a),.is_sub(su64a),.is_norm(no64a),.is_inf(in64a),.is_nan(na64a));
aq_rvv_fp_unpack #(.EXP_W(11),.FRAC_W(52)) u64b(.fp(b64),.sign(),.exp(),.frac(),.sig(mb64),.cls(cb64),.is_zero(z64b),.is_sub(su64b),.is_norm(no64b),.is_inf(in64b),.is_nan(na64b));
aq_rvv_fp_div_top #(.EXP_W(8),.FRAC_W(23)) dut32(.a_fp(a32),.b_fp(b32),.q(q32),.rem(rem32),.rm(rm),.result(r32),.fflags(f32));
aq_rvv_fp_div_top #(.EXP_W(11),.FRAC_W(52)) dut64(.a_fp(a64),.b_fp(b64),.q(q64),.rem(rem64),.rm(rm),.result(r64),.fflags(f64));
task run32(input [31:0] av, input [31:0] bv, input [31:0] ev, input [4:0] ef, input integer idx);
  begin
    a32=av; b32=bv; rm=3'b000;
    #1;
    if ((ca32==3'd1 || ca32==3'd2) && (cb32==3'd1 || cb32==3'd2)) begin
      reg [47:0] num;
      lza=0; lzb=0;
      if (ca32==3'd1) begin lza=24; for(jj=0;jj<24;jj=jj+1) if(ma32a[jj]) lza=23-jj; end
      if (cb32==3'd1) begin lzb=24; for(jj=0;jj<24;jj=jj+1) if(mb32[jj]) lzb=23-jj; end
      ma32n=ma32a<<lza; mb32n=mb32<<lzb;
      num={ma32n,24'd0}; q32=num/mb32n; rem32=num%mb32n;
    end else begin q32=0; rem32=0; end
    #1;
    if (r32 !== ev || f32 !== ef) begin
      $display("FAIL d32_%0d: a=%08x b=%08x got r=%08x f=%02x exp r=%08x f=%02x",idx,av,bv,r32,f32,ev,ef);
      errors=errors+1;
    end else n=n+1;
  end
endtask
task run64(input [63:0] av, input [63:0] bv, input [63:0] ev, input [4:0] ef, input integer idx);
  begin
    a64=av; b64=bv; rm=3'b000;
    #1;
    if ((ca64==3'd1 || ca64==3'd2) && (cb64==3'd1 || cb64==3'd2)) begin
      reg [105:0] num;
      lza=0; lzb=0;
      if (ca64==3'd1) begin lza=53; for(jj=0;jj<53;jj=jj+1) if(ma64[jj]) lza=52-jj; end
      if (cb64==3'd1) begin lzb=53; for(jj=0;jj<53;jj=jj+1) if(mb64[jj]) lzb=52-jj; end
      ma64n=ma64<<lza; mb64n=mb64<<lzb;
      num={ma64n,53'd0}; q64=num/mb64n; rem64=num%mb64n;
    end else begin q64=0; rem64=0; end
    #1;
    if (r64 !== ev || f64 !== ef) begin
      $display("FAIL d64_%0d: a=%016x b=%016x got r=%016x f=%02x exp r=%016x f=%02x",idx,av,bv,r64,f64,ev,ef);
      errors=errors+1;
    end else n=n+1;
  end
endtask
integer i;
initial begin
  errors=0; n=0; rm=0; a32=0;b32=0;a64=0;b64=0;
  for(i=0;i<NV32;i++) run32(V32_A[i*32 +: 32], V32_B[i*32 +: 32], V32_E[i*32 +: 32], V32_FL[i*5 +: 5], i);
  for(i=0;i<NV64;i++) run64(V64_A[i*64 +: 64], V64_B[i*64 +: 64], V64_E[i*64 +: 64], V64_FL[i*5 +: 5], i);
  if(errors==0) $display("PASS: FP divide top (%0d vectors)", n);
  else $display("FAIL: FP divide top %0d errors / %0d vectors", errors, n);
  $finish;
end
endmodule
