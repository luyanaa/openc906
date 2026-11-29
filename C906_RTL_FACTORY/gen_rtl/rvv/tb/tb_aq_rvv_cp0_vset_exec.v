`timescale 1ns/1ps
module tb_aq_rvv_cp0_vset_exec;
reg clk,cpurst_b,vset_valid; reg [1:0] vset_kind; reg rs1_x0; reg [63:0] rs1; reg [11:0] rs2; reg [4:0] uimm;
wire vset_vld; wire [63:0] rd_value,vtype_value; wire vill; wire [2:0] vsew,vlmul; wire [7:0] vl; wire [6:0] vstart; wire vtype_illegal;
integer errors;
aq_rvv_cp0_vset_exec dut(.cpurst_b(cpurst_b),.rvv_clk(clk),.vset_valid(vset_valid),
 .vset_kind(vset_kind),.rs1_x0(rs1_x0),.rs1(rs1),.rs2(rs2),.uimm(uimm),.vstart_we(1'b0),.vstart_data(7'd0),
 .vset_vld(vset_vld),.rd_value(rd_value),.vtype_value(vtype_value),.vill(vill),
 .vsew(vsew),.vlmul(vlmul),.vl(vl),.vstart(vstart),.vtype_illegal(vtype_illegal));
task do_vset; input [1:0] kind; input x0; input [63:0] a; input [11:0] r; input [4:0] ui;
 input [7:0] evl; input [7:0] evt;
 begin
  @(negedge clk); vset_valid=1; vset_kind=kind; rs1_x0=x0; rs1=a; rs2=r; uimm=ui;
  @(posedge clk); #2; vset_valid=0;
  if(vl!==evl || rd_value[7:0]!==evl || vtype_value[7:0]!==evt) begin
    $display("FAIL vset kind=%0d vl=%0d rd=%0d vt=%h exp vl=%0d vt=%h",kind,vl,rd_value[7:0],vtype_value[7:0],evl,evt);
    errors=errors+1;
  end
 end
endtask
initial begin
 clk=0;cpurst_b=0;vset_valid=0;vset_kind=0;rs1_x0=0;rs1=0;rs2=0;uimm=0;errors=0;
 repeat(3) @(posedge clk); cpurst_b=1; repeat(2) @(posedge clk);
 do_vset(2'd0,1'b0,64'd5,12'h010,5'd0,8'd3,8'h10); // e32,m1, AVL5 -> ceil(5/2)=3
 do_vset(2'd2,1'b0,64'd0,12'h000,5'd3,8'd3,8'h00); // vsetivli e8,m1 uimm3
 do_vset(2'd1,1'b1,64'hdead,12'h000,5'd0,8'd16,8'h00); // x0 -> VLMAX e8,m1
 do_vset(2'd0,1'b0,64'd5,12'h004,5'd0,8'd0,8'h00); // reserved -> vill/vl0
 if(errors==0) $display("PASS: aq_rvv_cp0_vset_exec (P2g-3d-2e)");
 else $display("FAIL: aq_rvv_cp0_vset_exec %0d errors",errors);
 $finish;
end
always #5 clk=~clk;
endmodule
