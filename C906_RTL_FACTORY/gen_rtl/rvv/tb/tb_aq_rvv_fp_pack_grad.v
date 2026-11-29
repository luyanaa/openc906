`timescale 1ns/1ps
module tb_aq_rvv_fp_pack_grad;
localparam EW32=8, FW32=23; localparam EW64=11, FW64=52;
reg signed [EW32+4:0] er32;
reg s32; reg [FW32:0] m32; reg g32,r32,st32; reg [2:0] rm32;
wire [EW32+FW32:0] fp32; wire ov32,uf32,nx32;
reg signed [EW64+4:0] er64;
reg s64; reg [FW64:0] m64; reg g64,r64,st64; reg [2:0] rm64;
wire [EW64+FW64:0] fp64; wire ov64,uf64,nx64;
integer errors;
aq_rvv_fp_pack_grad #(.EXP_W(EW32),.FRAC_W(FW32)) u32(.Eres(er32),.sign(s32),.sig(m32),.guard(g32),.round_bit(r32),.sticky(st32),.rm(rm32),.fp(fp32),.ovf(ov32),.uf(uf32),.nx(nx32));
aq_rvv_fp_pack_grad #(.EXP_W(EW64),.FRAC_W(FW64)) u64(.Eres(er64),.sign(s64),.sig(m64),.guard(g64),.round_bit(r64),.sticky(st64),.rm(rm64),.fp(fp64),.ovf(ov64),.uf(uf64),.nx(nx64));
task c32; input [127:0] nm; input [31:0] ef; input eo,eu,en; begin #1; if(fp32!==ef||ov32!==eo||uf32!==eu||nx32!==en) begin $display("FAIL32 %0s Eres=%0d sig=%h got=%h/%b%b%b exp=%h/%b%b%b",nm,er32,m32,fp32,ov32,uf32,nx32,ef,eo,eu,en); errors=errors+1; end end endtask
task c64; input [127:0] nm; input [63:0] ef; input eo,eu,en; begin #1; if(fp64!==ef||ov64!==eo||uf64!==eu||nx64!==en) begin $display("FAIL64 %0s Eres=%0d sig=%h got=%h/%b%b%b exp=%h/%b%b%b",nm,er64,m64,fp64,ov64,uf64,nx64,ef,eo,eu,en); errors=errors+1; end end endtask
initial begin
 errors=0; er32=0;s32=0;m32=0;g32=0;r32=0;st32=0;rm32=0; er64=0;s64=0;m64=0;g64=0;r64=0;st64=0;rm64=0;
 // FP32 normal / exact subnormal / inexact underflow / overflow
 er32=0; m32=24'h800000; c32("1.0",32'h3F800000,0,0,0);
 er32=-126; m32=24'h800000; c32("min normal",32'h00800000,0,0,0);
 er32=-127; m32=24'h800000; c32("2^-127",32'h00400000,0,0,0);
 er32=-149; m32=24'h800000; c32("2^-149",32'h00000001,0,0,0);
 er32=-150; m32=24'h800000; c32("2^-150 tie",32'h00000000,0,1,1);
 er32=-127; m32=24'h800001; g32=0; c32("sub tie",32'h00400000,0,1,1);
 er32=-127; m32=24'h800001; g32=1; c32("sub round",32'h00400001,0,1,1);
 er32=128; m32=24'h800000; c32("ovf",32'h7F800000,1,0,1);
 // FP64
 er64=0; s64=0;m64=53'h10000000000000;g64=0;r64=0;st64=0; c64("64 1.0",64'h3FF0000000000000,0,0,0);
 er64=-1022; m64=53'h10000000000000; c64("64 min normal",64'h0010000000000000,0,0,0);
 er64=-1023; m64=53'h10000000000000; c64("64 2^-1023",64'h0008000000000000,0,0,0);
 er64=-1074; m64=53'h10000000000000; c64("64 2^-1074",64'h0000000000000001,0,0,0);
 er64=-1075; m64=53'h10000000000000; c64("64 2^-1075",64'h0,0,1,1);
 er64=1024; m64=53'h10000000000000; c64("64 ovf",64'h7FF0000000000000,1,0,1);
 if(errors==0)$display("PASS: aq_rvv_fp_pack_grad (P2v-3b-2b-3)"); else $display("FAIL %0d",errors); $finish;
end
endmodule
