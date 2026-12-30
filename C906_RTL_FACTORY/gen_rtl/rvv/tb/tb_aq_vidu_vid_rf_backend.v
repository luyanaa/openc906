`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_vidu_vid_rf_backend unit test -- the swap interface over the
// scalar FP register file (F6, 2dv)
//
// The interface contract, checked cycle by cycle with hand-computed
// expectations:
//
//   reads   the three operand ports are combinational and
//           independent: each selects its own register in the
//           dispatch cycle;
//   through a register written this cycle reads the new value on
//           the same cycle -- the cell's write-through
//           (aq_vidu_vid_gpr_reg_fp.v:81,91) through the 32:1 mux;
//   hold    the write captures at the posedge ending the vld
//           cycle; vld=0 offers data and captures nothing;
//   one     the single write port's decode never disturbs another
//           register; f0 is an ordinary register (the case set:
//           f0 is not a zero register), f31 the top of the file;
//   last    two writes to one register, the second wins.
//
// A useful property of the file's design keeps the bench flat: the
// written register reads identically in its write cycle (through
// the cell) and one edge later (registered), so every step's
// expectation serves both the pre-edge and post-edge check -- the
// two checks differ only in which half of the contract produces
// the value.
//------------------------------------------------------------------------------

module tb_aq_vidu_vid_rf_backend;

reg           clk;
reg           cp0_idu_icg_en;
reg           cp0_yy_clk_en;
reg   [4 :0]  dp_gpr_fp_src0_reg;
reg   [4 :0]  dp_gpr_fp_src1_reg;
reg   [4 :0]  dp_gpr_fp_src2_reg;
reg           pad_yy_icg_scan_en;
reg   [63:0]  vpu_vidu_fp_wb_data;
reg   [4 :0]  vpu_vidu_fp_wb_reg;
reg           vpu_vidu_fp_wb_vld;
wire  [63:0]  gpr_fp_dp_src0_data;
wire  [63:0]  gpr_fp_dp_src1_data;
wire  [63:0]  gpr_fp_dp_src2_data;
reg   [3 :0]  vec_rf_rd_en;
reg   [23:0]  vec_rf_rd_row;
wire  [255:0] vec_rf_rd_data;
reg   [3 :0]  vec_rf_we;
reg   [23:0]  vec_rf_wr_row;
reg   [255:0] vec_rf_wr_data;
reg   [4 :0]  vec_fprd_addr;
wire  [63:0]  vec_fprd_data;

integer errors;
integer checks;
integer cycles;

aq_vidu_vid_rf_backend dut (
  .cp0_idu_icg_en      (cp0_idu_icg_en     ),
  .cp0_yy_clk_en       (cp0_yy_clk_en      ),
  .dp_gpr_fp_src0_reg  (dp_gpr_fp_src0_reg ),
  .dp_gpr_fp_src1_reg  (dp_gpr_fp_src1_reg ),
  .dp_gpr_fp_src2_reg  (dp_gpr_fp_src2_reg ),
  .forever_cpuclk      (clk                ),
  .gpr_fp_dp_src0_data (gpr_fp_dp_src0_data),
  .gpr_fp_dp_src1_data (gpr_fp_dp_src1_data),
  .gpr_fp_dp_src2_data (gpr_fp_dp_src2_data),
  .pad_yy_icg_scan_en  (pad_yy_icg_scan_en ),
  .vpu_vidu_fp_wb_data (vpu_vidu_fp_wb_data),
  .vpu_vidu_fp_wb_reg  (vpu_vidu_fp_wb_reg ),
  .vpu_vidu_fp_wb_vld  (vpu_vidu_fp_wb_vld ),
  .vec_fprd_addr       (vec_fprd_addr      ),
  .vec_fprd_data       (vec_fprd_data      ),
  .vec_rf_rd_en        (vec_rf_rd_en       ),
  .vec_rf_rd_row       (vec_rf_rd_row      ),
  .vec_rf_rd_data      (vec_rf_rd_data     ),
  .vec_rf_we           (vec_rf_we          ),
  .vec_rf_wr_row       (vec_rf_wr_row      ),
  .vec_rf_wr_data      (vec_rf_wr_data     )
);

initial clk = 1'b0;
always #5 clk = ~clk;

initial begin
  errors            = 0;
  checks            = 0;
  cycles            = 0;
  cp0_idu_icg_en    = 1'b1;
  cp0_yy_clk_en     = 1'b1;
  pad_yy_icg_scan_en = 1'b0;
  vpu_vidu_fp_wb_vld = 1'b0;
  vpu_vidu_fp_wb_reg = 5'd0;
  vpu_vidu_fp_wb_data = 64'd0;
  dp_gpr_fp_src0_reg = 5'd0;
  dp_gpr_fp_src1_reg = 5'd0;
  dp_gpr_fp_src2_reg = 5'd0;
  vec_rf_rd_en = 4'b0;
  vec_rf_rd_row = 24'b0;
  vec_rf_we = 4'b0;
  vec_rf_wr_row = 24'b0;
  vec_rf_wr_data = 256'b0;
  vec_fprd_addr = 5'd0;
end

task check3(input [63:0] e0, input [63:0] e1, input [63:0] e2);
  begin
    checks = checks + 1;
    if (gpr_fp_dp_src0_data !== e0) begin
      errors = errors + 1;
      $display("  src0 mismatch: got %h exp %h", gpr_fp_dp_src0_data, e0);
    end
    checks = checks + 1;
    if (gpr_fp_dp_src1_data !== e1) begin
      errors = errors + 1;
      $display("  src1 mismatch: got %h exp %h", gpr_fp_dp_src1_data, e1);
    end
    checks = checks + 1;
    if (gpr_fp_dp_src2_data !== e2) begin
      errors = errors + 1;
      $display("  src2 mismatch: got %h exp %h", gpr_fp_dp_src2_data, e2);
    end
  end
endtask

// One cycle: apply the write and the three read addresses at the
// negedge, check the combinational view (the write-through
// included) before the capturing edge, then the registered view
// after it -- same addresses, so the two checks differ only in
// which half of the read contract produces the value.
task step(input            w_vld,
          input      [4:0] w_reg,
          input     [63:0] w_data,
          input      [4:0] a0, input [63:0] e0,
          input      [4:0] a1, input [63:0] e1,
          input      [4:0] a2, input [63:0] e2);
  begin
    @(negedge clk);
    vpu_vidu_fp_wb_vld  = w_vld;
    vpu_vidu_fp_wb_reg  = w_reg;
    vpu_vidu_fp_wb_data = w_data;
    dp_gpr_fp_src0_reg  = a0;
    dp_gpr_fp_src1_reg  = a1;
    dp_gpr_fp_src2_reg  = a2;
    cycles = cycles + 1;
    #1 check3(e0, e1, e2);        // the write cycle's combinational view
    @(posedge clk);
    #1 check3(e0, e1, e2);        // the registered view, one edge later
  end
endtask

localparam [63:0] V0  = 64'h0f00_0000_0000_00f0;  // f0
localparam [63:0] VA  = 64'h1111_2222_3333_4444;  // f5
localparam [63:0] VB  = 64'haaaa_bbbb_cccc_dddd;  // f17
localparam [63:0] VC  = 64'hdead_beef_0000_cafe;  // f31
localparam [63:0] VD  = 64'h5555_6666_7777_8888;  // offered, never captured
localparam [63:0] VE  = 64'h9999_0000_1111_2222;  // f5, first write
localparam [63:0] VF  = 64'h3fff_8000_0000_0000;  // f5, last write wins
localparam [63:0] VH  = 64'habcd_ef01_2345_6789;  // f9
localparam [63:0] VH2 = 64'h7fff_0000_0000_0000;  // f9, second

initial begin
  // ---- f0 is an ordinary register: written, read back on all
  //      three ports, in the write cycle and one edge later
  step(1, 5'd0,  V0, 5'd0,  V0,  5'd0,  V0,  5'd0,  V0);

  // ---- write-through and the registered half, on a mid-file register
  step(1, 5'd5,  VA, 5'd5,  VA,  5'd5,  VA,  5'd5,  VA);

  // ---- the decode's edges: f17 and f31
  step(1, 5'd17, VB, 5'd17, VB,  5'd17, VB,  5'd17, VB);
  step(1, 5'd31, VC, 5'd31, VC,  5'd31, VC,  5'd31, VC);

  // ---- three independent muxes in one cycle, no write
  step(0, 5'd0,  64'b0, 5'd17, VB,  5'd31, VC,  5'd5,  VA);

  // ---- vld=0 offers data and captures nothing: f5 holds
  step(0, 5'd5,  VD, 5'd5,  VA,  5'd5,  VA,  5'd5,  VA);

  // ---- last-write-wins on f5
  step(1, 5'd5,  VE, 5'd5,  VE,  5'd5,  VE,  5'd5,  VE);
  step(1, 5'd5,  VF, 5'd5,  VF,  5'd5,  VF,  5'd5,  VF);
  step(0, 5'd0,  64'b0, 5'd5,  VF,  5'd5,  VF,  5'd5,  VF);

  // ---- two ports, different registers, one being written: the
  //      write never disturbs the other port's read
  step(1, 5'd9,  VH, 5'd9,  VH,  5'd5,  VF,  5'd9,  VH);

  // ---- the written register on two ports in its write cycle
  step(1, 5'd9,  VH2, 5'd9, VH2,  5'd9,  VH2, 5'd31, VC);

  // ---- the final state: every register kept its own value
  step(0, 5'd0,  64'b0, 5'd0,  V0,  5'd9,  VH2, 5'd5,  VF);

  if (errors == 0)
    $display("PASS: aq_vidu_vid_rf_backend (%0d cycles, %0d checks)", cycles, checks);
  else begin
    $display("FAIL: aq_vidu_vid_rf_backend -- %0d errors in %0d checks", errors, checks);
    $finish;
  end
  $finish;
end

endmodule
