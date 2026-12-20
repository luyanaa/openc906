`timescale 1ns/1ps
module tb_aq_rvv_vset_handoff;
reg clk,cpurst_b;
reg vset_valid; reg [1:0] vset_kind; reg rs1_is_x0,rd_is_x0;
reg [63:0] avl_value,requested_vtype; reg [7:0] current_vl,current_vlmax; reg [4:0] uimm;
wire vset_vld,vset_keep_vl,avl_x0,imm_vld; wire [4:0] uimm_o; wire [63:0] avl,vtype;
wire [63:0] rvv_vtype_value, rvv_vl_value;
wire [7:0] rvv_vl, rvv_vlmax;
wire rvv_vill;
integer errors;

aq_rvv_vset_handoff h(
  .vset_valid(vset_valid), .vset_kind(vset_kind),
  .rs1_is_x0(rs1_is_x0), .rd_is_x0(rd_is_x0),
  .avl_value(avl_value), .requested_vtype(requested_vtype),
  .current_vl(rvv_vl), .current_vlmax(rvv_vlmax), .uimm(uimm),
  .vset_vld(vset_vld), .vset_keep_vl(vset_keep_vl), .vset_avl_x0(avl_x0), .vset_imm_vld(imm_vld),
  .vset_uimm(uimm_o), .vset_avl(avl), .vset_vtype(vtype));

aq_rvv_csr csr(
  .cpurst_b(cpurst_b), .rvv_clk(clk), .vset_vld(vset_vld),
  .vset_keep_vl(vset_keep_vl),
  .vset_avl_x0(avl_x0), .vset_imm_vld(imm_vld), .vset_uimm(uimm_o),
  .vset_avl(avl), .vset_vtype(vtype),
  .csr_vstart_we(1'b0), .csr_vstart_data(7'b0),
  .csr_vl_we(1'b0), .csr_vl_data(8'b0),
  .csr_vxrm_we(1'b0), .csr_vxsat_we(1'b0), .csr_vxsat_set(1'b0),
  .csr_vcsr_we(1'b0), .csr_wdata(64'b0),
  .rvv_vtype_value(rvv_vtype_value), .rvv_vill(rvv_vill),
  .rvv_vsew(), .rvv_vlmul(), .rvv_vta(), .rvv_vma(),
  .rvv_vl(rvv_vl), .rvv_vl_value(rvv_vl_value), .rvv_vlmax(rvv_vlmax),
  .rvv_vset_vl(), .rvv_vtype_illegal(), .rvv_vstart(),
  .rvv_vstart_eq_0(), .rvv_vxrm(), .rvv_vxsat(), .rvv_vlenb_value());

task do_vset; input [1:0] kind; input x0; input rd0; input [63:0] a;
             input [63:0] vt; input [4:0] ui; input [7:0] evt; input [7:0] evl;
  begin
    @(negedge clk); vset_valid=1; vset_kind=kind; rs1_is_x0=x0; rd_is_x0=rd0;
    avl_value=a; requested_vtype=vt; uimm=ui; current_vl=rvv_vl; current_vlmax=rvv_vlmax;
    @(posedge clk); #2; vset_valid=0;
    if (rvv_vtype_value[7:0] !== evt || rvv_vl !== evl) begin
      $display("FAIL handoff kind=%0d rs1x0=%b rdx0=%b vt=%h vl=%0d exp vt=%h vl=%0d",
               kind,rs1_is_x0,rd_is_x0,rvv_vtype_value,rvv_vl,evt,evl);
      errors=errors+1;
    end
  end
endtask

initial begin
  clk=0; cpurst_b=0; vset_valid=0; vset_kind=0; rs1_is_x0=0; rd_is_x0=0;
  avl_value=0; requested_vtype=0; current_vl=0; current_vlmax=0; uimm=0; errors=0;
  repeat(3) @(posedge clk); cpurst_b=1; repeat(2) @(posedge clk);
  // vsetvli e32,m1, AVL=5 -> VLMAX=4 -> VL=3
  do_vset(2'd0,1'b0,1'b0,64'd5,64'h010,5'd0,8'h10,8'd3);
  // vsetivli e8,m1, uimm=3
  do_vset(2'd2,1'b0,1'b0,64'd0,64'h000,5'd3,8'h00,8'd3);
  // vsetvl rs1=x0 rd!=x0 -> VLMAX for e8,m1
  do_vset(2'd1,1'b1,1'b0,64'hdead,64'h000,5'd0,8'h00,8'd16);
  // vsetvl rs1=x0 rd=x0 -> current VL (16), same vtype
  do_vset(2'd1,1'b1,1'b1,64'hdead,64'h000,5'd0,8'h00,8'd16);
  // vsetvl rs1=x0 rd=x0 with e32,m1 would change VLMAX 16->4;
  // that combination is reserved, so vill and VL=0.
  do_vset(2'd1,1'b1,1'b1,64'hdead,64'h010,5'd0,8'h00,8'd0);
  // reserved upper vtype bit -> vill, vl=0
  do_vset(2'd0,1'b0,1'b0,64'd5,64'h0000_0000_0000_0100,5'd0,8'h00,8'd0);
  // M6: vsetvli rs1=x0 uses the same AVL table as vsetvl.
  do_vset(2'd0,1'b1,1'b0,64'hdead,64'h000,5'd0,8'h00,8'd16); // rd!=x0 -> VLMAX
  do_vset(2'd0,1'b0,1'b0,64'd5,64'h000,5'd0,8'h00,8'd5);     // set vl=5
  do_vset(2'd0,1'b1,1'b1,64'hdead,64'h000,5'd0,8'h00,8'd5); // rd=x0 -> keep 5
  do_vset(2'd0,1'b1,1'b1,64'hdead,64'h010,5'd0,8'h00,8'd0); // VLMAX change -> vill
  // vsetivli ignores rs1 bits (uimm is the AVL even when rs1 field is zero)
  do_vset(2'd2,1'b1,1'b0,64'd0,64'h000,5'd5,8'h00,8'd5);
  if (errors==0) $display("PASS: aq_rvv_vset_handoff AVL/rd/XLEN-vtype");
  else $display("FAIL: aq_rvv_vset_handoff %0d errors", errors);
  $finish;
end
always #5 clk=~clk;
endmodule
