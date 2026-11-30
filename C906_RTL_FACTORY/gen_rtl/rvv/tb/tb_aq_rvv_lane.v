`timescale 1ns/1ps
`include "aq_rvv_cfig.h"

module tb_aq_rvv_lane;
reg [2:0] sew; reg [4:0] op;
reg [63:0] a,b,c,slide; reg [7:0] mask;
reg [7:0] s0v,s1v,s2v,ben; reg [1:0] vxrm; reg rnd;
wire [63:0] r; wire [7:0] cm,cy,ov,sv; wire sat;
integer errors;

aq_rvv_lane dut(
 .sew(sew),.op(op),.src0(a),.src1(b),.src2(c),.slide_src(slide),.mask(mask),
 .src0_vld(s0v),.src1_vld(s1v),.src2_vld(s2v),.byte_en(ben),
 .vxrm(vxrm),.round_en(rnd),.result(r),.cmp_mask(cm),.carry(cy),.ovf(ov),
 .sat_v(sv),.sat(sat));

task check; input [255:0] nm; input [63:0] er; input [7:0] ec;
  begin #1;
    if (r!==er || cm!==ec) begin
      $display("FAIL %0s r=%h/%h cm=%h/%h cy=%h ov=%h",nm,r,er,cm,ec,cy,ov);
      errors=errors+1;
    end
  end
endtask

initial begin
  errors=0; sew=0; op=0; a=0;b=0;c=0;slide=0;mask=0;
  s0v=8'hff;s1v=8'hff;s2v=8'hff;ben=8'hff;vxrm=0;rnd=0;

  // e8 add: every byte carries, no cross-byte result
  sew=0; op=`RVV_ALU_ADD;
  a=64'hFFFF_FFFF_FFFF_FFFF; b=64'h0101_0101_0101_0101; c=0;
  check("e8 add carry",64'h0,8'h0);
  if (cy!==8'hff || ov!==8'h00) begin
    $display("FAIL e8 flags cy=%h ov=%h",cy,ov); errors=errors+1;
  end

  // e8 signed overflow: 0x7f + 1
  a=64'h7f7f_7f7f_7f7f_7f7f; b=64'h0101_0101_0101_0101;
  check("e8 ovf",64'h8080_8080_8080_8080,8'h0);
  if (ov!==8'hff) begin $display("FAIL e8 ovf rot %h",ov); errors=errors+1; end

  // e16 subtract borrow isolation
  sew=1; op=`RVV_ALU_SUB;
  a=64'h0000_0000_0000_0000; b=64'h0001_0001_0001_0001;
  check("e16 sub borrow",64'hffff_ffff_ffff_ffff,8'h0);

  // signed min/max use the subtractor comparison
  sew=2; op=`RVV_ALU_MIN;
  a=64'h8000_0000_7fff_ffff; b=64'h7fff_ffff_8000_0000;
  check("e32 min",64'h8000_0000_8000_0000,8'h0);
  op=`RVV_ALU_MAX;
  check("e32 max",64'h7fff_ffff_7fff_ffff,8'h0);

  sew=0; op=`RVV_ALU_MIN;
  a=64'h8080_8080_8080_8080; b=64'h0101_0101_0101_0101;
  check("e8 min",64'h8080_8080_8080_8080,8'h0);

  // e8 rounding: 7 >> 2, rnu -> 2, rdn -> 1, rne -> 2
  sew=0; op=`RVV_ALU_SRL; rnd=1; vxrm=0;
  a=64'h0000_0000_0000_0007; b=64'h0000_0000_0000_0002;
  c=0; check("e8 round rnu",64'h0000_0000_0000_0002,8'h0);
  vxrm=2;
  check("e8 round rdn",64'h0000_0000_0000_0001,8'h0);
  vxrm=1;
  check("e8 round rne",64'h0000_0000_0000_0002,8'h0);

  // Element-boundary and round-to-odd cases.  These are exactly the
  // inputs the old pre-shift half-bias scheme got wrong: the bias was
  // added inside the element width, so the carry out of the element was
  // dropped (255>>1 RNU -> 0 instead of 128, 127>>1 SRA RNU -> -64
  // instead of 64), and ROD cannot be expressed as a fixed pre-add.
  sew=0; op=`RVV_ALU_SRL; rnd=1;
  a=64'h0000_0000_0000_00ff; b=64'h0000_0000_0000_0001;
  vxrm=0; check("e8 255>>1 rnu",64'h0000_0000_0000_0080,8'h0);
  vxrm=2; check("e8 255>>1 rdn",64'h0000_0000_0000_007f,8'h0);
  vxrm=3; check("e8 255>>1 rod",64'h0000_0000_0000_007f,8'h0);
  a=64'h0000_0000_0000_0080; vxrm=3;
  check("e8 128>>1 rod",64'h0000_0000_0000_0040,8'h0);
  a=64'h0000_0000_0000_0081;
  check("e8 129>>1 rod",64'h0000_0000_0000_0041,8'h0);
  a=64'h0000_0000_0000_0005; b=64'h0000_0000_0000_0001;
  check("e8 5>>1 rod",64'h0000_0000_0000_0003,8'h0);
  a=64'h0000_0000_0000_0007; b=64'h0000_0000_0000_0002;
  check("e8 7>>2 rod",64'h0000_0000_0000_0001,8'h0);
  vxrm=1; a=64'h0000_0000_0000_0006;
  check("e8 6>>2 rne",64'h0000_0000_0000_0002,8'h0);
  a=64'h0000_0000_0000_0004;
  check("e8 4>>2 rne",64'h0000_0000_0000_0001,8'h0);
  // arithmetic right shift keeps the sign and still rounds the magnitude
  op=`RVV_ALU_SRA; a=64'h0000_0000_0000_007f; b=64'h0000_0000_0000_0001;
  vxrm=0; check("e8 127>>1 sra rnu",64'h0000_0000_0000_0040,8'h0);
  a=64'h0000_0000_0000_0080;
  check("e8 -128>>1 sra rnu",64'h0000_0000_0000_00c0,8'h0);
  // e16 boundary
  sew=1; op=`RVV_ALU_SRL; a=64'h0000_0000_0000_ffff; b=64'h0000_0000_0000_0001;
  vxrm=0; check("e16 65535>>1 rnu",64'h0000_0000_0000_8000,8'h0);
  rnd=0;

  // source valid/byte enable: inactive bytes preserve src2
  sew=0; op=`RVV_ALU_ADD;
  a=64'h0101_0101_0101_0101; b=64'h0101_0101_0101_0101;
  c=64'hAAAA_AAAA_AAAA_AAAA; ben=8'h01;
  check("byte enable",64'hAAAA_AAAA_AAAA_AA02,8'h0);
  ben=8'hff; s1v=8'hfe;
  check("source valid",64'h0202_0202_0202_02aa,8'h0);
  s1v=8'hff;

  if (errors==0) $display("PASS: aq_rvv_lane R1 adder/flags/round/valid/byte-enable");
  else $display("FAIL: aq_rvv_lane %0d errors",errors);
  $finish;
end
endmodule
