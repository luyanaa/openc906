`timescale 1ns/1ps
module tb_aq_rvv_vec_scoreboard;
reg clk,cpurst_b,flush,issue_valid,complete_valid;
reg [4:0] issue_vd; reg [2:0] issue_vlmul;
wire issue_ok,busy; wire [4:0] active_vd; wire [2:0] active_vlmul;
integer errors;
aq_rvv_vec_scoreboard dut(.rvv_clk(clk),.cpurst_b(cpurst_b),.flush(flush),
 .issue_valid(issue_valid),.issue_vd(issue_vd),.issue_vlmul(issue_vlmul),
 .complete_valid(complete_valid),.issue_ok(issue_ok),.busy(busy),
 .active_vd(active_vd),.active_vlmul(active_vlmul));
always #5 clk=~clk;
initial begin
  clk=0;cpurst_b=0;flush=0;issue_valid=0;complete_valid=0;issue_vd=0;issue_vlmul=0;errors=0;
  repeat(3) @(posedge clk); cpurst_b=1; repeat(2) @(posedge clk); #1;
  if (!issue_ok || busy) begin $display("FAIL idle"); errors=errors+1; end
  @(negedge clk); issue_valid=1; issue_vd=5'd4; issue_vlmul=3'd1;
  @(posedge clk); #1; issue_valid=0;
  if (issue_ok || !busy || active_vd!==5'd4 || active_vlmul!==3'd1) begin
    $display("FAIL issue active=%0d busy=%b vd=%0d lm=%0d",active_vd,busy,active_vd,active_vlmul); errors=errors+1;
  end
  @(negedge clk); complete_valid=1;
  @(posedge clk); #1; complete_valid=0;
  if (!issue_ok || busy) begin $display("FAIL complete"); errors=errors+1; end
  if(errors==0) $display("PASS: aq_rvv_vec_scoreboard (P2g-3d-2d)");
  else $display("FAIL: aq_rvv_vec_scoreboard %0d errors",errors);
  $finish;
end
endmodule
