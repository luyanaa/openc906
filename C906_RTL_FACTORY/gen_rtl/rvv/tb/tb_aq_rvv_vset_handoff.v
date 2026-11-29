`timescale 1ns/1ps
module tb_aq_rvv_vset_handoff;
reg clk,cpurst_b;
reg vset_valid; reg [1:0] vset_kind; reg rs1_x0; reg [63:0] rs1; reg [11:0] rs2; reg [4:0] uimm;
wire vset_vld,avl_x0,imm_vld; wire [4:0] uimm_o; wire [63:0] avl; wire [7:0] vtype;
wire [63:0] rvv_vtype_value, rvv_vl_value;
wire [7:0] rvv_vl;
wire rvv_vill;
integer errors;

aq_rvv_vset_handoff h(
  .vset_valid(vset_valid), .vset_kind(vset_kind), .rs1_x0(rs1_x0),
  .rs1(rs1), .rs2(rs2), .uimm(uimm), .vset_vld(vset_vld),
  .vset_avl_x0(avl_x0), .vset_imm_vld(imm_vld), .vset_uimm(uimm_o),
  .vset_avl(avl), .vset_vtype(vtype));

aq_rvv_csr csr(
  .cpurst_b(cpurst_b), .rvv_clk(clk), .vset_vld(vset_vld),
  .vset_avl_x0(avl_x0), .vset_imm_vld(imm_vld), .vset_uimm(uimm_o),
  .vset_avl(avl), .vset_vtype(vtype),
  .csr_vstart_we(1'b0), .csr_vxrm_we(1'b0), .csr_vxsat_we(1'b0),
  .csr_vcsr_we(1'b0), .csr_wdata(64'b0),
  .rvv_vtype_value(rvv_vtype_value), .rvv_vill(rvv_vill),
  .rvv_vsew(), .rvv_vlmul(), .rvv_vta(), .rvv_vma(),
  .rvv_vl(rvv_vl), .rvv_vl_value(rvv_vl_value), .rvv_vlmax(),
  .rvv_vset_vl(), .rvv_vtype_illegal(), .rvv_vstart(),
  .rvv_vstart_eq_0(), .rvv_vxrm(), .rvv_vxsat(), .rvv_vlenb_value());

task do_vset; input [1:0] kind; input x0; input [63:0] a; input [11:0] r;
             input [4:0] ui; input [7:0] evt; input [7:0] evl;
  begin
    @(negedge clk); vset_valid=1; vset_kind=kind; rs1_x0=x0; rs1=a; rs2=r; uimm=ui;
    @(posedge clk); #2; vset_valid=0;
    if (rvv_vtype_value[7:0] !== evt || rvv_vl !== evl) begin
      $display("FAIL handoff kind=%0d vt=%h vl=%0d exp vt=%h vl=%0d",kind,rvv_vtype_value,rvv_vl,evt,evl);
      errors=errors+1;
    end
  end
endtask

initial begin
  clk=0; cpurst_b=0; vset_valid=0; vset_kind=0; rs1_x0=0; rs1=0; rs2=0; uimm=0; errors=0;
  repeat(3) @(posedge clk); cpurst_b=1; repeat(2) @(posedge clk);
  // vsetvli e32,m1, avl=5
  do_vset(2'd0,1'b0,64'd5,12'h010,5'd0,8'h10,8'd3);
  // vsetivli e8,m1, uimm=3
  do_vset(2'd2,1'b0,64'd0,12'h000,5'd3,8'h00,8'd3);
  // vsetvl rs1=x0 -> VLMAX for e8,m1
  do_vset(2'd1,1'b1,64'hdead,12'h000,5'd0,8'h00,8'd16);
  // reserved vtype vlmul=100 -> vill, vl=0
  do_vset(2'd0,1'b0,64'd5,12'h004,5'd0,8'h00,8'd0);
  if (errors==0) $display("PASS: aq_rvv_vset_handoff (P2g-3b)");
  else $display("FAIL: aq_rvv_vset_handoff %0d errors", errors);
  $finish;
end
always #5 clk=~clk;
endmodule
