`timescale 1ns/1ps
`include "aq_rvv_cfig.h"

//------------------------------------------------------------------------------
// Unit testbench for aq_rvv_csr (RVV 1.0 vset semantics, VLEN=128)
//   - covers the three-way AVL rule, x0/imm AVL forms, LMUL 1/8..8,
//     reserved vtype -> vill, vstart clearing, vxrm/vxsat/vcsr writes
//------------------------------------------------------------------------------
module tb_aq_rvv_csr;

reg             cpurst_b;
reg             rvv_clk;
reg             vset_vld;
reg             vset_avl_x0;
reg             vset_imm_vld;
reg     [4 :0]  vset_uimm;
reg     [63:0]  vset_avl;
reg     [63:0]  vset_vtype;
reg             csr_vstart_we;
reg             csr_vxrm_we;
reg             csr_vxsat_we;
reg             csr_vcsr_we;
reg     [63:0]  csr_wdata;

wire    [63:0]  rvv_vtype_value;
wire            rvv_vill;
wire    [2 :0]  rvv_vsew;
wire    [2 :0]  rvv_vlmul;
wire            rvv_vta;
wire            rvv_vma;
wire    [7 :0]  rvv_vl;
wire    [63:0]  rvv_vl_value;
wire    [7 :0]  rvv_vlmax;
wire    [7 :0]  rvv_vset_vl;
wire            rvv_vtype_illegal;
wire    [6 :0]  rvv_vstart;
wire            rvv_vstart_eq_0;
wire    [1 :0]  rvv_vxrm;
wire            rvv_vxsat;
wire    [63:0]  rvv_vlenb_value;

integer errors;

