`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_fp_lsu_adapter unit test -- P0 full backpressure and ordering
//
// The scalar FP store operand queue: four slots, in-order; the full flag is
// exported so the integrated core adds it to vpu_vidu_vex1_fp_stall and the
// VIDU cannot dispatch a fifth fill while full.  Checks:
//   * four fills queue in order, full rises only at cnt==4;
//   * a full queue with a simultaneous consume accepts the new fill at the
//     tail and keeps the head ordering (legal corner);
//   * drain presents every operand in arrival order and full falls;
//   * flush empties the queue and clears full.
// The fill&full&!consume tripwire is intentionally not driven (it is the
// safety net for a path that bypasses the VIDU stall).
//------------------------------------------------------------------------------
module tb_aq_fp_lsu_adapter;
reg clk, rst_b, flush;
reg fill;
reg [63:0] fill_data;
reg [4:0]  fill_reg;
reg        grant;
wire vld;
wire [63:0] wdata;
wire [4:0]  src2;
wire full;

integer errors, checks, cycles;

aq_fp_lsu_adapter dut(
    .forever_cpuclk(clk), .cpurst_b(rst_b), .flush(flush),
    .vidu_fp_st_operand_vld(fill),
    .vidu_fp_st_operand_data(fill_data),
    .vidu_fp_st_operand_reg(fill_reg),
    .vidu_fp_st_operand_rdy(1'b1),
    .fp_lsu_data_vld(vld),
    .fp_lsu_wdata(wdata),
    .fp_lsu_src2_reg(src2),
    .fp_lsu_data_grant(grant),
    .fp_lsu_full(full));

always #5 clk = ~clk;

task cyc;
  input        d_fill;
  input [63:0] d_data;
  input [4:0]  d_reg;
  input        d_grant;
  input        d_flush;
  input        e_vld;
  input [63:0] e_data;
  input [4:0]  e_reg;
  input        e_full;
  begin
    fill = d_fill; fill_data = d_data; fill_reg = d_reg;
    grant = d_grant; flush = d_flush;
    #1;
    checks = checks + 1;
    if (vld !== e_vld) begin
      errors = errors + 1;
      $display("ERROR cyc%0d: vld %b expected %b", cycles, vld, e_vld);
    end
    if (e_vld && (wdata !== e_data || src2 !== e_reg)) begin
      errors = errors + 1;
      $display("ERROR cyc%0d: head %h/%0d expected %h/%0d",
               cycles, wdata, src2, e_data, e_reg);
    end
    if (full !== e_full) begin
      errors = errors + 1;
      $display("ERROR cyc%0d: full %b expected %b", cycles, full, e_full);
    end
    @(posedge clk);
    #1;
    cycles = cycles + 1;
  end
endtask

initial begin
  clk = 0; rst_b = 0; flush = 0; fill = 0; grant = 0;
  fill_data = 64'b0; fill_reg = 5'b0;
  errors = 0; checks = 0; cycles = 0;
  repeat (3) @(posedge clk);
  #1 rst_b = 1;

  // fill four slots while the DC holds the grant low
  cyc(1, 64'h1111_0000_0000_0001, 5'd1, 0, 0, 0, 64'b0, 5'b0, 0);
  cyc(1, 64'h2222_0000_0000_0002, 5'd2, 0, 0, 1, 64'h1111_0000_0000_0001, 5'd1, 0);
  cyc(1, 64'h3333_0000_0000_0003, 5'd3, 0, 0, 1, 64'h1111_0000_0000_0001, 5'd1, 0);
  cyc(1, 64'h4444_0000_0000_0004, 5'd4, 0, 0, 1, 64'h1111_0000_0000_0001, 5'd1, 0);
  // now cnt==4: full high, head still slot 1
  cyc(0, 64'b0, 5'b0, 0, 0, 1, 64'h1111_0000_0000_0001, 5'd1, 1);
  // full + simultaneous consume + fill: head leaves, new item joins tail
  cyc(1, 64'h5555_0000_0000_0005, 5'd5, 1, 0, 1, 64'h1111_0000_0000_0001, 5'd1, 1);
  // drain in order: 2,3,4,5; full stays high on the first drain cycle
  cyc(0, 64'b0, 5'b0, 1, 0, 1, 64'h2222_0000_0000_0002, 5'd2, 1);
  cyc(0, 64'b0, 5'b0, 1, 0, 1, 64'h3333_0000_0000_0003, 5'd3, 0);
  cyc(0, 64'b0, 5'b0, 1, 0, 1, 64'h4444_0000_0000_0004, 5'd4, 0);
  cyc(0, 64'b0, 5'b0, 1, 0, 1, 64'h5555_0000_0000_0005, 5'd5, 0);
  cyc(0, 64'b0, 5'b0, 0, 0, 0, 64'b0, 5'b0, 0);

  // flush drops unconsumed operands and clears full
  cyc(1, 64'h6666_0000_0000_0006, 5'd6, 0, 0, 0, 64'b0, 5'b0, 0);
  cyc(1, 64'h7777_0000_0000_0007, 5'd7, 0, 0, 1, 64'h6666_0000_0000_0006, 5'd6, 0);
  cyc(0, 64'b0, 5'b0, 0, 1, 1, 64'h6666_0000_0000_0006, 5'd6, 0);
  cyc(0, 64'b0, 5'b0, 0, 0, 0, 64'b0, 5'b0, 0);

  if (errors == 0)
    $display("PASS: aq_fp_lsu_adapter (%0d cycles, %0d checks)", cycles, checks);
  else
    $display("FAIL: aq_fp_lsu_adapter -- %0d errors in %0d checks", errors, checks);
  $finish;
end
endmodule
