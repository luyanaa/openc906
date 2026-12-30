`timescale 1ns/1ps
module tb_aq_rvv_p2g_top;
localparam VLEN=128, NBEATS=2, ROW_W=6;
reg clk,cpurst_b,flush,inst_valid;
reg [31:0] inst; reg [63:0] pc; reg [63:0] rs1_data; reg rs1_is_x0; reg [4:0] uimm; reg use_cp0_state, cp0_vill; reg [2:0] cp0_vsew,cp0_vlmul; reg [6:0] cp0_vstart; reg [7:0] cp0_vl;
reg [2:0] cp0_frm; reg [1:0] cp0_fs;
reg vector_fp_en; reg [63:0] fp_rs1_data;
reg seen_fflag; reg [5:0] seen_fflag_data;
wire inst_ready,inst_done,inst_exc,busy;
wire [2:0] p2g_frm; wire p2g_rtu_fflag_vld; wire [5:0] p2g_rtu_fflag;
wire [3:0] exc_cause; wire [63:0] exc_tval,exc_pc;
reg [3:0] ext_we,ext_rd_en; reg [23:0] ext_wr_row,ext_rd_row; reg [255:0] ext_wr_data; wire [255:0] ext_rd_data;
reg ext_v0_we; reg [1:0] ext_v0_beat; reg [63:0] ext_v0_data;
integer errors;


// A6: engine RF is external to the engine; this bench keeps the old
// internal-RF behavior by instantiating the reference banked model.
wire [3:0] rf_rd_en, rf_we;
wire [4*ROW_W-1:0] rf_rd_row, rf_wr_row;
wire [255:0] rf_rd_data, rf_wr_data;
aq_rvv_p2g_top #(.VLEN(VLEN),.NBEATS(NBEATS),.ROW_W(ROW_W)) dut(
 .rvv_clk(clk),.cpurst_b(cpurst_b),.flush(flush),.inst_valid(inst_valid),.inst_ready(inst_ready),
 .inst(inst),.pc(pc),.rs1_data(rs1_data),.fp_rs1_data(fp_rs1_data),.rs1_is_x0(rs1_is_x0),.uimm(uimm),
 .use_cp0_state(use_cp0_state),.cp0_vill(cp0_vill),.cp0_vsew(cp0_vsew),.cp0_vlmul(cp0_vlmul),.cp0_vstart(cp0_vstart),.cp0_vl(cp0_vl),.cp0_vxrm(2'b0),
 .cp0_frm(cp0_frm),.cp0_fs(cp0_fs),.vector_fp_en(vector_fp_en),
 .inst_done(inst_done),.p2g_frm(p2g_frm),
 .p2g_rtu_fflag_vld(p2g_rtu_fflag_vld),.p2g_rtu_fflag(p2g_rtu_fflag),
 .inst_exc(inst_exc),.exc_cause(exc_cause),.exc_tval(exc_tval),.exc_pc(exc_pc),.busy(busy),
 .mdu_req_valid(), .mdu_req_ready(1'b0), .mdu_req_op(), .mdu_req_sew(),
 .mdu_req_a(), .mdu_req_b(), .mdu_req_c(),
 .mdu_resp_valid(1'b0), .mdu_resp_ready(), .mdu_resp_data(64'b0),
 .vf_req_valid(), .vf_req_ready(1'b0), .vf_req_mode(),
 .vf_req_a(), .vf_req_b(),
 .rf_rd_en(rf_rd_en), .rf_rd_row(rf_rd_row), .rf_rd_data(rf_rd_data),
 .rf_we(rf_we), .rf_wr_row(rf_wr_row), .rf_wr_data(rf_wr_data),
 .vf_resp_valid(1'b0), .vf_resp_ready(), .vf_resp_prod(128'b0),
 .ext_we(ext_we),.ext_wr_row(ext_wr_row),.ext_wr_data(ext_wr_data),
 .ext_rd_en(ext_rd_en),.ext_rd_row(ext_rd_row),.ext_rd_data(ext_rd_data),
 .ext_v0_we(ext_v0_we),.ext_v0_beat(ext_v0_beat),.ext_v0_data(ext_v0_data));
aq_rvv_math_rf #(.VLEN(VLEN), .NBEATS(NBEATS), .ROWS(8+8*NBEATS), .ROW_W(ROW_W))
  test_rf (
  .rvv_clk(clk), .rd_en(rf_rd_en), .rd_row(rf_rd_row), .rd_data(rf_rd_data),
  .we(rf_we), .wr_row(rf_wr_row), .wr_data(rf_wr_data));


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
  seen_fflag=0; seen_fflag_data=0;
  @(negedge clk); inst_valid=1; inst=i; pc=p; rs1_data=r; rs1_is_x0=x0; uimm=ui;
  while(!inst_ready) @(negedge clk);
  @(posedge clk); #1; inst_valid=0;
  if(p2g_rtu_fflag_vld) begin seen_fflag=1; seen_fflag_data=p2g_rtu_fflag; end
  c=0; while(!inst_done && !inst_exc && c<400) begin @(posedge clk); #1; c=c+1;
   if(p2g_rtu_fflag_vld) begin seen_fflag=1; seen_fflag_data=p2g_rtu_fflag; end
  end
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
 cp0_frm=3'd0; cp0_fs=2'b10; vector_fp_en=0; fp_rs1_data=0;
 seen_fflag=0; seen_fflag_data=0;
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
 // an instruction that is still unimplemented must trap, so the table
 // cannot quietly widen what the engine claims to support.  This used to be
 // vmseq.vx, vsaddu.vx, then vwsll.vx and vrgather.vx; all have uops now, so
 // the guard sits on vector FP add (OPFVV funct6 0x00) at e32/m1 -- a legal
 // vector-FP encoding with no table row, which must trap as illegal.
 send({6'h00,1'b1,5'd12,5'd8,3'b001,5'd4,7'b1010111},64'h8000_000a,64'd5,1'b0,5'd0);
 if(!inst_exc || exc_cause!==4'd2 || exc_tval!=={32'b0,{6'h00,1'b1,5'd12,5'd8,3'b001,5'd4,7'b1010111}} || exc_pc!==64'h8000_000a) begin
   $display("FAIL p2g vfadd.vv exc=%b cause=%0d tval=%h pc=%h",inst_exc,exc_cause,exc_tval,exc_pc); errors=errors+1; end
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
 //------------------------------------------------------------------
 // Integer mask-logical (.mm), merge and move end-to-end through
 // decode -> uop map -> dispatch -> engine.
 //------------------------------------------------------------------
 // Mask-logical with a real vsetvli: e8/m8 (VLMAX=128), AVL=64 so
 // vstart=0 and vl=64, i.e. only beat 0 changes.
 for(i=0;i<2;i=i+1) begin
  ext_write(5'd8, i[1:0], i ? 64'h0F0F_0F0F_0F0F_0F0F : 64'hF0F0_F0F0_0F0F_0F0F);
  ext_write(5'd12,i[1:0], i ? 64'h00FF_00FF_00FF_00FF : 64'hFF00_FF00_00FF_00FF);
  ext_write(5'd4, i[1:0], i ? 64'h1111_1111_1111_1111 : 64'hAAAA_AAAA_AAAA_AAAA);
 end
 send(vsetvli(11'h003,5'd8,5'd0),64'h8000_0020,64'd64,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL vsetvli e8/m8 done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 // vmand.mm v4, v8, v12 (OPMVV funct6 0x19 vm=1)
 send({6'h19,1'b1,5'd8,5'd12,3'b010,5'd4,7'b1010111},64'h8000_0021,64'd0,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL p2g vmand.mm done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got);
 if(got!==64'hF000_F000_000F_000F) begin $display("FAIL p2g vmand.mm beat0 got=%h",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got);
 if(got!==64'h1111_1111_1111_1111) begin $display("FAIL p2g vmand.mm beat1 got=%h",got); errors=errors+1; end
 // Remaining mask-logical ops at vl=80, vstart=6 via external CP0 state.
 use_cp0_state=1; cp0_vill=0; cp0_vsew=3'd0; cp0_vlmul=3'd3;
 cp0_vstart=7'd6; cp0_vl=8'd80;
 for(i=0;i<2;i=i+1) begin
  ext_write(5'd8, i[1:0], i ? 64'h0F0F_0F0F_0F0F_0F0F : 64'hF0F0_F0F0_0F0F_0F0F);
  ext_write(5'd12,i[1:0], i ? 64'h00FF_00FF_00FF_00FF : 64'hFF00_FF00_00FF_00FF);
  ext_write(5'd4, i[1:0], i ? 64'h1111_1111_1111_1111 : 64'hAAAA_AAAA_AAAA_AAAA);
 end
 send({6'h18,1'b1,5'd8,5'd12,3'b010,5'd4,7'b1010111},64'h8000_0022,64'd0,1'b0,5'd0); // vmandn
 if(!inst_done||inst_exc) begin $display("FAIL p2g vmandn.mm done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got); if(got!==64'h00F0_00F0_0F00_0F2A) begin $display("FAIL p2g vmandn.mm b0 got=%h",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got); if(got!==64'h1111_1111_1111_0F00) begin $display("FAIL p2g vmandn.mm b1 got=%h",got); errors=errors+1; end
 for(i=0;i<2;i=i+1) ext_write(5'd4, i[1:0], i ? 64'h1111_1111_1111_1111 : 64'hAAAA_AAAA_AAAA_AAAA);
 send({6'h19,1'b1,5'd8,5'd12,3'b010,5'd4,7'b1010111},64'h8000_0023,64'd0,1'b0,5'd0); // vmand
 if(!inst_done||inst_exc) begin $display("FAIL p2g vmand.mm vl80 done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got); if(got!==64'hF000_F000_000F_002A) begin $display("FAIL p2g vmand.mm vl80 b0 got=%h",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got); if(got!==64'h1111_1111_1111_000F) begin $display("FAIL p2g vmand.mm vl80 b1 got=%h",got); errors=errors+1; end
 for(i=0;i<2;i=i+1) ext_write(5'd4, i[1:0], i ? 64'h1111_1111_1111_1111 : 64'hAAAA_AAAA_AAAA_AAAA);
 send({6'h1a,1'b1,5'd8,5'd12,3'b010,5'd4,7'b1010111},64'h8000_0024,64'd0,1'b0,5'd0); // vmor
 if(!inst_done||inst_exc) begin $display("FAIL p2g vmor.mm done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got); if(got!==64'hFFF0_FFF0_0FFF_0FEA) begin $display("FAIL p2g vmor.mm b0 got=%h",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got); if(got!==64'h1111_1111_1111_0FFF) begin $display("FAIL p2g vmor.mm b1 got=%h",got); errors=errors+1; end
 for(i=0;i<2;i=i+1) ext_write(5'd4, i[1:0], i ? 64'h1111_1111_1111_1111 : 64'hAAAA_AAAA_AAAA_AAAA);
 send({6'h1b,1'b1,5'd8,5'd12,3'b010,5'd4,7'b1010111},64'h8000_0025,64'd0,1'b0,5'd0); // vmxor
 if(!inst_done||inst_exc) begin $display("FAIL p2g vmxor.mm done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got); if(got!==64'h0FF0_0FF0_0FF0_0FEA) begin $display("FAIL p2g vmxor.mm b0 got=%h",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got); if(got!==64'h1111_1111_1111_0FF0) begin $display("FAIL p2g vmxor.mm b1 got=%h",got); errors=errors+1; end
 for(i=0;i<2;i=i+1) ext_write(5'd4, i[1:0], i ? 64'h1111_1111_1111_1111 : 64'hAAAA_AAAA_AAAA_AAAA);
 send({6'h1c,1'b1,5'd8,5'd12,3'b010,5'd4,7'b1010111},64'h8000_0026,64'd0,1'b0,5'd0); // vmorn
 if(!inst_done||inst_exc) begin $display("FAIL p2g vmorn.mm done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got); if(got!==64'hF0FF_F0FF_FF0F_FF2A) begin $display("FAIL p2g vmorn.mm b0 got=%h",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got); if(got!==64'h1111_1111_1111_FF0F) begin $display("FAIL p2g vmorn.mm b1 got=%h",got); errors=errors+1; end
 for(i=0;i<2;i=i+1) ext_write(5'd4, i[1:0], i ? 64'h1111_1111_1111_1111 : 64'hAAAA_AAAA_AAAA_AAAA);
 send({6'h1d,1'b1,5'd8,5'd12,3'b010,5'd4,7'b1010111},64'h8000_0027,64'd0,1'b0,5'd0); // vmnand
 if(!inst_done||inst_exc) begin $display("FAIL p2g vmnand.mm done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got); if(got!==64'h0FFF_0FFF_FFF0_FFEA) begin $display("FAIL p2g vmnand.mm b0 got=%h",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got); if(got!==64'h1111_1111_1111_FFF0) begin $display("FAIL p2g vmnand.mm b1 got=%h",got); errors=errors+1; end
 for(i=0;i<2;i=i+1) ext_write(5'd4, i[1:0], i ? 64'h1111_1111_1111_1111 : 64'hAAAA_AAAA_AAAA_AAAA);
 send({6'h1e,1'b1,5'd8,5'd12,3'b010,5'd4,7'b1010111},64'h8000_0028,64'd0,1'b0,5'd0); // vmnor
 if(!inst_done||inst_exc) begin $display("FAIL p2g vmnor.mm done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got); if(got!==64'h000F_000F_F000_F02A) begin $display("FAIL p2g vmnor.mm b0 got=%h",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got); if(got!==64'h1111_1111_1111_F000) begin $display("FAIL p2g vmnor.mm b1 got=%h",got); errors=errors+1; end
 for(i=0;i<2;i=i+1) ext_write(5'd4, i[1:0], i ? 64'h1111_1111_1111_1111 : 64'hAAAA_AAAA_AAAA_AAAA);
 send({6'h1f,1'b1,5'd8,5'd12,3'b010,5'd4,7'b1010111},64'h8000_0029,64'd0,1'b0,5'd0); // vmxnor
 if(!inst_done||inst_exc) begin $display("FAIL p2g vmxnor.mm done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got); if(got!==64'hF00F_F00F_F00F_F02A) begin $display("FAIL p2g vmxnor.mm b0 got=%h",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got); if(got!==64'h1111_1111_1111_F00F) begin $display("FAIL p2g vmxnor.mm b1 got=%h",got); errors=errors+1; end
 // Merge (funct6 0x17 vm=0, OPIVV/OPIVX/OPIVI) at e8/m1 vl=10 vstart=2.
 cp0_vsew=3'd0; cp0_vlmul=3'd0; cp0_vstart=7'd2; cp0_vl=8'd10;
 @(negedge clk); ext_v0_we=1; ext_v0_beat=2'd0; ext_v0_data=64'h0000_0000_0000_03A5;
 @(posedge clk); #1; ext_v0_we=0;
 for(i=0;i<2;i=i+1) begin
  ext_write(5'd8, i[1:0], i ? 64'h1122_3344_5566_7788 : 64'h0123_4567_89AB_CDEF);
  ext_write(5'd12,i[1:0], i ? 64'h99AA_BBCC_DDEE_FF00 : 64'hFEDC_BA98_7654_3210);
  ext_write(5'd4, i[1:0], i ? 64'hBBBB_BBBB_BBBB_BBBB : 64'hAAAA_AAAA_AAAA_AAAA);
 end
 // vmerge.vvm v4, v8, v12, v0
 send({6'h17,1'b0,5'd8,5'd12,3'b000,5'd4,7'b1010111},64'h8000_0030,64'd0,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL p2g vmerge.vvm done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got); if(got!==64'hFE23_BA67_8954_AAAA) begin $display("FAIL p2g vmerge.vvm b0 got=%h",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got); if(got!==64'hBBBB_BBBB_BBBB_FF00) begin $display("FAIL p2g vmerge.vvm b1 got=%h",got); errors=errors+1; end
 for(i=0;i<2;i=i+1) ext_write(5'd4, i[1:0], i ? 64'hBBBB_BBBB_BBBB_BBBB : 64'hAAAA_AAAA_AAAA_AAAA);
 // vmerge.vxm v4, v8, x8, v0
 send({6'h17,1'b0,5'd8,5'd8,3'b100,5'd4,7'b1010111},64'h8000_0031,64'h0000_0000_0000_005A,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL p2g vmerge.vxm done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got); if(got!==64'h5A23_5A67_895A_AAAA) begin $display("FAIL p2g vmerge.vxm b0 got=%h",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got); if(got!==64'hBBBB_BBBB_BBBB_5A5A) begin $display("FAIL p2g vmerge.vxm b1 got=%h",got); errors=errors+1; end
 for(i=0;i<2;i=i+1) ext_write(5'd4, i[1:0], i ? 64'hBBBB_BBBB_BBBB_BBBB : 64'hAAAA_AAAA_AAAA_AAAA);
 // vmerge.vim v4, v8, -16, v0 (signed 5-bit imm = 10000)
 send({6'h17,1'b0,5'd8,5'd16,3'b011,5'd4,7'b1010111},64'h8000_0032,64'd0,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL p2g vmerge.vim done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got); if(got!==64'hF023_F067_89F0_AAAA) begin $display("FAIL p2g vmerge.vim b0 got=%h",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got); if(got!==64'hBBBB_BBBB_BBBB_F0F0) begin $display("FAIL p2g vmerge.vim b1 got=%h",got); errors=errors+1; end
 // Move (funct6 0x17 vm=1, vs2=0, source in vs1/rs1/imm) at e8/m1 vl=10 vstart=2.
 for(i=0;i<2;i=i+1) begin
  ext_write(5'd8, i[1:0], 0); // vs2 must be zero for move
  ext_write(5'd12,i[1:0], i ? 64'h99AA_BBCC_DDEE_FF00 : 64'hFEDC_BA98_7654_3210);
  ext_write(5'd4, i[1:0], i ? 64'hBBBB_BBBB_BBBB_BBBB : 64'hAAAA_AAAA_AAAA_AAAA);
 end
 // vmv.v.v v4, v12
 send({6'h17,1'b1,5'd0,5'd12,3'b000,5'd4,7'b1010111},64'h8000_0033,64'd0,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL p2g vmv.v.v done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got); if(got!==64'hFEDC_BA98_7654_AAAA) begin $display("FAIL p2g vmv.v.v b0 got=%h",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got); if(got!==64'hBBBB_BBBB_BBBB_FF00) begin $display("FAIL p2g vmv.v.v b1 got=%h",got); errors=errors+1; end
 for(i=0;i<2;i=i+1) ext_write(5'd4, i[1:0], i ? 64'hBBBB_BBBB_BBBB_BBBB : 64'hAAAA_AAAA_AAAA_AAAA);
 // vmv.v.x v4, x8 (scalar 0x3C)
 send({6'h17,1'b1,5'd0,5'd8,3'b100,5'd4,7'b1010111},64'h8000_0034,64'h0000_0000_0000_003C,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL p2g vmv.v.x done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got); if(got!==64'h3C3C_3C3C_3C3C_AAAA) begin $display("FAIL p2g vmv.v.x b0 got=%h",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got); if(got!==64'hBBBB_BBBB_BBBB_3C3C) begin $display("FAIL p2g vmv.v.x b1 got=%h",got); errors=errors+1; end
 for(i=0;i<2;i=i+1) ext_write(5'd4, i[1:0], i ? 64'hBBBB_BBBB_BBBB_BBBB : 64'hAAAA_AAAA_AAAA_AAAA);
 // vmv.v.i v4, 15
 send({6'h17,1'b1,5'd0,5'd15,3'b011,5'd4,7'b1010111},64'h8000_0035,64'd0,1'b0,5'd0);
 if(!inst_done||inst_exc) begin $display("FAIL p2g vmv.v.i done=%b exc=%b",inst_done,inst_exc); errors=errors+1; end
 ext_read(5'd4,1'd0,got); if(got!==64'h0F0F_0F0F_0F0F_AAAA) begin $display("FAIL p2g vmv.v.i b0 got=%h",got); errors=errors+1; end
 ext_read(5'd4,1'd1,got); if(got!==64'hBBBB_BBBB_BBBB_0F0F) begin $display("FAIL p2g vmv.v.i b1 got=%h",got); errors=errors+1; end
 // A5 FP scalar move/merge: OPFVF funct6 0x17.  With vector_fp_en=0 both
 // trap illegal exactly as they did before the uops existed; with the switch
 // on they execute through the engine move/merge path and pulse the
 // fflags sideband with zero flag data.
 use_cp0_state=1; cp0_vill=0; cp0_vsew=3'd2; cp0_vlmul=3'd0;
 cp0_vstart=7'd0; cp0_vl=8'd4; cp0_frm=3'd0; cp0_fs=2'b10;
 for(i=0;i<2;i=i+1) begin
  ext_write(5'd4, i[1:0], i ? 64'h1111_2222_3333_4444 : 64'hDEAD_BEEF_CAFE_BABE);
  ext_write(5'd12,i[1:0], i ? 64'h1122_3344_5566_7788 : 64'h0123_4567_89AB_CDEF);
 end
 fp_rs1_data=64'hFFFF_FFFF_4010_0000;
 // OFF: vfmv.v.f v4, f1 traps
 send({6'h17,1'b1,5'd0,5'd1,3'b101,5'd4,7'b1010111},64'h8000_0038,64'd0,1'b0,5'd0);
 if(!inst_exc || inst_done || exc_cause!==4'd2 ||
    exc_tval!=={32'b0,{6'h17,1'b1,5'd0,5'd1,3'b101,5'd4,7'b1010111}} ||
    exc_pc!==64'h8000_0038 || seen_fflag) begin
  $display("FAIL p2g vfmv OFF exc=%b done=%b cause=%0d fflag=%b",
           inst_exc,inst_done,exc_cause,seen_fflag); errors=errors+1;
 end
 // OFF: vfmerge.vfm v4, v12, f1, v0 traps
 send({6'h17,1'b0,5'd12,5'd1,3'b101,5'd4,7'b1010111},64'h8000_0039,64'd0,1'b0,5'd0);
 if(!inst_exc || inst_done || exc_cause!==4'd2 || seen_fflag) begin
  $display("FAIL p2g vfmerge OFF exc=%b done=%b cause=%0d fflag=%b",
           inst_exc,inst_done,exc_cause,seen_fflag); errors=errors+1;
 end
 vector_fp_en=1;
 // ON: vfmv.v.f e32 boxed, vl=3 vstart=1 -> old lane 0 and tail lane 3 kept
 cp0_vstart=7'd1; cp0_vl=8'd3;
 for(i=0;i<2;i=i+1) begin
  ext_write(5'd4, i[1:0], i ? 64'h1111_2222_3333_4444 : 64'hDEAD_BEEF_CAFE_BABE);
 end
 send({6'h17,1'b1,5'd0,5'd1,3'b101,5'd4,7'b1010111},64'h8000_003a,64'd0,1'b0,5'd0);
 if(!inst_done || inst_exc) begin
  $display("FAIL p2g vfmv ON done=%b exc=%b",inst_done,inst_exc); errors=errors+1;
 end
 if(!seen_fflag || seen_fflag_data!==6'd0) begin
  $display("FAIL p2g vfmv fflag vld=%b data=%h",seen_fflag,seen_fflag_data);
  errors=errors+1;
 end
 ext_read(5'd4,1'd0,got);
 if(got!==64'h4010_0000_CAFE_BABE) begin
  $display("FAIL p2g vfmv b0 got=%h",got); errors=errors+1;
 end
 ext_read(5'd4,1'd1,got);
 if(got!==64'h1111_2222_4010_0000) begin
  $display("FAIL p2g vfmv b1 got=%h",got); errors=errors+1;
 end
 // ON: vfmv.v.f e32 misboxed scalar -> canonical qNaN in all active lanes
 cp0_vstart=7'd0; cp0_vl=8'd4;
 fp_rs1_data=64'h0000_0000_4010_0000;
 for(i=0;i<2;i=i+1) ext_write(5'd4,i[1:0],i?64'h1111_2222_3333_4444:64'hDEAD_BEEF_CAFE_BABE);
 send({6'h17,1'b1,5'd0,5'd1,3'b101,5'd4,7'b1010111},64'h8000_003b,64'd0,1'b0,5'd0);
 if(!inst_done || inst_exc || !seen_fflag || seen_fflag_data!==6'd0) begin
  $display("FAIL p2g vfmv misbox done=%b exc=%b fflag=%b data=%h",
           inst_done,inst_exc,seen_fflag,seen_fflag_data); errors=errors+1;
 end
 ext_read(5'd4,1'd0,got);
 if(got!==64'h7FC0_0000_7FC0_0000) begin
  $display("FAIL p2g vfmv misbox b0 got=%h",got); errors=errors+1;
 end
 ext_read(5'd4,1'd1,got);
 if(got!==64'h7FC0_0000_7FC0_0000) begin
  $display("FAIL p2g vfmv misbox b1 got=%h",got); errors=errors+1;
 end
 // ON: vfmerge.vfm e32 boxed scalar with v0=0b0101 (elements 0,2 scalar)
 fp_rs1_data=64'hFFFF_FFFF_4010_0000;
 for(i=0;i<2;i=i+1) ext_write(5'd4,i[1:0],i?64'h1111_2222_3333_4444:64'hDEAD_BEEF_CAFE_BABE);
 @(negedge clk); ext_v0_we=1; ext_v0_beat=2'd0; ext_v0_data=64'h0000_0000_0000_0005;
 @(posedge clk); #1; ext_v0_we=0;
 send({6'h17,1'b0,5'd12,5'd1,3'b101,5'd4,7'b1010111},64'h8000_003c,64'd0,1'b0,5'd0);
 if(!inst_done || inst_exc) begin
  $display("FAIL p2g vfmerge ON done=%b exc=%b",inst_done,inst_exc); errors=errors+1;
 end
 if(!seen_fflag || seen_fflag_data!==6'd0) begin
  $display("FAIL p2g vfmerge fflag vld=%b data=%h",seen_fflag,seen_fflag_data);
  errors=errors+1;
 end
 ext_read(5'd4,1'd0,got);
 if(got!==64'h0123_4567_4010_0000) begin
  $display("FAIL p2g vfmerge b0 got=%h",got); errors=errors+1;
 end
 ext_read(5'd4,1'd1,got);
 if(got!==64'h1122_3344_4010_0000) begin
  $display("FAIL p2g vfmerge b1 got=%h",got); errors=errors+1;
 end
 vector_fp_en=0;
 // New 2e27 high-page FP uops follow the same vector-FP enable gate.
 send({6'h04,1'b1,5'd2,5'd3,3'b001,5'd1,7'b1010111},64'h8000_003d,64'd0,1'b0,5'd0);
 if(!inst_exc || inst_done || exc_cause!==4'd2) begin
  $display("FAIL p2g vfmin OFF exc=%b done=%b cause=%0d",inst_exc,inst_done,exc_cause); errors=errors+1;
 end
 send({6'h13,1'b1,5'd2,5'd5,3'b001,5'd1,7'b1010111},64'h8000_003e,64'd0,1'b0,5'd0);
 if(!inst_exc || inst_done || exc_cause!==4'd2) begin
  $display("FAIL p2g vfrec7 OFF exc=%b done=%b cause=%0d",inst_exc,inst_done,exc_cause); errors=errors+1;
 end
 // 2e28 sign injection and conversions are FP too: trap while disabled.
 send({6'h08,1'b1,5'd2,5'd3,3'b001,5'd1,7'b1010111},64'h8000_003f,64'd0,1'b0,5'd0);
 if(!inst_exc || inst_done || exc_cause!==4'd2) begin
  $display("FAIL p2g vfsgnj OFF exc=%b done=%b cause=%0d",inst_exc,inst_done,exc_cause); errors=errors+1;
 end
 send({6'h12,1'b1,5'd2,5'd3,3'b001,5'd1,7'b1010111},64'h8000_0040,64'd0,1'b0,5'd0);
 if(!inst_exc || inst_done || exc_cause!==4'd2) begin
  $display("FAIL p2g vfcvt OFF exc=%b done=%b cause=%0d",inst_exc,inst_done,exc_cause); errors=errors+1;
 end
 send({6'h12,1'b1,5'd2,5'h14,3'b001,5'd1,7'b1010111},64'h8000_0041,64'd0,1'b0,5'd0);
 if(!inst_exc || inst_done || exc_cause!==4'd2) begin
  $display("FAIL p2g vfncvt OFF exc=%b done=%b cause=%0d",inst_exc,inst_done,exc_cause); errors=errors+1;
 end
 // 2e30 widening FP add/sub are vector FP too.
 send({6'h30,1'b1,5'd2,5'd3,3'b001,5'd1,7'b1010111},64'h8000_0042,64'd0,1'b0,5'd0);
 if(!inst_exc || inst_done || exc_cause!==4'd2) begin
  $display("FAIL p2g vfwadd OFF exc=%b done=%b cause=%0d",inst_exc,inst_done,exc_cause); errors=errors+1;
 end
 send({6'h34,1'b1,5'd2,5'd3,3'b101,5'd1,7'b1010111},64'h8000_0043,64'd0,1'b0,5'd0);
 if(!inst_exc || inst_done || exc_cause!==4'd2) begin
  $display("FAIL p2g vfwadd.wf OFF exc=%b done=%b cause=%0d",inst_exc,inst_done,exc_cause); errors=errors+1;
 end
 // Mask-logical vm=0 and move vs2!=0 are illegal encodings and must trap.
 send({6'h19,1'b0,5'd8,5'd12,3'b010,5'd4,7'b1010111},64'h8000_0036,64'd0,1'b0,5'd0);
 if(!inst_exc||exc_cause!==4'd2) begin $display("FAIL p2g vmand vm=0 exc=%b cause=%0d",inst_exc,exc_cause); errors=errors+1; end
 send({6'h17,1'b1,5'd8,5'd12,3'b000,5'd4,7'b1010111},64'h8000_0037,64'd0,1'b0,5'd0);
 if(!inst_exc||exc_cause!==4'd2) begin $display("FAIL p2g vmv vs2!=0 exc=%b cause=%0d",inst_exc,exc_cause); errors=errors+1; end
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