aq_rvv_csr dut (
  .cpurst_b        (cpurst_b),
  .rvv_clk          (rvv_clk),
  .vset_vld         (vset_vld),
  .vset_keep_vl     (1'b0),
  .vset_avl_x0      (vset_avl_x0),
  .vset_imm_vld     (vset_imm_vld),
  .vset_uimm        (vset_uimm),
  .vset_avl         (vset_avl),
  .vset_vtype       (vset_vtype),
  .csr_vstart_we    (csr_vstart_we),
  .csr_vstart_data  (csr_wdata[6:0]),
  .csr_vl_we        (1'b0),
  .csr_vl_data      (8'b0),
  .csr_vxrm_we      (csr_vxrm_we),
  .csr_vxsat_we     (csr_vxsat_we),
  .csr_vxsat_set    (1'b0),
  .csr_vcsr_we      (csr_vcsr_we),
  .csr_wdata        (csr_wdata),
  .rvv_vtype_value  (rvv_vtype_value),
  .rvv_vill         (rvv_vill),
  .rvv_vsew         (rvv_vsew),
  .rvv_vlmul        (rvv_vlmul),
  .rvv_vta          (rvv_vta),
  .rvv_vma          (rvv_vma),
  .rvv_vl           (rvv_vl),
  .rvv_vl_value     (rvv_vl_value),
  .rvv_vlmax        (rvv_vlmax),
  .rvv_vset_vl      (rvv_vset_vl),
  .rvv_vtype_illegal(rvv_vtype_illegal),
  .rvv_vstart       (rvv_vstart),
  .rvv_vstart_eq_0  (rvv_vstart_eq_0),
  .rvv_vxrm         (rvv_vxrm),
  .rvv_vxsat        (rvv_vxsat),
  .rvv_vlenb_value  (rvv_vlenb_value)
);

always #5 rvv_clk = ~rvv_clk;

// vset with a plain rs1 AVL
task do_vsetvli(input [63:0] avl, input [7:0] vt);
begin
  @(negedge rvv_clk);
  vset_vld     = 1'b1;
  vset_avl_x0  = 1'b0;
  vset_imm_vld = 1'b0;
  vset_uimm    = 5'b0;
  vset_avl     = avl;
  vset_vtype   = vt;
  @(posedge rvv_clk); #2;
  vset_vld     = 1'b0;
end
endtask

// vsetvli with rs1 = x0 (AVL = VLMAX)
task do_vsetx0(input [7:0] vt);
begin
  @(negedge rvv_clk);
  vset_vld     = 1'b1;
  vset_avl_x0  = 1'b1;
  vset_imm_vld = 1'b0;
  vset_uimm    = 5'b0;
  vset_avl     = 64'hdead_beef;
  vset_vtype   = vt;
  @(posedge rvv_clk); #2;
  vset_vld     = 1'b0;
end
endtask

// vsetivli
task do_vsetivli(input [4:0] uimm, input [7:0] vt);
begin
  @(negedge rvv_clk);
  vset_vld     = 1'b1;
  vset_avl_x0  = 1'b0;
  vset_imm_vld = 1'b1;
  vset_uimm    = uimm;
  vset_avl     = 64'h0;
  vset_vtype   = vt;
  @(posedge rvv_clk); #2;
  vset_vld     = 1'b0;
end
endtask

task do_csr_write(input [2:0] which, input [63:0] data);
begin
  @(negedge rvv_clk);
  csr_vstart_we = (which == 3'd0);
  csr_vxrm_we   = (which == 3'd1);
  csr_vxsat_we  = (which == 3'd2);
  csr_vcsr_we   = (which == 3'd3);
  csr_wdata     = data;
  @(posedge rvv_clk); #2;
  csr_vstart_we = 1'b0;
  csr_vxrm_we   = 1'b0;
  csr_vxsat_we  = 1'b0;
  csr_vcsr_we   = 1'b0;
end
endtask

task check_vl(input [7:0] exp);
begin
  if (rvv_vl !== exp) begin
    errors = errors + 1;
    $display("FAIL: vl = %0d, expected %0d", rvv_vl, exp);
  end
end
endtask

task check_vill(input exp);
begin
  if (rvv_vill !== exp) begin
    errors = errors + 1;
    $display("FAIL: vill = %0d, expected %0d", rvv_vill, exp);
  end
end
endtask

task check_vlmax(input [7:0] exp);
begin
  if (rvv_vlmax !== exp) begin
    errors = errors + 1;
    $display("FAIL: vlmax = %0d, expected %0d", rvv_vlmax, exp);
  end
end
endtask

task check_vtype(input [63:0] exp);
begin
  if (rvv_vtype_value !== exp) begin
    errors = errors + 1;
    $display("FAIL: vtype = %h, expected %h", rvv_vtype_value, exp);
  end
end
endtask

task check_vstart(input [6:0] exp);
begin
  if (rvv_vstart !== exp) begin
    errors = errors + 1;
    $display("FAIL: vstart = %0d, expected %0d", rvv_vstart, exp);
  end
end
endtask

integer sweep_sew, sweep_lmul, lmul_l2, elems, vlmax_c, exp_ill;
reg [7:0] vt;

initial begin
  cpurst_b      = 1'b0;
  rvv_clk       = 1'b0;
  vset_vld      = 1'b0;
  vset_avl_x0   = 1'b0;
  vset_imm_vld  = 1'b0;
  vset_uimm     = 5'b0;
  vset_avl      = 64'b0;
  vset_vtype    = 8'b0;
  csr_vstart_we = 1'b0;
  csr_vxrm_we   = 1'b0;
  csr_vxsat_we  = 1'b0;
  csr_vcsr_we   = 1'b0;
  csr_wdata     = 64'b0;
  errors        = 0;

  repeat (3) @(negedge rvv_clk);
  cpurst_b = 1'b1;
  repeat (2) @(negedge rvv_clk);

  // reset state: vill, vl = 0, VLMAX = 0, vlenb = 16
  check_vill(1'b1);
  check_vl(8'd0);
  check_vlmax(8'd0);
  if (rvv_vlenb_value !== 64'd16) begin
    errors = errors + 1;
    $display("FAIL: vlenb = %0d, expected 16", rvv_vlenb_value);
  end

  // e8,m1 -> VLMAX = 16
  do_vsetvli(64'd100, 8'h00);            // AVL >= 2*VLMAX
  check_vill(1'b0); check_vl(8'd16); check_vlmax(8'd16);
  check_vtype(64'h0000_0000_0000_0000);

  do_vsetvli(64'd20, 8'h00);             // VLMAX < AVL < 2*VLMAX -> ceil(20/2)
  check_vl(8'd10);
  do_vsetvli(64'd17, 8'h00);             // -> ceil(17/2) = 9
  check_vl(8'd9);
  do_vsetvli(64'd16, 8'h00);             // AVL == VLMAX
  check_vl(8'd16);
  do_vsetvli(64'd5, 8'h00);              // AVL < VLMAX
  check_vl(8'd5);
  do_vsetvli(64'd0, 8'h00);
  check_vl(8'd0);

  do_vsetx0(8'h00);                      // rs1 = x0 -> AVL = VLMAX
  check_vl(8'd16);

  do_vsetivli(5'd3, 8'h00);               // vsetivli
  check_vl(8'd3);
  do_vsetivli(5'd31, 8'h00);
  check_vl(8'd16);                     // 31 >= 2*16 -> VLMAX

  // e32,m2 (vtype = 8'h11) -> VLMAX = 4*2 = 8
  do_vsetvli(64'd9, 8'h11);
  check_vl(8'd5); check_vlmax(8'd8);
  check_vtype(64'h0000_0000_0000_0011);

  // e64,m1 (vtype = 8'h18) -> VLMAX = 2
  do_vsetvli(64'd3, 8'h18);
  check_vl(8'd2); check_vlmax(8'd2);
  check_vtype(64'h0000_0000_0000_0018);

  // e64,mf2 (vtype = 8'h1f): SEW/LMUL = 128 > 64 -> vill
  //
  // This was written as vill=0, vl=1 because its VLMAX is 1, and that is
  // exactly how the missing ratio rule survived: a VLMAX-only test accepts
  // this vtype.  qemu sets vill for it at VLEN=128 and at VLEN=256 alike.
  do_vsetvli(64'd1, 8'h1f);
  check_vill(1'b1); check_vl(8'd0); check_vlmax(8'd0);
  check_vtype(64'h8000_0000_0000_0000);

  // e64,mf4 (vtype = 8'h1e) -> VLMAX = 0 -> vill
  do_vsetvli(64'd1, 8'h1e);
  check_vill(1'b1); check_vl(8'd0); check_vlmax(8'd0);
  check_vtype(64'h8000_0000_0000_0000);

  // reserved vlmul = 100 -> vill
  do_vsetvli(64'd1, 8'h04);
  check_vill(1'b1); check_vl(8'd0);

  // reserved vsew = 111 -> vill
  do_vsetvli(64'd1, 8'h38);
  check_vill(1'b1); check_vl(8'd0);

  // e8,m8 (vtype = 8'h03) -> VLMAX = 128
  do_vsetvli(64'd300, 8'h03);
  check_vl(8'd128); check_vlmax(8'd128);
  do_vsetvli(64'd200, 8'h03);            // 128 < 200 < 256 -> ceil(200/2)
  check_vl(8'd100);
  do_vsetvli(64'd130, 8'h03);            // -> ceil(130/2) = 65
  check_vl(8'd65);

  // vma/vta bits (vtype = 8'hc3: vma = vta = 1, e8,m8)
  do_vsetvli(64'd1, 8'hc3);
  check_vtype(64'h0000_0000_0000_00c3);
  if (rvv_vta !== 1'b1 || rvv_vma !== 1'b1) begin
    errors = errors + 1;
    $display("FAIL: vta/vma = %0d/%0d, expected 1/1", rvv_vta, rvv_vma);
  end

  // vstart: write 5, cleared by the next vset
  do_csr_write(3'd0, 64'd5);
  check_vstart(7'd5);
  if (rvv_vstart_eq_0 !== 1'b0) begin
    errors = errors + 1;
    $display("FAIL: vstart_eq_0 should be 0");
  end
  do_vsetvli(64'd1, 8'h00);
  check_vstart(7'd0);

  // vxrm / vxsat direct writes, then through vcsr
  do_csr_write(3'd1, 64'd2);
  if (rvv_vxrm !== 2'd2) begin
    errors = errors + 1;
    $display("FAIL: vxrm = %0d, expected 2", rvv_vxrm);
  end
  do_csr_write(3'd2, 64'd1);
  if (rvv_vxsat !== 1'b1) begin
    errors = errors + 1;
    $display("FAIL: vxsat = %0d, expected 1", rvv_vxsat);
  end
  do_csr_write(3'd3, 64'b110);          // vcsr = {vxrm[1:0], vxsat}
  if (rvv_vxrm !== 2'd3 || rvv_vxsat !== 1'b0) begin
    errors = errors + 1;
    $display("FAIL: vcsr write -> vxrm=%0d vxsat=%0d", rvv_vxrm, rvv_vxsat);
  end

  // vtype support: every (vsew, vlmul) pair, against an independent formula.
  //
  // A vtype is reserved when vsew[2] is set, when vlmul = 100, when VLMAX < 1,
  // or when SEW/LMUL > 64.  The last one is the one this block was added for:
  // it rejects e16/mf8, e32/mf4 and e64/mf2, which have VLMAX = 1 and which the
  // CSR used to accept.  qemu sets vill for exactly these six combinations at
  // VLEN = 128 and VLEN = 256, so the rule is on the ratio, not on VLMAX.
  for (sweep_sew = 0; sweep_sew < 8; sweep_sew = sweep_sew + 1) begin
    for (sweep_lmul = 0; sweep_lmul < 8; sweep_lmul = sweep_lmul + 1) begin
      vt = {5'b0, sweep_sew[2:0], sweep_lmul[2:0]};
      lmul_l2 = (sweep_lmul >= 4) ? (sweep_lmul - 8) : sweep_lmul;
      elems   = 16 >> sweep_sew;
      vlmax_c = (lmul_l2 >= 0) ? (elems << lmul_l2) : (elems >> (-lmul_l2));
      exp_ill = (sweep_sew >= 4) || (sweep_lmul == 4) ||
                (vlmax_c < 1) || ((sweep_sew - lmul_l2) > 3);
      do_vsetx0(vt);
      if (rvv_vill !== exp_ill) begin
        errors = errors + 1;
        $display("FAIL: vsew=%0d vlmul=%0d vill=%0d expected %0d (VLMAX=%0d)",
                 sweep_sew, sweep_lmul, rvv_vill, exp_ill, vlmax_c);
      end
      else if (!exp_ill) begin
        if (rvv_vlmax !== vlmax_c[7:0]) begin
          errors = errors + 1;
          $display("FAIL: vsew=%0d vlmul=%0d vlmax=%0d expected %0d",
                   sweep_sew, sweep_lmul, rvv_vlmax, vlmax_c);
        end
        if (rvv_vl !== vlmax_c[7:0]) begin
          errors = errors + 1;
          $display("FAIL: vsew=%0d vlmul=%0d vl=%0d expected %0d (AVL=VLMAX)",
                   sweep_sew, sweep_lmul, rvv_vl, vlmax_c);
        end
      end
    end
  end

  if (errors == 0)
    $display("PASS: aq_rvv_csr directed tests");
  else
    $display("FAIL: %0d error(s)", errors);

  $finish;
end

endmodule
