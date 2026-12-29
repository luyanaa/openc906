`timescale 1ns/1ps
`include "aq_rvv_cfig.h"

module tb_aq_rvv_lane;
reg [2:0] sew; reg [6:0] op;
reg [63:0] a,b,c,slide; reg [7:0] mask,cin;
reg [7:0] s0v,s1v,s2v,ben; reg [1:0] vxrm; reg rnd;
wire [63:0] r; wire [7:0] cm,cy,ov,sv; wire sat;
integer errors;

aq_rvv_lane dut(
 .sew(sew),.op(op),.src0(a),.src1(b),.src2(c),.slide_src(slide),.carry_in(cin),.mask(mask),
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
  errors=0; sew=0; op=0; a=0;b=0;c=0;slide=0;mask=0;cin=0;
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

  //------------------------------------------------------------------
  // the six mask compares
  //
  // Two primitives: the element sum is zero exactly when the operands are
  // equal, and the signed/unsigned less-than the SLT/SLTU cases already use.
  // Each case below is chosen so that a plausible wrong implementation fails
  // it -- signed vs unsigned swapped, less-or-equal written as less-than,
  // greater-than as another less-than, or equality taken from the whole 64-bit
  // sum instead of the element.
  //------------------------------------------------------------------
  // e8 equality, all bytes equal
  sew=0; op=`RVV_ALU_SEQ;
  a=64'h0102_0304_0506_0708; b=64'h0102_0304_0506_0708;
  check("e8 seq equal",64'h0,8'hff);
  op=`RVV_ALU_SNE;
  check("e8 sne equal",64'h0,8'h00);
  // one byte differs: equality must be per element, not over the sum.  Element
  // 0 is the least significant byte, so the differing byte is mask bit 0.
  b=64'h0102_0304_0506_0709;
  check("e8 sne one byte",64'h0,8'h01);
  op=`RVV_ALU_SEQ;
  check("e8 seq one byte",64'h0,8'hfe);
  // ... and a difference in the most significant byte is mask bit 7
  b=64'h0102_0304_0506_0708; a=64'h0002_0304_0506_0708;
  check("e8 seq top byte",64'h0,8'h7f);

  // signed vs unsigned: 0x80 is 128 unsigned and -128 signed, 0x01 is 1
  a=64'h8080_8080_8080_8080; b=64'h0101_0101_0101_0101;
  op=`RVV_ALU_SLE;
  check("e8 sle -128<=1",64'h0,8'hff);
  op=`RVV_ALU_SLEU;
  check("e8 sleu 128<=1",64'h0,8'h00);
  op=`RVV_ALU_SGT;
  check("e8 sgt 1>-128 is false",64'h0,8'h00);
  op=`RVV_ALU_SGT;
  check("e8 sgt -128>1 is false",64'h0,8'h00);
  a=64'h0101_0101_0101_0101; b=64'h8080_8080_8080_8080;
  op=`RVV_ALU_SGT;
  check("e8 sgt 1>-128",64'h0,8'hff);
  op=`RVV_ALU_SGTU;
  check("e8 sgtu 1>128",64'h0,8'h00);

  // less-or-equal must include equality, greater-than must exclude it
  a=64'h0505_0505_0505_0505; b=64'h0505_0505_0505_0505;
  op=`RVV_ALU_SLE;
  check("e8 sle equal",64'h0,8'hff);
  op=`RVV_ALU_SLEU;
  check("e8 sleu equal",64'h0,8'hff);
  op=`RVV_ALU_SGT;
  check("e8 sgt equal",64'h0,8'h00);

  // e16 with negative operands: four elements, all true
  sew=1; op=`RVV_ALU_SLE;
  a=64'hffff_ffff_ffff_ffff; b=64'h0000_0000_0000_0000;
  check("e16 sle -1<=0",64'h0,8'h0f);

  // e32: element 0 equal and element 1 less, so the two bits differ
  sew=2; op=`RVV_ALU_SEQ;
  a=64'h0000_0001_0000_0002; b=64'h0000_0001_0000_0003;
  check("e32 seq mixed",64'h0,8'h02);
  op=`RVV_ALU_SNE;
  check("e32 sne mixed",64'h0,8'h01);
  op=`RVV_ALU_SLEU;
  a=64'h0000_0005_0000_0005; b=64'h0000_0006_0000_0004;
  check("e32 sleu mixed",64'h0,8'h02);

  // e64 boundaries: signed minimum against zero, then unsigned maximum
  sew=3; op=`RVV_ALU_SLE;
  a=64'h8000_0000_0000_0000; b=64'h0000_0000_0000_0000;
  check("e64 sle min<=0",64'h0,8'h01);
  op=`RVV_ALU_SLEU;
  a=64'hffff_ffff_ffff_ffff; b=64'h0000_0000_0000_0001;
  check("e64 sleu max<=1",64'h0,8'h00);
  op=`RVV_ALU_SGTU;
  a=64'hffff_ffff_ffff_ffff; b=64'h0000_0000_0000_0001;
  check("e64 sgtu max>1",64'h0,8'h01);
  op=`RVV_ALU_SEQ;
  a=64'hdead_beef_0000_0000; b=64'hdead_beef_0000_0000;
  check("e64 seq",64'h0,8'h01);

  //------------------------------------------------------------------
  // fixed-point saturating add/sub
  //
  // The clamp reuses the adder's element carry (unsigned) and sign test
  // (signed), so each case is chosen to fail if the wrong one is used, if the
  // clamp direction follows the *result* instead of the first operand, or if
  // the saturating flag is raised on an operation that stayed in range.
  //------------------------------------------------------------------
  sew=0; op=`RVV_ALU_SADDU;
  a=64'hf0f0_f0f0_f0f0_f0f0; b=64'h2020_2020_2020_2020;
  check("e8 saddu carries",64'hffff_ffff_ffff_ffff,8'h0);
  if (sv!==8'hff || sat!==1'b1) begin $display("FAIL e8 saddu sat_v=%h sat=%b",sv,sat); errors=errors+1; end
  a=64'h0101_0101_0101_0101; b=64'h0101_0101_0101_0101;
  check("e8 saddu in range",64'h0202_0202_0202_0202,8'h0);
  if (sv!==8'h00 || sat!==1'b0) begin $display("FAIL e8 saddu clean sat_v=%h",sv); errors=errors+1; end

  op=`RVV_ALU_SADD;
  a=64'h7f7f_7f7f_7f7f_7f7f; b=64'h0101_0101_0101_0101;
  check("e8 sadd positive overflow clamps to max",64'h7f7f_7f7f_7f7f_7f7f,8'h0);
  if (sv!==8'hff || sat!==1'b1) begin $display("FAIL e8 sadd max sat_v=%h",sv); errors=errors+1; end
  a=64'h8080_8080_8080_8080; b=64'hffff_ffff_ffff_ffff;
  check("e8 sadd negative overflow clamps to min",64'h8080_8080_8080_8080,8'h0);
  a=64'h1010_1010_1010_1010; b=64'h2020_2020_2020_2020;
  check("e8 sadd in range",64'h3030_3030_3030_3030,8'h0);
  if (sv!==8'h00 || sat!==1'b0) begin $display("FAIL e8 sadd clean sat_v=%h",sv); errors=errors+1; end

  op=`RVV_ALU_SSUBU;
  a=64'h0101_0101_0101_0101; b=64'h0202_0202_0202_0202;
  check("e8 ssubu borrow clamps to zero",64'h0,8'h0);
  if (sv!==8'hff || sat!==1'b1) begin $display("FAIL e8 ssubu sat_v=%h",sv); errors=errors+1; end
  a=64'h2020_2020_2020_2020; b=64'h1010_1010_1010_1010;
  check("e8 ssubu in range",64'h1010_1010_1010_1010,8'h0);

  op=`RVV_ALU_SSUB;
  a=64'h8080_8080_8080_8080; b=64'h0101_0101_0101_0101;
  check("e8 ssub negative overflow clamps to min",64'h8080_8080_8080_8080,8'h0);
  if (sv!==8'hff || sat!==1'b1) begin $display("FAIL e8 ssub sat_v=%h",sv); errors=errors+1; end
  a=64'h7f7f_7f7f_7f7f_7f7f; b=64'hffff_ffff_ffff_ffff;
  check("e8 ssub positive overflow clamps to max",64'h7f7f_7f7f_7f7f_7f7f,8'h0);
  a=64'h1010_1010_1010_1010; b=64'h0505_0505_0505_0505;
  check("e8 ssub in range",64'h0b0b_0b0b_0b0b_0b0b,8'h0);
  if (sv!==8'h00 || sat!==1'b0) begin $display("FAIL e8 ssub clean sat_v=%h",sv); errors=errors+1; end

  // e16 and e32 boundaries, so a SEW-partition mistake shows up
  sew=1; op=`RVV_ALU_SADD;
  a=64'h7fff_7fff_7fff_7fff; b=64'h0001_0001_0001_0001;
  check("e16 sadd max",64'h7fff_7fff_7fff_7fff,8'h0);
  sew=2; op=`RVV_ALU_SADD;
  a=64'h8000_0000_8000_0000; b=64'hffff_ffff_ffff_ffff;
  check("e32 sadd min",64'h8000_0000_8000_0000,8'h0);

  // e64: the clamp value is the whole register
  sew=3; op=`RVV_ALU_SADDU;
  a=64'hffff_ffff_ffff_ffff; b=64'h0000_0000_0000_0001;
  check("e64 saddu saturates",64'hffff_ffff_ffff_ffff,8'h0);
  if (sat!==1'b1) begin $display("FAIL e64 saddu sat"); errors=errors+1; end
  op=`RVV_ALU_SADD;
  a=64'h8000_0000_0000_0000; b=64'hffff_ffff_ffff_ffff;
  check("e64 sadd min",64'h8000_0000_0000_0000,8'h0);
  op=`RVV_ALU_SSUBU;
  a=64'h0000_0000_0000_0000; b=64'h0000_0000_0000_0001;
  check("e64 ssubu zero",64'h0,8'h0);
  if (sv!==8'h01 || sat!==1'b1) begin $display("FAIL e64 ssubu sat_v=%h sat=%b",sv,sat); errors=errors+1; end

  //--------------------------------------------------------------------
  // Fixed-point scaling shifts and averaging
  //
  // Every expectation here is a value spike produced for the same vtype,
  // operands and vxrm, not a value derived from the RTL: the four rounding
  // modes of vssrl on 0x83, the wrap on vssra of 0xff, and the sign of the
  // exact (SEW+1)-bit difference for vasub.
  //
  //   vssrl 0x83 >>1   RNU 0x42   RDN 0x41   RNE 0x42   ROD 0x41
  //   vssrl 0x81 >>1   RNE 0x40
  //   vssra 0xff >>1   RNU 0x00 and vxsat
  //   vaaddu 0x01+0x00 RNU 0x01   RDN 0x00
  //   vasubu 0x01-0x02 RNU 0x00
  //   vasub  0x7f-0xff RNU 0x40
  //   vasub  0x80-0x01 RNU 0xc0   RDN 0xbf
  //   e16 vaaddu 0xffff+0xffff RNU 0xffff, vssrl 0x8001>>1 RNE 0x4000
  //   e32 vasub 0x8000_0000-1 RNU 0xc000_0000
  //--------------------------------------------------------------------
  rnd=0;  // the scaling shifts round because of their opcode, not this bit
  sew=0; vxrm=0;
  op=`RVV_ALU_SSRL;
  a=64'h8383_8383_8383_8383; b=64'h0101_0101_0101_0101;
  check("e8 vssrl 0x83 rnu",64'h4242_4242_4242_4242,8'h0);
  if (sat!==1'b0) begin $display("FAIL vssrl raised vxsat"); errors=errors+1; end
  vxrm=2; check("e8 vssrl 0x83 rdn",64'h4141_4141_4141_4141,8'h0);
  vxrm=1; check("e8 vssrl 0x83 rne",64'h4242_4242_4242_4242,8'h0);
  vxrm=3; check("e8 vssrl 0x83 rod",64'h4141_4141_4141_4141,8'h0);
  vxrm=1;
  a=64'h8181_8181_8181_8181;
  check("e8 vssrl 0x81 rne",64'h4040_4040_4040_4040,8'h0);
  vxrm=0; op=`RVV_ALU_SSRA;
  a=64'hffff_ffff_ffff_ffff; b=64'h0101_0101_0101_0101;
  check("e8 vssra 0xff rnu wraps",64'h0000_0000_0000_0000,8'h0);
  // ... and it is a wrap, not a saturation: spike leaves vxsat alone here
  // (measured with vxsat cleared first; the vsaddu control on the same operands
  // sets it).  vxsat means "the result had to be clamped to fit its format".
  if (sv!==8'h00 || sat!==1'b0) begin
    $display("FAIL e8 vssra wrap must not saturate sv=%h sat=%b",sv,sat);
    errors=errors+1; end

  op=`RVV_ALU_VAADDU; vxrm=0;
  a=64'h0101_0101_0101_0101; b=64'h0000_0000_0000_0000;
  check("e8 vaaddu 1+0 rnu",64'h0101_0101_0101_0101,8'h0);
  vxrm=2; check("e8 vaaddu 1+0 rdn",64'h0000_0000_0000_0000,8'h0);
  vxrm=0;
  a=64'hffff_ffff_ffff_ffff; b=64'hffff_ffff_ffff_ffff;
  check("e8 vaaddu max rnu",64'hffff_ffff_ffff_ffff,8'h0);
  if (sat!==1'b0) begin $display("FAIL vaaddu raised vxsat"); errors=errors+1; end
  op=`RVV_ALU_VAADD;
  a=64'h7f7f_7f7f_7f7f_7f7f; b=64'h7f7f_7f7f_7f7f_7f7f;
  check("e8 vaadd 7f rnu",64'h7f7f_7f7f_7f7f_7f7f,8'h0);
  op=`RVV_ALU_VASUBU;
  a=64'h0101_0101_0101_0101; b=64'h0202_0202_0202_0202;
  check("e8 vasubu borrow rnu",64'h0000_0000_0000_0000,8'h0);
  op=`RVV_ALU_VASUB;
  a=64'h7f7f_7f7f_7f7f_7f7f; b=64'hffff_ffff_ffff_ffff;
  check("e8 vasub 7f-ff rnu",64'h4040_4040_4040_4040,8'h0);
  vxrm=0;
  a=64'h8080_8080_8080_8080; b=64'h0101_0101_0101_0101;
  check("e8 vasub 80-1 rnu",64'hc0c0_c0c0_c0c0_c0c0,8'h0);
  vxrm=2; check("e8 vasub 80-1 rdn",64'hbfbf_bfbf_bfbf_bfbf,8'h0);

  ben=8'h0f;
  // only committed elements may saturate: bytes 4..7 are disabled, so their
  // 0xff + 1 must not raise the flag even though elements 0..3 do not saturate
  sew=0; vxrm=0; op=`RVV_ALU_SADDU; c=0;
  a=64'hffff_ffff_0101_0101; b=64'h0101_0101_0101_0101;
  check("e8 saddu partly disabled",64'h0000_0000_0202_0202,8'h0);
  if (sat!==1'b0) begin
    $display("FAIL disabled elements raised vxsat"); errors=errors+1; end
  ben=8'hff;
  check("e8 saddu all enabled saturates",64'hffff_ffff_0202_0202,8'h0);
  if (sat!==1'b1) begin
    $display("FAIL enabled saturating elements did not raise vxsat"); errors=errors+1; end

  // e16: the same arithmetic one element wider
  sew=1; vxrm=0;
  op=`RVV_ALU_VAADDU;
  a=64'hffff_ffff_ffff_ffff; b=64'hffff_ffff_ffff_ffff;
  check("e16 vaaddu max rnu",64'hffff_ffff_ffff_ffff,8'h0);
  op=`RVV_ALU_SSRL; vxrm=1;
  a=64'h8001_8001_8001_8001; b=64'h0001_0001_0001_0001;
  check("e16 vssrl 0x8001 rne",64'h4000_4000_4000_4000,8'h0);

  // e32: the exact difference needs SEW+1 bits, and the sign has to come from
  // the compare test rather than from the sum's own sign bit
  sew=2; vxrm=0;
  op=`RVV_ALU_VASUB;
  a=64'h8000_0000_8000_0000; b=64'h0000_0001_0000_0001;
  check("e32 vasub min-1 rnu",64'hc000_0000_c000_0000,8'h0);
  sew=0; vxrm=0; rnd=0;

  //------------------------------------------------------------------
  // A3 lane ops: widen add, vwsll, vsmul, narrow shift/clip
  //------------------------------------------------------------------
  ben=8'hff; s0v=8'hff; s1v=8'hff; s2v=8'hff; rnd=0;
  sew=1; op=`RVV_ALU_WADD;
  a=64'hffff00020001ff80; b=64'h0001ff80ffff0001; c=0; vxrm=0;
  check("a3 lane wadd e16",64'h0000ff820000ff81,8'h0);
  op=`RVV_ALU_VWSLL;
  a=64'h000100ff007f0080; b=64'h00000008000f0003;
  check("a3 lane vwsll e16",64'h0001ff0080000400,8'h0);
  sew=0; op=`RVV_ALU_VSMUL;
  a=64'h80fe01ff00000100; b=64'hc00000fff0103f40; c=0; vxrm=0;
  check("a3 lane vsmul rnu",64'h81020000e0207e7f,8'h0);
  if (sv[7:0] !== 8'h01 || sat !== 1'b1) begin
    $display("FAIL a3 lane vsmul satv=%h sat=%b", sv, sat); errors=errors+1;
  end
  vxrm=3;
  check("a3 lane vsmul rod",64'h810101ffe0207f7f,8'h0);
  // narrow: one wide e16 source beat and the aligned shift word
  sew=1; op=`RVV_ALU_VNSRA;
  a=64'hff8000ffabcd1234; b=64'h0004000400040004; vxrm=0;
  check("a3 lane vnsra wide",64'hfff8000ffabc0123,8'h0);
  op=`RVV_ALU_VNCLIPU;
  check("a3 lane vnclipu wide",64'h00ff001000ff00ff,8'h0);
  if (sv[7:0] !== 8'h0b || sat !== 1'b1) begin
    $display("FAIL a3 lane vnclipu satv=%h sat=%b", sv, sat); errors=errors+1;
  end
  op=`RVV_ALU_VNCLIP;
  check("a3 lane vnclip wide",64'h00f800100080007f,8'h0);
  if (sv[7:0] !== 8'h03 || sat !== 1'b1) begin
    $display("FAIL a3 lane vnclip satv=%h sat=%b", sv, sat); errors=errors+1;
  end
  sew=0; vxrm=0;

  //------------------------------------------------------------------
  // Integer mask-logical and merge / move lane semantics
  //------------------------------------------------------------------
  // mask logical: full 64-bit truth tables, independent of SEW
  ben=8'hff; s0v=8'hff; s1v=8'hff; s2v=8'hff; rnd=0;
  a=64'hF0F0F0F0_0F0F0F0F; b=64'hFF00FF00_00FF00FF; c=0;
  sew=2;
  op=`RVV_ALU_VMAND;  check("masklog vmand",  64'hF000F000_000F000F, 8'h0);
  op=`RVV_ALU_VMNAND; check("masklog vmnand", 64'h0FFF0FFF_FFF0FFF0, 8'h0);
  op=`RVV_ALU_VMANDN; check("masklog vmandn", 64'h00F000F0_0F000F00, 8'h0);
  op=`RVV_ALU_VMXOR;  check("masklog vmxor",  64'h0FF00FF0_0FF00FF0, 8'h0);
  op=`RVV_ALU_VMOR;   check("masklog vmor",   64'hFFF0FFF0_0FFF0FFF, 8'h0);
  op=`RVV_ALU_VMNOR;  check("masklog vmnor",  64'h000F000F_F000F000, 8'h0);
  op=`RVV_ALU_VMORN;  check("masklog vmorn",  64'hF0FFF0FF_FF0FFF0F, 8'h0);
  op=`RVV_ALU_VMXNOR; check("masklog vmxnor", 64'hF00FF00F_F00FF00F, 8'h0);
  // same result at SEW=8 and SEW=64: SEW is ignored by mask logical
  sew=0; op=`RVV_ALU_VMAND;
  check("masklog vmand e8", 64'hF000F000_000F000F, 8'h0);
  sew=3; op=`RVV_ALU_VMOR;
  check("masklog vmor e64", 64'hFFF0FFF0_0FFF0FFF, 8'h0);

  // merge per element width; mask selects src1 (b) vs src2 (c)
  sew=1; op=`RVV_ALU_MERGE; mask=8'h05;
  b=64'h1111_2222_3333_4444; c=64'hAAAA_BBBB_CCCC_DDDD;
  check("merge e16", 64'hAAAA_2222_CCCC_4444, 8'h0);
  sew=2; mask=8'h02;
  b=64'h33333333_44444444; c=64'hBBBBBBBB_AAAAAAAA;
  check("merge e32", 64'h33333333_AAAAAAAA, 8'h0);
  sew=3; mask=8'h01;
  b=64'h12345678_9ABCDEF0; c=64'h0FEDCBA9_87654321;
  check("merge e64 mask1", 64'h12345678_9ABCDEF0, 8'h0);
  mask=8'h00;
  check("merge e64 mask0", 64'h0FEDCBA9_87654321, 8'h0);

  //------------------------------------------------------------------
  // Carry-in add/subtract and mask-result carry
  //------------------------------------------------------------------
  sew=0; b=64'h0101_0101_0101_0101; a=64'hffff_ffff_ffff_ffff;
  c=0; cin=8'h0f; op=`RVV_ALU_VADC;
  check("adc e8 carry-in",64'h0000_0000_0101_0101,8'h00);
  cin=8'h05; a=64'hffff_ffff_ffff_ffff; b=64'h0000_0000_0000_0000;
  op=`RVV_ALU_VMADC;
  check("vmadc e8 carry mask",64'h0,8'h05);
  a=64'h0000_0000_0000_0000; b=64'h0101_0101_0101_0101;
  op=`RVV_ALU_VMSBC;
  check("vmsbc e8 borrow mask",64'h0,8'hff);
  cin=8'h05; op=`RVV_ALU_VSBC;
  a=64'h0505_0505_0505_0505; b=64'h0202_0202_0202_0202;
  check("sbc e8 borrow-in",64'h0303_0303_0302_0302,8'h00);
  sew=2; op=`RVV_ALU_VADC; cin=8'h03;
  a=64'hffffffff_00000000; b=64'h00000000_00000001;
  check("adc e32 seeds",64'h00000000_00000002,8'h00);
  sew=0; op=`RVV_ALU_ADD; cin=0;

  //------------------------------------------------------------------
  // Zvbb lane primitives
  //------------------------------------------------------------------
  ben=8'hff; s0v=8'hff; s1v=8'hff; s2v=8'hff; c=0; vxrm=0;
  sew=0; op=`RVV_ALU_ANDN;
  a=64'hF0F0_0F0F_AAAA_5555; b=64'h0FF0_FF00_FFFF_00FF;
  check("vandn e8",64'hF000_000F_0000_5500,8'h0);
  sew=2; op=`RVV_ALU_ANDN;
  check("vandn e32",64'hF000_000F_0000_5500,8'h0);
  sew=0; op=`RVV_ALU_VBREV8;
  a=64'h0102_0304_0506_0708;
  check("vbrev8 e8",64'h8040_C020_A060_E010,8'h0);
  sew=1; op=`RVV_ALU_VREV8;
  a=64'h1122_3344_5566_7788;
  check("vrev8 e16",64'h2211_4433_6655_8877,8'h0);
  sew=2; op=`RVV_ALU_VBREV;
  a=64'h0000_0001_8000_0000;
  check("vbrev e32",64'h8000_0000_0000_0001,8'h0);
  sew=0; op=`RVV_ALU_VCLZ;
  a=64'h0001_8001_7F80_FFFF;
  check("vclz e8",64'h0807_0007_0100_0000,8'h0);
  op=`RVV_ALU_VCTZ;
  a=64'h0010_8000_7F80_FFFF;
  check("vctz e8",64'h0804_0708_0007_0000,8'h0);
  op=`RVV_ALU_VCPOPV;
  a=64'hFF0F_AAAA_0001_8000;
  check("vcpop e8",64'h0804_0404_0001_0100,8'h0);
  sew=1; op=`RVV_ALU_VCLZ;
  a=64'h0000_8000_0100_FFFF;
  check("vclz e16",64'h0010_0000_0007_0000,8'h0);
  sew=0; op=`RVV_ALU_VCPOPV; a=0;
  check("vcpop e8 zero",64'h0,8'h0);

  // move envelope: inactive bytes keep the architectural merge value (src2)
  sew=0; op=`RVV_ALU_MV; ben=8'h0f;
  b=64'h11223344_55667788; c=64'h99AABBCC_DDEEFF00;
  check("move byte enable", 64'h99AABBCC_55667788, 8'h0);
  ben=8'hff; s1v=8'h0f;
  check("move src1 valid low", 64'h99AABBCC_55667788, 8'h0);
  ben=8'hff; s0v=8'hff; s1v=8'hff; s2v=8'hff; mask=0; sew=0;

  if (errors==0) $display("PASS: aq_rvv_lane R1 adder/flags/round/valid/byte-enable");
  else $display("FAIL: aq_rvv_lane %0d errors",errors);
  $finish;
end
endmodule
