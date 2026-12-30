`timescale 1ns/1ps
`include "fp_narrow_vectors_sv.h"
module tb_aq_rvv_fp_narrow;
integer errors,n,i;
reg [31:0] a0; reg rd0; reg [2:0] r0; wire [15:0] e0; wire [4:0] f0;
aq_rvv_fp_narrow #(.EW_S(8),.FR_S(23),.EW_D(5),.FR_D(10)) u0(.a_fp(a0),.rm(r0),.rod(rd0),.result(e0),.fflags(f0));
task chk0; input integer idx; reg [15:0] er; reg [4:0] ef;
begin a0=NCA0[idx*32+:32]; rd0=NCRD0[idx]; r0=NCRM0[idx*3+:3]; #1;
 er=NCE0[idx*16+:16]; ef=NCF0[idx*5+:5];
 if(e0!==er || f0!==ef) begin $display("FAIL narrow c0 idx=%0d a=%h rod=%b rm=%0d got=%h/%02x exp=%h/%02x",idx,a0,rd0,r0,e0,f0,er,ef); errors=errors+1; end else n=n+1;
end endtask
reg [63:0] a1; reg rd1; reg [2:0] r1; wire [31:0] e1; wire [4:0] f1;
aq_rvv_fp_narrow #(.EW_S(11),.FR_S(52),.EW_D(8),.FR_D(23)) u1(.a_fp(a1),.rm(r1),.rod(rd1),.result(e1),.fflags(f1));
task chk1; input integer idx; reg [31:0] er; reg [4:0] ef;
begin a1=NCA1[idx*64+:64]; rd1=NCRD1[idx]; r1=NCRM1[idx*3+:3]; #1;
 er=NCE1[idx*32+:32]; ef=NCF1[idx*5+:5];
 if(e1!==er || f1!==ef) begin $display("FAIL narrow c1 idx=%0d a=%h rod=%b rm=%0d got=%h/%02x exp=%h/%02x",idx,a1,rd1,r1,e1,f1,er,ef); errors=errors+1; end else n=n+1;
end endtask
initial begin errors=0;n=0;
a0=0;rd0=0;r0=0;
a1=0;rd1=0;r1=0;
for(i=0;i<360;i=i+1) chk0(i);
for(i=0;i<360;i=i+1) chk1(i);
if(errors==0) $display("PASS: FP narrow (%0d checks)",n); else $display("FAIL: FP narrow (%0d errors / %0d checks)",errors,n);
$finish; end
endmodule
