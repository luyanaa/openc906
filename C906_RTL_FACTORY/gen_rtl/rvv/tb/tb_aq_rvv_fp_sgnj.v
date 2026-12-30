`timescale 1ns/1ps
`include "fp_sgnj_vectors_sv.h"
module tb_aq_rvv_fp_sgnj;
reg [15:0] a16,b16; reg [1:0] o16; wire [15:0] r16;
reg [31:0] a32,b32; reg [1:0] o32; wire [31:0] r32;
reg [63:0] a64,b64; reg [1:0] o64; wire [63:0] r64;
integer errors,n,i,op;
aq_rvv_fp_sgnj #(.W(16)) u16(.a_fp(a16),.b_fp(b16),.op(o16),.result(r16));
aq_rvv_fp_sgnj #(.W(32)) u32(.a_fp(a32),.b_fp(b32),.op(o32),.result(r32));
aq_rvv_fp_sgnj #(.W(64)) u64(.a_fp(a64),.b_fp(b64),.op(o64),.result(r64));
task chk16; input integer idx; reg [15:0] e;
begin a16=SGA16[idx*16+:16]; b16=SGB16[idx*16+:16];
 for(op=0;op<3;op=op+1) begin o16=op[1:0]; #1;
  case(op) 0:e=SGE0_16[idx*16+:16]; 1:e=SGE1_16[idx*16+:16]; default:e=SGE2_16[idx*16+:16]; endcase
  if(r16!==e) begin $display("FAIL16 idx=%0d op=%0d a=%04x b=%04x got=%04x exp=%04x",idx,op,a16,b16,r16,e); errors=errors+1; end else n=n+1;
 end
end endtask
task chk32; input integer idx; reg [31:0] e;
begin a32=SGA32[idx*32+:32]; b32=SGB32[idx*32+:32];
 for(op=0;op<3;op=op+1) begin o32=op[1:0]; #1;
  case(op) 0:e=SGE0_32[idx*32+:32]; 1:e=SGE1_32[idx*32+:32]; default:e=SGE2_32[idx*32+:32]; endcase
  if(r32!==e) begin $display("FAIL32 idx=%0d op=%0d a=%08x b=%08x got=%08x exp=%08x",idx,op,a32,b32,r32,e); errors=errors+1; end else n=n+1;
 end
end endtask
task chk64; input integer idx; reg [63:0] e;
begin a64=SGA64[idx*64+:64]; b64=SGB64[idx*64+:64];
 for(op=0;op<3;op=op+1) begin o64=op[1:0]; #1;
  case(op) 0:e=SGE0_64[idx*64+:64]; 1:e=SGE1_64[idx*64+:64]; default:e=SGE2_64[idx*64+:64]; endcase
  if(r64!==e) begin $display("FAIL64 idx=%0d op=%0d a=%016x b=%016x got=%016x exp=%016x",idx,op,a64,b64,r64,e); errors=errors+1; end else n=n+1;
 end
end endtask
initial begin errors=0;n=0;a16=0;b16=0;o16=0;a32=0;b32=0;o32=0;a64=0;b64=0;o64=0;
 for(i=0;i<NSG16;i=i+1) chk16(i); for(i=0;i<NSG32;i=i+1) chk32(i); for(i=0;i<NSG64;i=i+1) chk64(i);
 if(errors==0) $display("PASS: FP sgnj (%0d checks)",n); else $display("FAIL: FP sgnj (%0d errors / %0d checks)",errors,n);
 $finish; end
endmodule
