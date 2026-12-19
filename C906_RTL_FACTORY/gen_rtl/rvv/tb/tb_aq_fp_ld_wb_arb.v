`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_fp_ld_wb_arb unit test -- the FP load response presenter (F5, 2du)
//
// The presentation contract, checked cycle by cycle with hand-computed
// expectations rather than a mirror model:
//
//   pass-through  with the skid empty and the legacy forward idle, a
//                 response presents in its own DA cycle (fwd = the
//                 pulse), and the registered wb carries the identical
//                 value the next cycle -- the legacy chain's 0-cycle
//                 latency, aq_vlsu_lsu_if.v:1122 -> rbus sel[5];
//   hold          under the legacy forward nothing presents; the pulse
//                 queues, hold_busy rises the cycle after the capture
//                 (it is combinational on the count), and the head
//                 presents on the first idle cycle, in arrival order;
//   fill/drain    the FIFO arithmetic up to the depth (16), including
//                 the enqueue that shares a cycle with the head's
//                 dequeue at a full skid;
//   deep-stress   eleven and twelve held responses (the structural
//                 ceiling is eleven; depth 16 keeps overflow unreachable);
//   back-to-back  two responses on consecutive idle cycles both pass
//                 through (a pass never enqueues, so the skid stays
//                 empty at the unblocked rate).
//
// The overflow tripwire is deliberately not driven: it is the $fatal
// safety net (the aq_rvv_vpu_rtu_arb precedent) -- firing it would
// end the sim, and the run fails by construction when it ever fires
// on real stimulus.
//------------------------------------------------------------------------------
module tb_aq_fp_ld_wb_arb;
reg clk, rst_b;
reg resp_vld, vpu_fwd_vld;
reg [63:0] resp_data;
reg [4:0] resp_reg;
wire fwd_vld;
wire [63:0] fwd_data;
wire [4:0] fwd_reg;
wire wb_vld;
wire [63:0] wb_data;
wire [4:0] wb_reg;
wire hold_busy;

integer errors, checks, cycles;
integer i;
reg [63:0] t_data;
reg [4:0]  t_reg;

aq_fp_ld_wb_arb dut(
    .forever_cpuclk(clk), .cpurst_b(rst_b),
    .resp_vld(resp_vld), .resp_data(resp_data), .resp_reg(resp_reg),
    .vpu_fwd_vld(vpu_fwd_vld),
    .fwd_vld(fwd_vld), .fwd_data(fwd_data), .fwd_reg(fwd_reg),
    .wb_vld(wb_vld), .wb_data(wb_data), .wb_reg(wb_reg),
    .hold_busy(hold_busy));

always #5 clk = ~clk;

// the wb registers must carry, this cycle, whatever fwd presented
// last cycle -- the tb records it after each cycle's checks
reg        exp_wb_vld;
reg [63:0] exp_wb_data;
reg [4:0]  exp_wb_reg;

task cyc;
  input        d_resp_vld;
  input [63:0] d_resp_data;
  input [4:0]  d_resp_reg;
  input        d_vpu_fwd;
  input        e_fwd_vld;       // expected combinational presentation
  input [63:0] e_fwd_data;
  input [4:0]  e_fwd_reg;
  input        e_hold;          // expected hold_busy (count != 0)
  begin
    resp_vld    = d_resp_vld;
    resp_data   = d_resp_data;
    resp_reg    = d_resp_reg;
    vpu_fwd_vld = d_vpu_fwd;
    #1;
    checks = checks + 1;
    if (fwd_vld !== e_fwd_vld) begin
      errors = errors + 1;
      $display("ERROR cyc%0d: fwd_vld %b expected %b", cycles, fwd_vld, e_fwd_vld);
    end
    if (e_fwd_vld && (fwd_data !== e_fwd_data || fwd_reg !== e_fwd_reg)) begin
      errors = errors + 1;
      $display("ERROR cyc%0d: fwd %h/%0d expected %h/%0d",
               cycles, fwd_data, fwd_reg, e_fwd_data, e_fwd_reg);
    end
    if (hold_busy !== e_hold) begin
      errors = errors + 1;
      $display("ERROR cyc%0d: hold_busy %b expected %b", cycles, hold_busy, e_hold);
    end
    if (wb_vld !== exp_wb_vld) begin
      errors = errors + 1;
      $display("ERROR cyc%0d: wb_vld %b expected %b", cycles, wb_vld, exp_wb_vld);
    end
    if (exp_wb_vld && (wb_data !== exp_wb_data || wb_reg !== exp_wb_reg)) begin
      errors = errors + 1;
      $display("ERROR cyc%0d: wb %h/%0d expected %h/%0d",
               cycles, wb_data, wb_reg, exp_wb_data, exp_wb_reg);
    end
    // what the DUT registers at this edge is the cycle's presentation
    exp_wb_vld  = fwd_vld;
    exp_wb_data = fwd_data;
    exp_wb_reg  = fwd_reg;
    @(posedge clk);
    #1;
    cycles = cycles + 1;
  end
endtask

initial begin
  clk = 0; rst_b = 0;
  resp_vld = 0; resp_data = 64'b0; resp_reg = 5'b0; vpu_fwd_vld = 0;
  errors = 0; checks = 0; cycles = 0;
  exp_wb_vld = 0; exp_wb_data = 64'b0; exp_wb_reg = 5'b0;
  repeat (3) @(posedge clk);
  #1 rst_b = 1;

  // ---- pass-through: fwd in the pulse cycle, wb one cycle later
  cyc(1, 64'h1111_0000_0000_aaaa, 5'd3, 0, 1, 64'h1111_0000_0000_aaaa, 5'd3, 0);
  cyc(0, 64'b0, 5'b0, 0, 0, 64'b0, 5'b0, 0);

  // ---- hold under contention, then present on the first idle cycle
  // capture (cnt 0->1): nothing presents, hold still low this cycle
  cyc(1, 64'h2222_0000_0000_bbbb, 5'd4, 1, 0, 64'b0, 5'b0, 0);
  cyc(0, 64'b0, 5'b0, 1, 0, 64'b0, 5'b0, 1);
  // idle: the head presents; the count clears only at the edge
  cyc(0, 64'b0, 5'b0, 0, 1, 64'h2222_0000_0000_bbbb, 5'd4, 1);
  cyc(0, 64'b0, 5'b0, 0, 0, 64'b0, 5'b0, 0);

  // ---- two queued under contention present in arrival order
  cyc(1, 64'h3333_0000_0000_cccc, 5'd5, 1, 0, 64'b0, 5'b0, 0);
  cyc(1, 64'h4444_0000_0000_dddd, 5'd6, 1, 0, 64'b0, 5'b0, 1);
  cyc(0, 64'b0, 5'b0, 0, 1, 64'h3333_0000_0000_cccc, 5'd5, 1);
  cyc(0, 64'b0, 5'b0, 0, 1, 64'h4444_0000_0000_dddd, 5'd6, 1);
  cyc(0, 64'b0, 5'b0, 0, 0, 64'b0, 5'b0, 0);

  // ---- fill to the depth, then drain with an enqueue that shares
  //      the head's dequeue cycle (wr_idx = cnt - deq)
  cyc(1, 64'h5555_0000_0000_eeee, 5'd7,  1, 0, 64'b0, 5'b0, 0);
  cyc(1, 64'h6666_0000_0000_ffff, 5'd8,  1, 0, 64'b0, 5'b0, 1);
  cyc(1, 64'h7777_0000_0000_1111, 5'd9,  1, 0, 64'b0, 5'b0, 1);
  cyc(1, 64'h8888_0000_0000_2222, 5'd10, 1, 0, 64'b0, 5'b0, 1);
  // full (cnt=4): the head drains on the first idle cycle
  cyc(0, 64'b0, 5'b0, 0, 1, 64'h5555_0000_0000_eeee, 5'd7,  1);
  // the new pulse queues behind the shifting head: order preserved
  cyc(1, 64'h9999_0000_0000_3333, 5'd11, 0, 1, 64'h6666_0000_0000_ffff, 5'd8,  1);
  cyc(0, 64'b0, 5'b0, 0, 1, 64'h7777_0000_0000_1111, 5'd9,  1);
  cyc(0, 64'b0, 5'b0, 0, 1, 64'h8888_0000_0000_2222, 5'd10, 1);
  cyc(0, 64'b0, 5'b0, 0, 1, 64'h9999_0000_0000_3333, 5'd11, 1);
  cyc(0, 64'b0, 5'b0, 0, 0, 64'b0, 5'b0, 0);

  // ---- the near-overflow corner: a full skid whose head dequeues in
  //      the same cycle a fifth pulse arrives -- accept, no tripwire
  cyc(1, 64'haaaa_0000_0000_4444, 5'd12, 1, 0, 64'b0, 5'b0, 0);
  cyc(1, 64'hbbbb_0000_0000_5555, 5'd13, 1, 0, 64'b0, 5'b0, 1);
  cyc(1, 64'hcccc_0000_0000_6666, 5'd14, 1, 0, 64'b0, 5'b0, 1);
  cyc(1, 64'hdddd_0000_0000_7777, 5'd15, 1, 0, 64'b0, 5'b0, 1);
  // cnt=4, idle: head out, fifth in at the tail, count holds at four
  cyc(1, 64'heeee_0000_0000_8888, 5'd16, 0, 1, 64'haaaa_0000_0000_4444, 5'd12, 1);
  cyc(0, 64'b0, 5'b0, 0, 1, 64'hbbbb_0000_0000_5555, 5'd13, 1);
  cyc(0, 64'b0, 5'b0, 0, 1, 64'hcccc_0000_0000_6666, 5'd14, 1);
  cyc(0, 64'b0, 5'b0, 0, 1, 64'hdddd_0000_0000_7777, 5'd15, 1);
  cyc(0, 64'b0, 5'b0, 0, 1, 64'heeee_0000_0000_8888, 5'd16, 1);
  cyc(0, 64'b0, 5'b0, 0, 0, 64'b0, 5'b0, 0);

  // ---- deep stress: the structural ceiling is eleven held responses
  //      (two create-window, eight LFB, one DC); twelve queued responses
  //      must fit and drain in order without tripping the overflow net
  for (i = 0; i < 12; i = i + 1) begin
    t_data = 64'hd000_0000_0000_0000 + i;
    t_reg  = i[4:0] + 5'd3;
    cyc(1, t_data, t_reg, 1, 0, 64'b0, 5'b0, (i == 0) ? 1'b0 : 1'b1);
  end
  for (i = 0; i < 12; i = i + 1) begin
    t_data = 64'hd000_0000_0000_0000 + i;
    t_reg  = i[4:0] + 5'd3;
    cyc(0, 64'b0, 5'b0, 0, 1, t_data, t_reg, 1);
  end
  cyc(0, 64'b0, 5'b0, 0, 0, 64'b0, 5'b0, 0);

  // ---- back-to-back pass-throughs: a pass never enqueues, so the
  //      unblocked rate is one presentation per cycle, skid stays empty
  cyc(1, 64'hf000_0000_0000_9999, 5'd17, 0, 1, 64'hf000_0000_0000_9999, 5'd17, 0);
  cyc(1, 64'hf111_0000_0000_aaaa, 5'd18, 0, 1, 64'hf111_0000_0000_aaaa, 5'd18, 0);
  cyc(0, 64'b0, 5'b0, 0, 0, 64'b0, 5'b0, 0);

  // ---- a held response survives an arbitrarily long contention
  //      streak and still presents in order afterwards
  cyc(1, 64'hf222_0000_0000_bbbb, 5'd19, 1, 0, 64'b0, 5'b0, 0);
  repeat (6) cyc(0, 64'b0, 5'b0, 1, 0, 64'b0, 5'b0, 1);
  cyc(0, 64'b0, 5'b0, 0, 1, 64'hf222_0000_0000_bbbb, 5'd19, 1);
  cyc(0, 64'b0, 5'b0, 0, 0, 64'b0, 5'b0, 0);

  if (errors == 0)
    $display("PASS: aq_fp_ld_wb_arb (%0d cycles, %0d checks)", cycles, checks);
  else begin
    $display("FAIL: aq_fp_ld_wb_arb -- %0d errors in %0d checks", errors, checks);
    $finish;
  end
  $finish;
end

endmodule
