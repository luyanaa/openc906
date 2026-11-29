`timescale 1ns/1ps
module tb_aq_rvv_mem_unit;
reg clk, rst_b, issue;
reg [31:0] inst;
reg [63:0] base;
reg [7:0] vl;
reg [6:0] vstart;
reg [2:0] sew, vlmul;
wire busy, done, trap;
wire [3:0] rf_we, rf_rd_en;
wire [23:0] rf_wr_row, rf_rd_row;
wire [255:0] rf_wr_data;
reg [255:0] rf_rd_data;
wire mem_req, mem_we;
wire [39:0] mem_addr;
wire [63:0] mem_wdata;
wire [7:0] mem_wstrb;
reg mem_ready, mem_rvalid;
reg [63:0] mem_rdata;
reg [63:0] mem [0:4095];
reg [63:0] cap [0:15];
reg done_seen;
integer capn, errors, i;

always #5 clk = ~clk;

aq_rvv_mem_unit dut(
 .rvv_clk(clk), .cpurst_b(rst_b), .flush(1'b0), .issue(issue),
 .inst(inst), .base(base), .vl(vl), .vstart(vstart), .sew(sew), .vlmul(vlmul),
 .busy(busy), .done(done), .trap(trap),
 .rf_we(rf_we), .rf_wr_row(rf_wr_row), .rf_wr_data(rf_wr_data),
 .rf_rd_en(rf_rd_en), .rf_rd_row(rf_rd_row), .rf_rd_data(rf_rd_data),
 .mem_req(mem_req), .mem_we(mem_we), .mem_addr(mem_addr),
 .mem_wdata(mem_wdata), .mem_wstrb(mem_wstrb),
 .mem_ready(mem_ready), .mem_rdata(mem_rdata), .mem_rvalid(mem_rvalid));

always @(posedge clk) begin
  if (mem_req) $display("REQ t=%0t we=%b addr=%h rv=%b rd=%h",$time,mem_we,mem_addr,mem_rvalid,mem_rdata);
  if (rf_we != 0) $display("RFW t=%0t we=%h row=%h data=%h",$time,rf_we,rf_wr_row,rf_wr_data);
  mem_rvalid <= 1'b0;
  if (mem_req) begin
    if (mem_we) begin
      if (mem_wstrb != 0) mem[mem_addr[15:3]] <= mem_wdata;
      mem_ready <= 1'b1;
    end
    else begin
      mem_rdata <= mem[mem_addr[15:3]];
      mem_rvalid <= 1'b1;
      mem_ready <= 1'b1;
    end
  end
  else begin
    mem_ready <= 1'b0;
  end
  if (rf_we != 0) begin
    integer bb;
    for (bb=0; bb<4; bb=bb+1)
      if (rf_we[bb]) cap[capn] <= rf_wr_data[bb*64 +: 64];
    capn <= capn + 1;
  end
  if (done) done_seen <= 1;
  if (rst_b === 1'b0) done_seen <= 1'b0;
end

initial begin
  clk=0; rst_b=0; issue=0; inst=0; base=0; vl=0; vstart=0; sew=2; vlmul=0;
  rf_rd_data = {4{64'hA5A5_0123_4567_89AB}}; capn=0; errors=0;
  mem_ready=0; mem_rvalid=0; mem_rdata=0;
  for (i=0;i<4096;i=i+1) mem[i]=0;
  mem[16'h1000>>3] = 64'h0000_0002_0000_0001;
  mem[16'h1008>>3] = 64'h0000_0004_0000_0003;
  mem[16'h1010>>3] = 64'h0000_0014_0000_000A;
  mem[16'h1018>>3] = 64'h0000_0028_0000_001E;
  repeat(3) @(posedge clk); rst_b=1; repeat(2) @(posedge clk); done_seen=0;

  // load four e32 elements from 0x1000
  @(negedge clk); inst=32'h02056087; base=64'h1000; vl=8'd4; vstart=0; issue=1;
  @(posedge clk); #1; issue=0;
  for (i=0;i<30 && !done_seen;i=i+1) @(posedge clk);
  #1;
  if (!done_seen || capn != 2) begin
    $display("FAIL load done=%b capn=%0d state=%0d beat=%0d nbeats=%0d mrq=%b mrv=%b",done,capn,dut.state,dut.beat,dut.nbeats,mem_req,mem_rvalid); errors=errors+1;
  end
  for (i=0;i<capn;i=i+1) $display("load cap[%0d]=%h",i,cap[i]);

  // store four e32 elements to 0x2000, RF read value is the constant
  capn=0; done_seen=0;
  @(negedge clk); inst=32'h0205E1A7; base=64'h2000; vl=8'd4; vstart=0; issue=1;
  @(posedge clk); #1; issue=0;
  for (i=0;i<30 && !done_seen;i=i+1) @(posedge clk);
  #1;
  $display("store mem[0x2000]=%h mem[0x2008]=%h", mem[16'h2000>>3], mem[16'h2008>>3]);
  if (mem[16'h2000>>3] !== 64'hA5A5_0123_4567_89AB ||
      mem[16'h2008>>3] !== 64'hA5A5_0123_4567_89AB) begin
    $display("FAIL store"); errors=errors+1;
  end

  $display("cap0=%h cap1=%h",cap[0],cap[1]);
  if (errors==0) $display("PASS: aq_rvv_mem_unit unit-stride e32");
  else $display("FAIL: aq_rvv_mem_unit %0d errors",errors);
  $finish;
end
endmodule
