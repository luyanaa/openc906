`timescale 1ns/1ps
module tb_aq_rvv_p2g_top;
localparam VLEN=128, NBEATS=2, ROW_W=6;
reg clk,cpurst_b,flush,inst_valid;
reg [31:0] inst; reg [63:0] pc; reg [63:0] rs1_data; reg rs1_is_x0; reg [4:0] uimm; reg use_cp0_state, cp0_vill; reg [2:0] cp0_vsew,cp0_vlmul; reg [6:0] cp0_vstart; reg [7:0] cp0_vl;
reg [2:0] cp0_frm; reg [1:0] cp0_fs;
wire inst_ready,inst_done,inst_exc,busy;
wire [2:0] p2g_frm; wire p2g_rtu_fflag_vld; wire [5:0] p2g_rtu_fflag;
wire [3:0] exc_cause; wire [63:0] exc_tval,exc_pc;
reg [3:0] ext_we,ext_rd_en; reg [23:0] ext_wr_row,ext_rd_row; reg [255:0] ext_wr_data; wire [255:0] ext_rd_data;
reg ext_v0_we; reg [1:0] ext_v0_beat; reg [63:0] ext_v0_data;
integer errors;

aq_rvv_p2g_top #(.VLEN(VLEN),.NBEATS(NBEATS),.ROW_W(ROW_W)) dut(
 .rvv_clk(clk),.cpurst_b(cpurst_b),.flush(flush),.inst_valid(inst_valid),.inst_ready(inst_ready),
 .inst(inst),.pc(pc),.rs1_data(rs1_data),.rs1_is_x0(rs1_is_x0),.uimm(uimm),
 .use_cp0_state(use_cp0_state),.cp0_vill(cp0_vill),.cp0_vsew(cp0_vsew),.cp0_vlmul(cp0_vlmul),.cp0_vstart(cp0_vstart),.cp0_vl(cp0_vl),.cp0_vxrm(2'b0),
 .cp0_frm(cp0_frm),.cp0_fs(cp0_fs),.vector_fp_en(1'b0),
 .inst_done(inst_done),.p2g_frm(p2g_frm),
 .p2g_rtu_fflag_vld(p2g_rtu_fflag_vld),.p2g_rtu_fflag(p2g_rtu_fflag),
 .inst_exc(inst_exc),.exc_cause(exc_cause),.exc_tval(exc_tval),.exc_pc(exc_pc),.busy(busy),
 .mdu_req_valid(), .mdu_req_ready(1'b0), .mdu_req_op(), .mdu_req_sew(),
 .mdu_req_a(), .mdu_req_b(), .mdu_req_c(),
 .mdu_resp_valid(1'b0), .mdu_resp_ready(), .mdu_resp_data(64'b0),
 .vf_req_valid(), .vf_req_ready(1'b0), .vf_req_mode(),
 .vf_req_a(), .vf_req_b(),
 .vf_resp_valid(1'b0), .vf_resp_ready(), .vf_resp_prod(128'b0),
 .ext_we(ext_we),.ext_wr_row(ext_wr_row),.ext_wr_data(ext_wr_data),
 .ext_rd_en(ext_rd_en),.ext_rd_row(ext_rd_row),.ext_rd_data(ext_rd_data),
 .ext_v0_we(ext_v0_we),.ext_v0_beat(ext_v0_beat),.ext_v0_data(ext_v0_data));

function [1:0] fbank; input [4:0] r; input [1:0] bt;
 begin fbank=r[1:0]^r[3:2]^{1'b0,r[4]}^{1'b0,bt[0]}; end endfunction
function [5:0] frow; input [4:0] r; input [1:0] bt;
 begin frow=8+r[4:2]*NBEATS+bt; end endfunction
task ext_write; input [4:0] r; input [1:0] bt; input [63:0] d;
 reg [1:0] bk; reg [5:0] rw;
 begin bk=fbank(r,bt); rw=frow(r,bt); @(negedge clk);
   ext_we=4'b0001<<bk; ext_wr_row={18'b0,rw}<<(bk*ROW_W); ext_wr_data=0; ext_wr_data[bk*64+:64]=d;
   @(posedge clk); #1; ext_we=0; end endtask
task ext_read; input [4:0] r; input [1:0] bt; output [63:0] d;
 reg [1:0] bk; reg [5:0] rw;
 begin bk=fbank(r,bt); rw=frow(r,bt); ext_rd_en=4'b0001<<bk; ext_rd_row={18'b0,rw}<<(bk*ROW_W);
   #1; d=ext_rd_data[bk*64+:64]; ext_rd_en=0; end endtask

function [31:0] vsetvli; input [10:0] vt; input [4:0] rs1; input [4:0] rd;
 begin vsetvli={vt,rs1,3'b111,rd,7'b1010111}; end endfunction
function [31:0] vadd; input v; input [4:0] vs2,vs1,vd;
 begin vadd={6'h00,v,vs2,vs1,3'b000,vd,7'b1010111}; end endfunction
function [31:0] vaddvx; input [4:0] vs2,vs1,vd;
 begin vaddvx={6'h00,1'b1,vs2,vs1,3'b100,vd,7'b1010111}; end endfunction

task send; input [31:0] i; input [63:0] p; input [63:0] r; input x0; input [4:0] ui;
 integer c;
 begin
  @(negedge clk); inst_valid=1; inst=i; pc=p; rs1_data=r; rs1_is_x0=x0; uimm=ui;
  while(!inst_ready) @(negedge clk);
  @(posedge clk); #1; inst_valid=0;
  c=0; while(!inst_done && !inst_exc && c<400) begin @(posedge clk); #1; c=c+1; end
  if(!inst_done && !inst_exc) begin $display("FAIL p2g timeout"); errors=errors+1; end
 end endtask

function [5:0] mdu_funct6;
 input integer o;
 begin
  case(o)
  0:mdu_funct6=6'h25; 1:mdu_funct6=6'h24; 2:mdu_funct6=6'h27; 3:mdu_funct6=6'h26;
  4:mdu_funct6=6'h2d; 5:mdu_funct6=6'h2f; 6:mdu_funct6=6'h29; 7:mdu_funct6=6'h2b;
  8:mdu_funct6=6'h20; 9:mdu_funct6=6'h21; 10:mdu_funct6=6'h22; default:mdu_funct6=6'h23;
  endcase
 end
endfunction
function [63:0] mdu_reference;
 input integer o,s;
 input [63:0] av,bv,cv;
 integer e,w;
 reg [63:0] m,x,y,z,r;
 reg signed [127:0] sx,sy,sp;
 reg [127:0] up;
 begin
  w=8<<s; m=~64'b0>>(64-w); mdu_reference=0;
  for(e=0;e<64/w;e=e+1) begin
   x=(av>>(e*w))&m; y=(bv>>(e*w))&m; z=(cv>>(e*w))&m;
   sx=$signed({1'b0,x}); sy=$signed({1'b0,y});
   if(x[w-1]) sx=sx-(128'd1<<w);
   if(y[w-1]) sy=sy-(128'd1<<w);
   up={64'b0,x}*{64'b0,y}; sp=sx*sy; r=0;
   case(o)
   0:r=up[63:0]; 1:r=up>>w; 2:r=sp>>>w;
   3:begin sp=sx*$signed({1'b0,y}); r=sp>>>w; end
   4:r=z+x*y; 5:r=z-x*y; 6:r=x+y*z; 7:r=x-y*z;
   8:r=y==0?m:x/y;
   9:begin if(y==0) r=m; else r=sx/sy; end
   10:r=y==0?x:x%y;
   11:begin if(y==0) r=x; else r=sx%sy; end
   endcase
   mdu_reference=mdu_reference|((r&m)<<(e*w));
  end
 end
endfunction
task run_mdu;
 input integer o,s,is_scalar,masked,alias_dest;
 integer bt,e,w,base,cnt;
 reg [63:0] av,bv,cv,exp,calc,gotm,maskw;
 reg [31:0] instruction;
 begin
  w=8<<s; cnt=128/w; maskw=64'h5555555555555555;
  use_cp0_state=1; cp0_vill=0; cp0_vsew=s; cp0_vlmul=0;
  cp0_vstart=masked?1:0; cp0_vl=masked?cnt-1:cnt;
  for(bt=0;bt<2;bt=bt+1) begin
   av=bt?64'h7fffffff80000000:64'h80ff7f01fe027fff;
   bv=bt?64'hffffffff00000000:64'hff03000480ff0201;
   ext_write(5'd8,bt,av); ext_write(5'd12,bt,bv);
   ext_write(5'd4,bt,64'h123456789abcdef0);
  end
  @(negedge clk); ext_v0_we=1; ext_v0_beat=0; ext_v0_data=maskw;
  @(posedge clk); #1; ext_v0_we=0;
  instruction={mdu_funct6(o),!masked[0],alias_dest==1?5'd4:5'd8,
               alias_dest==2?5'd4:5'd12,is_scalar?3'b110:3'b010,5'd4,7'b1010111};
  send(instruction,64'h80000100,64'hfffffffffffffffd,1'b0,5'd0);
  if(!inst_done||inst_exc) $fatal(1,"MDU instruction o=%0d sew=%0d scalar=%0d",o,s,is_scalar);
  for(bt=0;bt<2;bt=bt+1) begin
   av=bt?64'h7fffffff80000000:64'h80ff7f01fe027fff;
   bv=bt?64'hffffffff00000000:64'hff03000480ff0201;
   if(alias_dest==1) av=64'h123456789abcdef0;
   if(alias_dest==2) bv=64'h123456789abcdef0;
   if(is_scalar) begin
    case(s)
    0:bv={8{8'hfd}}; 1:bv={4{16'hfffd}}; 2:bv={2{32'hfffffffd}}; default:bv=64'hfffffffffffffffd;
    endcase
   end
   cv=64'h123456789abcdef0; exp=cv; calc=mdu_reference(o,s,av,bv,cv);
   for(e=0;e<64/w;e=e+1) begin
    base=bt*(64/w)+e;
    if(base>=cp0_vstart && base<cp0_vl && (!masked || maskw[base])) begin
     case(s)
     0:exp[e*8+:8]=calc[e*8+:8]; 1:exp[e*16+:16]=calc[e*16+:16];
     2:exp[e*32+:32]=calc[e*32+:32]; default:exp=calc;
     endcase
    end
   end
   ext_read(5'd4,bt,gotm);
   if(gotm!==exp) $fatal(1,"MDU o=%0d sew=%0d scalar=%0d masked=%0d beat=%0d got=%h exp=%h",o,s,is_scalar,masked,bt,gotm,exp);
  end
 end
endtask

integer i,mo,ms; reg [63:0] got;
initial begin
 clk=0;cpurst_b=0;flush=0;inst_valid=0;inst=0;pc=0;rs1_data=0;rs1_is_x0=0;uimm=0;
 use_cp0_state=0;cp0_vill=0;cp0_vsew=0;cp0_vlmul=0;cp0_vstart=0;cp0_vl=0;
 cp0_frm=3'd0; cp0_fs=2'b10;
 ext_we=0;ext_rd_en=0;ext_wr_row=0;ext_rd_row=0;ext_wr_data=0;ext_v0_we=0;ext_v0_beat=0;ext_v0_data=0;errors=0;
 repeat(3) @(posedge clk); cpurst_b=1; repeat(2) @(posedge clk);
 for(i=0;i<2;i=i+1) begin ext_write(5'd4,i[1:0],64'h0); ext_write(5'd8,i[1:0],64'h0101010101010101);
   ext_write(5'd12,i[1:0],64'h0202020202020202); end
 // vsetvli e8,m1, AVL=16
 send(vsetvli(11'h000,5'd16,5'd0),64'h8000_0000,64'd16,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL vsetvli done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 // vadd.vv
 send(vadd(1'b1,5'd8,5'd12,5'd4),64'h8000_0004,64'd0,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL vadd done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 for(i=0;i<2;i=i+1) begin ext_read(5'd4,i[1:0],got);
   if(got!==64'h0303030303030303) begin $display("FAIL p2g add beat=%0d got=%h",i,got); errors=errors+1; end end
 // vadd.vx v4, v12, x8: the second operand is the scalar input, not vs1.
 // vaddvx's first argument is vs2, so the vector side is v12 (0x02).
 cp0_frm=3'd3;
 send(vaddvx(5'd12,5'd8,5'd4),64'h8000_0008,64'd5,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL p2g vadd.vx done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 if(p2g_frm!==3'd3) begin $display("FAIL p2g frm capture got=%0d want=3",p2g_frm); errors=errors+1; end
 if(p2g_rtu_fflag_vld!==0 || p2g_rtu_fflag!==6'b0) begin
   $display("FAIL p2g fflags sideband vld=%b fflag=%h (expected 0)",p2g_rtu_fflag_vld,p2g_rtu_fflag); errors=errors+1; end
 cp0_frm=3'd0;
 for(i=0;i<2;i=i+1) begin ext_read(5'd4,i[1:0],got);
   if(got!==64'h0707070707070707) begin $display("FAIL p2g vadd.vx beat=%0d got=%h",i,got); errors=errors+1; end end
 // vadd.vi v4, v12, -1: the immediate is a signed 5-bit field in rs1, so the
 // result is 0x02-1 and not 0x02+31.  Sign extension has to reach SEW, not
 // just the low element.
 send({6'h00,1'b1,5'd12,5'b11111,3'b011,5'd4,7'b1010111},64'h8000_0009,64'd0,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL p2g vadd.vi done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 for(i=0;i<2;i=i+1) begin ext_read(5'd4,i[1:0],got);
   if(got!==64'h0101010101010101) begin $display("FAIL p2g vadd.vi beat=%0d got=%h",i,got); errors=errors+1; end end
 // vrsub.vx v4, v12, x8: x8 - v12, so the operands are the other way round
 send({6'h03,1'b1,5'd12,5'd8,3'b100,5'd4,7'b1010111},64'h8000_000b,64'd5,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL p2g vrsub done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 for(i=0;i<2;i=i+1) begin ext_read(5'd4,i[1:0],got);
   if(got!==64'h0303030303030303) begin $display("FAIL p2g vrsub beat=%0d got=%h",i,got); errors=errors+1; end end
 //------------------------------------------------------------------
 // The immediate of a .vi form is not always signed
 //
 // Sign-extending all of them was harmless for vadd.vi (the value is
 // truncated back to SEW, so the sign bits cancel) but not for the
 // shifts, because the shifter uses bit log2(SEW)-1 of the amount.  At
 // e64 that is bit 5, which sign extension sets, so vsrl.vi ... 24 would
 // shift by 56 instead of 24.  At e32 it is bit 4, which cancels, so the
 // case has to be run at e64 to distinguish the readings.
 //------------------------------------------------------------------
 // v16 is used as the source because the external-state case further down
 // needs v8 and v12 to still hold 0x01 and 0x02
 for(i=0;i<2;i=i+1) ext_write(5'd16,i[1:0],64'h1000_0000_0000_0000);
 send(vsetvli(11'h018,5'd2,5'd0),64'h8000_0010,64'd2,1'b0,5'd0);  // e64, m1, vl=2
 if(!inst_done||inst_exc) begin $display("FAIL vsetvli e64 done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 // vsrl.vi v4, v16, 24
 send({6'h28,1'b1,5'd16,5'd24,3'b011,5'd4,7'b1010111},64'h8000_0011,64'd0,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL p2g vsrl.vi done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 for(i=0;i<2;i=i+1) begin ext_read(5'd4,i[1:0],got);
   if(got!==64'h0000_0010_0000_0000) begin
     $display("FAIL p2g vsrl.vi beat=%0d got=%h want=0000001000000000 (shift of 24, not 56)",i,got);
     errors=errors+1; end end
 // vror.vi v4, v16, 32 as well: the amount does not fit in the field, so the
 // sixth bit is the low bit of funct6 and the encoding is 010101, not 010100
 for(i=0;i<2;i=i+1) ext_write(5'd16,i[1:0],64'h0123_4567_89AB_CDEF);
 send({6'h15,1'b1,5'd16,5'd0,3'b011,5'd4,7'b1010111},64'h8000_0012,64'd0,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL p2g vror.vi done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 for(i=0;i<2;i=i+1) begin ext_read(5'd4,i[1:0],got);
   if(got!==64'h89AB_CDEF_0123_4567) begin
     $display("FAIL p2g vror.vi beat=%0d got=%h want=89ABCDEF01234567 (rotate by 32, not 0)",i,got);
     errors=errors+1; end end
 // A3 end-to-end: vwsll.vi v4, v8, 1 at e8/m1.  The instruction reaches the
 // engine through the 7-bit uop map/table; decoder imm_kind must treat the
 // 0x35 immediate as unsigned5 and the engine widens the source/result to
 // e16 (m2 destination).  v8 is still the 0x01 pattern from the start.
 for(i=0;i<2;i=i+1) ext_write(5'd8,i[1:0],64'h0101_0101_0101_0101);
 send(vsetvli(11'h000,5'd4,5'd0),64'h8000_0013,64'd4,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL vsetvli e8/vl4 done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 send({6'h35,1'b1,5'd8,5'd1,3'b011,5'd4,7'b1010111},64'h8000_0014,64'd0,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL p2g vwsll.vi done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got);
 if(got!==64'h0002_0002_0002_0002) begin
   $display("FAIL p2g vwsll.vi beat0 got=%h want=0002000200020002",got); errors=errors+1; end
 // restore v8/v12 anchors before the remaining external-state/MDU tests
 for(i=0;i<2;i=i+1) begin ext_write(5'd8,i[1:0],64'h0101_0101_0101_0101);
   ext_write(5'd12,i[1:0],64'h0202_0202_0202_0202); end
 // vwsll.vi at e32: the shift amount uses the low log2(2*SEW)=6 bits of the
 // zero-extended 5-bit immediate.  With imm=31 the zero extension gives 31,
 // while a sign-extended -1 would give 63 (source elements are 1).
 for(i=0;i<2;i=i+1) ext_write(5'd8,i[1:0],64'h0000_0001_0000_0001);
 send(vsetvli(11'h010,5'd2,5'd0),64'h8000_0015,64'd2,1'b0,5'd0); // e32,m1,vl2
 if(!inst_done||inst_exc) begin $display("FAIL vsetvli e32 done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 send({6'h35,1'b1,5'd8,5'd31,3'b011,5'd4,7'b1010111},64'h8000_0016,64'd0,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL p2g vwsll.vi e32 done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got);
 if(got!==64'h0000_0000_8000_0000) begin
   $display("FAIL p2g vwsll.vi e32 beat0 got=%h want=0000000080000000",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got);
 if(got!==64'h0000_0000_8000_0000) begin
   $display("FAIL p2g vwsll.vi e32 beat1 got=%h want=0000000080000000",got); errors=errors+1; end
 for(i=0;i<2;i=i+1) begin ext_write(5'd8,i[1:0],64'h0101_0101_0101_0101);
   ext_write(5'd12,i[1:0],64'h0202_0202_0202_0202); end
 // an OPIVX form that is still unimplemented must trap, so the scalar path
 // cannot quietly widen what the engine claims to support.  This used to be
 // vmseq.vx, and then vsaddu.vx; both have uops now, so the guard moved to
 // vwsll.vx (funct6 0x35) -- the property under test is "a legal scalar form
 // with no uop traps", not the encoding.
 send({6'h0c,1'b1,5'd12,5'd8,3'b100,5'd4,7'b1010111},64'h8000_000a,64'd5,1'b0,5'd0);
 if(!inst_exc || exc_cause!==4'd2 || exc_tval!=={32'b0,{6'h0c,1'b1,5'd12,5'd8,3'b100,5'd4,7'b1010111}} || exc_pc!==64'h8000_000a) begin
   $display("FAIL p2g vwsll.vx exc=%b cause=%0d tval=%h pc=%h",inst_exc,exc_cause,exc_tval,exc_pc); errors=errors+1; end
 // external CP0 state: use vl=8 without a new vsetvli, so only beat 0 executes
 for(i=0;i<2;i=i+1) ext_write(5'd4,i[1:0],0);
 use_cp0_state=1; cp0_vill=0; cp0_vsew=3'd0; cp0_vlmul=3'd0; cp0_vstart=7'd0; cp0_vl=8'd8;
 send(vadd(1'b1,5'd8,5'd12,5'd4),64'h8000_000c,64'd0,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL ext-state vadd done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got);
 if(got!==64'h0303030303030303) begin $display("FAIL ext-state beat0 got=%h",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got);
 if(got!==64'h0) begin $display("FAIL ext-state beat1 got=%h",got); errors=errors+1; end
 use_cp0_state=0;
 for(ms=0;ms<4;ms=ms+1) for(mo=0;mo<12;mo=mo+1) begin
  run_mdu(mo,ms,0,0,0);
  run_mdu(mo,ms,1,0,0);
  run_mdu(mo,ms,0,1,0);
  run_mdu(mo,ms,1,1,0);
  run_mdu(mo,ms,0,0,1);
  run_mdu(mo,ms,0,0,2);
  run_mdu(mo,ms,1,0,1);
 end
 if(errors==0) $display("PASS: aq_rvv_p2g_top (P2g-3c)");
 else $display("FAIL: aq_rvv_p2g_top %0d errors",errors);
 $finish;
end
always #5 clk=~clk;
endmodule
