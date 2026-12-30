`timescale 1ns/1ps
`include "fp_int2fp_vectors_sv.h"
module tb_aq_rvv_fp_int2fp;
integer errors,n,i;

reg [15:0] a0; reg sg0; reg [2:0] r0; wire [15:0] e0; wire [4:0] f0;
aq_rvv_fp_int2fp #(.SW(16),.EXP_W(5),.FRAC_W(10)) u0(.x(a0),.is_signed(sg0),.rm(r0),.result(e0),.fflags(f0));
task chk0; input integer idx; reg [15:0] er; reg [4:0] ef;
begin a0=I2FA0[idx*16+:16]; sg0=I2FS0[idx]; r0=I2FR0[idx*3+:3]; #1;
 er=I2FE0[idx*16+:16]; ef=I2FF0[idx*5+:5];
 if(e0!==er || f0!==ef) begin $display("FAIL int2fp c0 idx=%0d x=%h sg=%b rm=%0d got=%h/%02x exp=%h/%02x",idx,a0,sg0,r0,e0,f0,er,ef); errors=errors+1; end else n=n+1;
end endtask
reg [31:0] a1; reg sg1; reg [2:0] r1; wire [31:0] e1; wire [4:0] f1;
aq_rvv_fp_int2fp #(.SW(32),.EXP_W(8),.FRAC_W(23)) u1(.x(a1),.is_signed(sg1),.rm(r1),.result(e1),.fflags(f1));
task chk1; input integer idx; reg [31:0] er; reg [4:0] ef;
begin a1=I2FA1[idx*32+:32]; sg1=I2FS1[idx]; r1=I2FR1[idx*3+:3]; #1;
 er=I2FE1[idx*32+:32]; ef=I2FF1[idx*5+:5];
 if(e1!==er || f1!==ef) begin $display("FAIL int2fp c1 idx=%0d x=%h sg=%b rm=%0d got=%h/%02x exp=%h/%02x",idx,a1,sg1,r1,e1,f1,er,ef); errors=errors+1; end else n=n+1;
end endtask
reg [63:0] a2; reg sg2; reg [2:0] r2; wire [63:0] e2; wire [4:0] f2;
aq_rvv_fp_int2fp #(.SW(64),.EXP_W(11),.FRAC_W(52)) u2(.x(a2),.is_signed(sg2),.rm(r2),.result(e2),.fflags(f2));
task chk2; input integer idx; reg [63:0] er; reg [4:0] ef;
begin a2=I2FA2[idx*64+:64]; sg2=I2FS2[idx]; r2=I2FR2[idx*3+:3]; #1;
 er=I2FE2[idx*64+:64]; ef=I2FF2[idx*5+:5];
 if(e2!==er || f2!==ef) begin $display("FAIL int2fp c2 idx=%0d x=%h sg=%b rm=%0d got=%h/%02x exp=%h/%02x",idx,a2,sg2,r2,e2,f2,er,ef); errors=errors+1; end else n=n+1;
end endtask
reg [15:0] a3; reg sg3; reg [2:0] r3; wire [31:0] e3; wire [4:0] f3;
aq_rvv_fp_int2fp #(.SW(16),.EXP_W(8),.FRAC_W(23)) u3(.x(a3),.is_signed(sg3),.rm(r3),.result(e3),.fflags(f3));
task chk3; input integer idx; reg [31:0] er; reg [4:0] ef;
begin a3=I2FA3[idx*16+:16]; sg3=I2FS3[idx]; r3=I2FR3[idx*3+:3]; #1;
 er=I2FE3[idx*32+:32]; ef=I2FF3[idx*5+:5];
 if(e3!==er || f3!==ef) begin $display("FAIL int2fp c3 idx=%0d x=%h sg=%b rm=%0d got=%h/%02x exp=%h/%02x",idx,a3,sg3,r3,e3,f3,er,ef); errors=errors+1; end else n=n+1;
end endtask
reg [31:0] a4; reg sg4; reg [2:0] r4; wire [63:0] e4; wire [4:0] f4;
aq_rvv_fp_int2fp #(.SW(32),.EXP_W(11),.FRAC_W(52)) u4(.x(a4),.is_signed(sg4),.rm(r4),.result(e4),.fflags(f4));
task chk4; input integer idx; reg [63:0] er; reg [4:0] ef;
begin a4=I2FA4[idx*32+:32]; sg4=I2FS4[idx]; r4=I2FR4[idx*3+:3]; #1;
 er=I2FE4[idx*64+:64]; ef=I2FF4[idx*5+:5];
 if(e4!==er || f4!==ef) begin $display("FAIL int2fp c4 idx=%0d x=%h sg=%b rm=%0d got=%h/%02x exp=%h/%02x",idx,a4,sg4,r4,e4,f4,er,ef); errors=errors+1; end else n=n+1;
end endtask
reg [31:0] a5; reg sg5; reg [2:0] r5; wire [15:0] e5; wire [4:0] f5;
aq_rvv_fp_int2fp #(.SW(32),.EXP_W(5),.FRAC_W(10)) u5(.x(a5),.is_signed(sg5),.rm(r5),.result(e5),.fflags(f5));
task chk5; input integer idx; reg [15:0] er; reg [4:0] ef;
begin a5=I2FA5[idx*32+:32]; sg5=I2FS5[idx]; r5=I2FR5[idx*3+:3]; #1;
 er=I2FE5[idx*16+:16]; ef=I2FF5[idx*5+:5];
 if(e5!==er || f5!==ef) begin $display("FAIL int2fp c5 idx=%0d x=%h sg=%b rm=%0d got=%h/%02x exp=%h/%02x",idx,a5,sg5,r5,e5,f5,er,ef); errors=errors+1; end else n=n+1;
end endtask
reg [63:0] a6; reg sg6; reg [2:0] r6; wire [31:0] e6; wire [4:0] f6;
aq_rvv_fp_int2fp #(.SW(64),.EXP_W(8),.FRAC_W(23)) u6(.x(a6),.is_signed(sg6),.rm(r6),.result(e6),.fflags(f6));
task chk6; input integer idx; reg [31:0] er; reg [4:0] ef;
begin a6=I2FA6[idx*64+:64]; sg6=I2FS6[idx]; r6=I2FR6[idx*3+:3]; #1;
 er=I2FE6[idx*32+:32]; ef=I2FF6[idx*5+:5];
 if(e6!==er || f6!==ef) begin $display("FAIL int2fp c6 idx=%0d x=%h sg=%b rm=%0d got=%h/%02x exp=%h/%02x",idx,a6,sg6,r6,e6,f6,er,ef); errors=errors+1; end else n=n+1;
end endtask
initial begin errors=0;n=0;
a0=0;sg0=0;r0=0;
a1=0;sg1=0;r1=0;
a2=0;sg2=0;r2=0;
a3=0;sg3=0;r3=0;
a4=0;sg4=0;r4=0;
a5=0;sg5=0;r5=0;
a6=0;sg6=0;r6=0;
for(i=0;i<210;i=i+1) chk0(i);
for(i=0;i<220;i=i+1) chk1(i);
for(i=0;i<220;i=i+1) chk2(i);
for(i=0;i<210;i=i+1) chk3(i);
for(i=0;i<220;i=i+1) chk4(i);
for(i=0;i<220;i=i+1) chk5(i);
for(i=0;i<220;i=i+1) chk6(i);
if(errors==0) $display("PASS: FP int2fp (%0d checks)",n); else $display("FAIL: FP int2fp (%0d errors / %0d checks)",errors,n);
$finish; end
endmodule
