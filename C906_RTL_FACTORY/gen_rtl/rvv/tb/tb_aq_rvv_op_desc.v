`timescale 1ns/1ps
`include "aq_rvv_op_desc.vh"
//------------------------------------------------------------------------------
// A0 per-operand descriptor / tagged writeback record layout test
//
// Locks the shared field positions and the two packing helpers before A1
// starts filling the reserved eew/emul override fields.  The round-trip
// through aq_rvv_op_collector is exercised by tb_aq_rvv_op_collector and
// the engine writeback record by tb_aq_rvv_math_engine.
//------------------------------------------------------------------------------
module tb_aq_rvv_op_desc;
localparam DESC_W = `RVV_OP_W;

reg use_in, fp_in;
reg [4:0] reg_in;
reg [1:0] beat_in;
reg [2:0] eew_in, emul_in;
reg [DESC_W-1:0] d, wb;
integer i, errors;

initial begin
  errors = 0;
  if (DESC_W !== 15 || `RVV_OP_REG_LSB !== 0 || `RVV_OP_FP_BIT !== 5 ||
      `RVV_OP_BEAT_LSB !== 6 || `RVV_OP_EMUL_LSB !== 8 ||
      `RVV_OP_EEW_LSB !== 11 || `RVV_OP_USE_BIT !== 14) begin
    $display("FAIL descriptor layout constants");
    errors = errors + 1;
  end
  for (i = 0; i < 512; i = i + 1) begin
    use_in  = i[0];
    fp_in   = i[1];
    reg_in  = i[6:2];
    beat_in = i[8:7];
    emul_in = i[11:9];
    eew_in  = i[14:12];
    d  = `RVV_OP_DESC(use_in, fp_in, reg_in, beat_in, eew_in, emul_in);
    wb = `RVV_WB_DESC(fp_in, reg_in, beat_in, eew_in, emul_in);
    if (d !== {use_in, eew_in, emul_in, beat_in, fp_in, reg_in} ||
        d[`RVV_OP_REG_LSB +: 5]  !== reg_in ||
        d[`RVV_OP_FP_BIT]        !== fp_in ||
        d[`RVV_OP_BEAT_LSB +: 2] !== beat_in ||
        d[`RVV_OP_EMUL_LSB +: 3] !== emul_in ||
        d[`RVV_OP_EEW_LSB +: 3]  !== eew_in ||
        d[`RVV_OP_USE_BIT]       !== use_in) begin
      $display("FAIL operand desc i=%0d d=%h", i, d);
      errors = errors + 1;
    end
    if (wb[`RVV_OP_USE_BIT] !== 1'b1 ||
        wb[`RVV_OP_REG_LSB +: 5]  !== reg_in ||
        wb[`RVV_OP_FP_BIT]        !== fp_in ||
        wb[`RVV_OP_BEAT_LSB +: 2] !== beat_in ||
        wb[`RVV_OP_EMUL_LSB +: 3] !== emul_in ||
        wb[`RVV_OP_EEW_LSB +: 3]  !== eew_in) begin
      $display("FAIL writeback desc i=%0d wb=%h", i, wb);
      errors = errors + 1;
    end
  end
  if (errors == 0) $display("PASS: aq_rvv_op_desc (A0 descriptor layout)");
  else             $display("FAIL: aq_rvv_op_desc %0d errors", errors);
  $finish;
end
endmodule
