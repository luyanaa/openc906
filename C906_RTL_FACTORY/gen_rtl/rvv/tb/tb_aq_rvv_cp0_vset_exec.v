`timescale 1ns/1ps
module tb_aq_rvv_cp0_vset_exec;
reg clk,cpurst_b,vset_valid; reg [1:0] vset_kind; reg rs1_is_x0,rd_is_x0;
reg [63:0] avl_value,requested_vtype; reg [4:0] uimm;
reg vstart_we,vxrm_we,vxsat_we,vcsr_we; reg [6:0] vstart_data; reg [63:0] csr_wdata;
wire vset_vld; wire [63:0] rd_value,vtype_value; wire vill; wire [2:0] vsew,vlmul;
wire [7:0] vl,vlmax; wire [6:0] vstart; wire vtype_illegal; wire [1:0] vxrm; wire vxsat;
integer errors;
aq_rvv_cp0_vset_exec dut(
 .cpurst_b(cpurst_b),.rvv_clk(clk),.vset_valid(vset_valid),
 .vset_kind(vset_kind),.rs1_is_x0(rs1_is_x0),.rd_is_x0(rd_is_x0),
 .avl_value(avl_value),.requested_vtype(requested_vtype),.uimm(uimm),
 .vstart_we(vstart_we),.vstart_data(vstart_data),
 .vl_we(1'b0),.vl_data(8'b0),
 .vxrm_we(vxrm_we),.vxsat_we(vxsat_we),.vcsr_we(vcsr_we),.csr_wdata(csr_wdata),
 .vset_vld(vset_vld),.rd_value(rd_value),.vtype_value(vtype_value),.vill(vill),
 .vsew(vsew),.vlmul(vlmul),.vl(vl),.vlmax(vlmax),.vstart(vstart),
 .vtype_illegal(vtype_illegal),.vxrm(vxrm),.vxsat(vxsat));
task do_vset; input [1:0] kind; input x0; input rd0; input [63:0] a;
             input [63:0] vt; input [4:0] ui; input [7:0] evl; input [7:0] evt;
 begin
  @(negedge clk); vset_valid=1; vset_kind=kind; rs1_is_x0=x0; rd_is_x0=rd0;
  avl_value=a; requested_vtype=vt; uimm=ui;
  @(posedge clk); #2; vset_valid=0;
  if(vl!==evl || rd_value[7:0]!==evl || vtype_value[7:0]!==evt) begin
    $display("FAIL vset kind=%0d vl=%0d rd=%0d vt=%h exp vl=%0d vt=%h",
             kind,vl,rd_value[7:0],vtype_value[7:0],evl,evt);
    errors=errors+1;
  end
 end
endtask
initial begin
 clk=0;cpurst_b=0;vset_valid=0;vset_kind=0;rs1_is_x0=0;rd_is_x0=0;
 avl_value=0;requested_vtype=0;uimm=0;errors=0;
 vstart_we=0;vxrm_we=0;vxsat_we=0;vcsr_we=0;vstart_data=0;csr_wdata=0;
 repeat(3) @(posedge clk); cpurst_b=1; repeat(2) @(posedge clk);
 do_vset(2'd0,1'b0,1'b0,64'd5,64'h010,5'd0,8'd3,8'h10);
 do_vset(2'd2,1'b0,1'b0,64'd0,64'h000,5'd3,8'd3,8'h00);
 do_vset(2'd1,1'b1,1'b0,64'hdead,64'h000,5'd0,8'd16,8'h00);
 do_vset(2'd1,1'b1,1'b1,64'hdead,64'h000,5'd0,8'd16,8'h00);
 do_vset(2'd1,1'b1,1'b1,64'hdead,64'h010,5'd0,8'd0,8'h00);
 do_vset(2'd0,1'b0,1'b0,64'd5,64'h0000_0000_0000_0100,5'd0,8'd0,8'h00);
 // M6: vsetvli rs1=x0/rd=x0 table and vsetivli uimm
 do_vset(2'd0,1'b1,1'b0,64'hdead,64'h000,5'd0,8'd16,8'h00); // VLMAX=16
 do_vset(2'd0,1'b0,1'b0,64'd5,64'h000,5'd0,8'd5,8'h00);
 do_vset(2'd0,1'b1,1'b1,64'hdead,64'h000,5'd0,8'd5,8'h00);  // keep vl=5
 do_vset(2'd0,1'b1,1'b1,64'hdead,64'h010,5'd0,8'd0,8'h00);  // reserved -> vill
 do_vset(2'd2,1'b1,1'b0,64'd0,64'h000,5'd5,8'd5,8'h00);     // uimm=5

 // vstart/VXRM/VXSAT/VCSR share the same CSR state
 @(negedge clk); vstart_we=1; vstart_data=7'h2a;
 @(posedge clk); #2; vstart_we=0;
 if(vstart!==7'h2a) begin $display("FAIL vstart write %h",vstart); errors=errors+1; end
 @(negedge clk); vxrm_we=1; csr_wdata=64'd2;
 @(posedge clk); #2; vxrm_we=0;
 if(vxrm!==2'd2) begin $display("FAIL vxrm write %0d",vxrm); errors=errors+1; end
 @(negedge clk); vxsat_we=1; csr_wdata=64'd1;
 @(posedge clk); #2; vxsat_we=0;
 if(vxsat!==1'b1) begin $display("FAIL vxsat write %b",vxsat); errors=errors+1; end
 @(negedge clk); vcsr_we=1; csr_wdata=64'h7;
 @(posedge clk); #2; vcsr_we=0;
 if(vxrm!==2'd3 || vxsat!==1'b1) begin
   $display("FAIL vcsr write vxrm=%0d vxsat=%b",vxrm,vxsat); errors=errors+1;
 end
 // M6: simultaneous vstart data and other CSR write keep separate data paths
 @(negedge clk); vstart_we=1; vstart_data=7'h2a;
                 vxrm_we=1; csr_wdata=64'd2;
 @(posedge clk); #2; vstart_we=0; vxrm_we=0;
 if(vstart!==7'h2a || vxrm!==2'd2) begin
   $display("FAIL simultaneous vstart/vxrm vstart=%h vxrm=%0d",vstart,vxrm);
   errors=errors+1;
 end
 @(negedge clk); vstart_we=1; vstart_data=7'h15;
                 vcsr_we=1; csr_wdata=64'h5;
 @(posedge clk); #2; vstart_we=0; vcsr_we=0;
 if(vstart!==7'h15 || vxrm!==2'd2 || vxsat!==1'b1) begin
   $display("FAIL simultaneous vstart/vcsr vstart=%h vxrm=%0d vxsat=%b",
            vstart,vxrm,vxsat);
   errors=errors+1;
 end
 if(errors==0) $display("PASS: aq_rvv_cp0_vset_exec AVL/rd/XLEN-vtype");
 else $display("FAIL: aq_rvv_cp0_vset_exec %0d errors",errors);
 $finish;
end
always #5 clk=~clk;
endmodule
