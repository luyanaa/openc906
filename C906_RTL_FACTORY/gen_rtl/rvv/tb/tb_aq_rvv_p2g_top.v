`timescale 1ns/1ps
module tb_aq_rvv_p2g_top;
localparam VLEN=128, NBEATS=2, ROW_W=6;
reg clk,cpurst_b,flush,inst_valid;
reg [31:0] inst; reg [63:0] pc; reg [63:0] rs1_data; reg rs1_is_x0; reg [4:0] uimm; reg use_cp0_state, cp0_vill; reg [2:0] cp0_vsew,cp0_vlmul; reg [6:0] cp0_vstart; reg [7:0] cp0_vl;
wire inst_ready,inst_done,inst_exc,busy;
wire [3:0] exc_cause; wire [63:0] exc_tval,exc_pc;
reg [3:0] ext_we,ext_rd_en; reg [23:0] ext_wr_row,ext_rd_row; reg [255:0] ext_wr_data; wire [255:0] ext_rd_data;
reg ext_v0_we; reg [1:0] ext_v0_beat; reg [63:0] ext_v0_data;
integer errors;

aq_rvv_p2g_top #(.VLEN(VLEN),.NBEATS(NBEATS),.ROW_W(ROW_W)) dut(
 .rvv_clk(clk),.cpurst_b(cpurst_b),.flush(flush),.inst_valid(inst_valid),.inst_ready(inst_ready),
 .inst(inst),.pc(pc),.rs1_data(rs1_data),.rs1_is_x0(rs1_is_x0),.uimm(uimm),
 .use_cp0_state(use_cp0_state),.cp0_vill(cp0_vill),.cp0_vsew(cp0_vsew),.cp0_vlmul(cp0_vlmul),.cp0_vstart(cp0_vstart),.cp0_vl(cp0_vl),
 .inst_done(inst_done),.inst_exc(inst_exc),.exc_cause(exc_cause),.exc_tval(exc_tval),.exc_pc(exc_pc),.busy(busy),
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

integer i; reg [63:0] got;
initial begin
 clk=0;cpurst_b=0;flush=0;inst_valid=0;inst=0;pc=0;rs1_data=0;rs1_is_x0=0;uimm=0;
 use_cp0_state=0;cp0_vill=0;cp0_vsew=0;cp0_vlmul=0;cp0_vstart=0;cp0_vl=0;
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
 // unsupported OPIVX form -> local exception
 send(vaddvx(5'd8,5'd12,5'd4),64'h8000_0008,64'd0,1'b0,5'd0);
 if(!inst_exc || exc_cause!==4'd2 || exc_tval!=={32'b0, vaddvx(5'd8,5'd12,5'd4)} || exc_pc!==64'h8000_0008) begin
   $display("FAIL p2g exc=%b cause=%0d tval=%h pc=%h",inst_exc,exc_cause,exc_tval,exc_pc); errors=errors+1; end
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
 if(errors==0) $display("PASS: aq_rvv_p2g_top (P2g-3c)");
 else $display("FAIL: aq_rvv_p2g_top %0d errors",errors);
 $finish;
end
always #5 clk=~clk;
endmodule
