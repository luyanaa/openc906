//======================================================================
// aq_vidu_vid_rf_backend.v -- unified FPR/VRF back-end for the scalar FP
// swap interface the F-plan pinned (F6, 2dv), extended for A6
//
// The F-plan's F6 row: "RF backend -- allow legacy FPR / future
// Unified Math RF to swap behind one interface."  The port list below
// IS that interface: after A6 the VIDU exposes dp_gpr_fp_src*_reg and
// accepts gpr_fp_dp_src*_data, and the back-end instance lives at core
// level.  The implementation is now aq_rvv_unified_rf, one physical
// owner serving both the scalar f0..f31 (three combinational reads +
// vec_fprd + single write with same-cycle write-through) and the RVV
// 4-bank VRF.  The old aq_vidu_vid_gpr_fp cell model is no longer
// instantiated by the core.
//
// The contract, cycle by cycle:
//   reads   combinational, in the dispatch cycle: the operand data
//           (gpr_fp_dp_src0/1/2_data) appears the same cycle the
//           address does.  A cell passes its own same-cycle write
//           data out (aq_vidu_vid_gpr_reg_fp.v:81,91), so a read
//           of a register written this cycle sees the new value --
//           the write-through the dispatch RAW logic counts on.
//   write   one port, registered: the write lands at the posedge
//           ending the vld cycle, readable from the next cycle on.
//           f0 is an ordinary register here (the case set pins "f0
//           is not a zero register"), f31 the top of the file.
//   gating  the cells are clock-gated (gated_clk_cell); the write
//           is the only state change.
// The port names are the legacy file's own, kept identical, so the
// swap at the VIDU site was one word and every future backend
// keeps them too.
//
// Switch-free by design: this is structure, not behavior -- the
// rvv_mem_via_lsu switch lives in aq_core.v and never reaches
// here.  Logic-free likewise: the wrapper adds a boundary, not a
// gate; anything it computed would be an unnamed contract change.
//======================================================================

module aq_vidu_vid_rf_backend #(
  parameter VLEN   = 128,
  parameter NBEATS = VLEN / 64,
  parameter ROW_W  = 6
)(
  cp0_idu_icg_en,
  cp0_yy_clk_en,
  dp_gpr_fp_src0_reg,
  dp_gpr_fp_src1_reg,
  dp_gpr_fp_src2_reg,
  forever_cpuclk,
  gpr_fp_dp_src0_data,
  gpr_fp_dp_src1_data,
  gpr_fp_dp_src2_data,
  pad_yy_icg_scan_en,
  vpu_vidu_fp_wb_data,
  vpu_vidu_fp_wb_reg,
  vpu_vidu_fp_wb_vld,
  vec_fprd_addr,
  vec_fprd_data,
  vec_rf_rd_en,
  vec_rf_rd_row,
  vec_rf_rd_data,
  vec_rf_we,
  vec_rf_wr_row,
  vec_rf_wr_data
);

input           cp0_idu_icg_en;
input           cp0_yy_clk_en;
input   [4 :0]  dp_gpr_fp_src0_reg;
input   [4 :0]  dp_gpr_fp_src1_reg;
input   [4 :0]  dp_gpr_fp_src2_reg;
input           forever_cpuclk;
input           pad_yy_icg_scan_en;
input   [63:0]  vpu_vidu_fp_wb_data;
input   [4 :0]  vpu_vidu_fp_wb_reg;
input           vpu_vidu_fp_wb_vld;
output  [63:0]  gpr_fp_dp_src0_data;
output  [63:0]  gpr_fp_dp_src1_data;
output  [63:0]  gpr_fp_dp_src2_data;
input   [4 :0]  vec_fprd_addr;
output  [63:0]  vec_fprd_data;
input   [3 :0]  vec_rf_rd_en;
input   [4*ROW_W-1:0] vec_rf_rd_row;
output  [255:0] vec_rf_rd_data;
input   [3 :0]  vec_rf_we;
input   [4*ROW_W-1:0] vec_rf_wr_row;
input   [255:0] vec_rf_wr_data;

// A6: one physical unified RF serves both the scalar FPR port set and the
// vector 4-bank port set; the scalar interface above is unchanged so the
// VIDU data path stays on its original timing contract.
aq_rvv_unified_rf #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W))
  x_aq_rvv_unified_rf (
  .forever_cpuclk      (forever_cpuclk     ),
  .cp0_idu_icg_en      (cp0_idu_icg_en     ),
  .cp0_yy_clk_en       (cp0_yy_clk_en      ),
  .pad_yy_icg_scan_en  (pad_yy_icg_scan_en ),
  .fpr_src0_reg        (dp_gpr_fp_src0_reg ),
  .fpr_src1_reg        (dp_gpr_fp_src1_reg ),
  .fpr_src2_reg        (dp_gpr_fp_src2_reg ),
  .fpr_vec_rd_addr     (vec_fprd_addr      ),
  .fpr_src0_data       (gpr_fp_dp_src0_data),
  .fpr_src1_data       (gpr_fp_dp_src1_data),
  .fpr_src2_data       (gpr_fp_dp_src2_data),
  .fpr_vec_rd_data     (vec_fprd_data      ),
  .fpr_wb_vld          (vpu_vidu_fp_wb_vld ),
  .fpr_wb_reg          (vpu_vidu_fp_wb_reg ),
  .fpr_wb_data         (vpu_vidu_fp_wb_data),
  .vec_rd_en           (vec_rf_rd_en       ),
  .vec_rd_row          (vec_rf_rd_row      ),
  .vec_rd_data         (vec_rf_rd_data     ),
  .vec_we              (vec_rf_we          ),
  .vec_wr_row          (vec_rf_wr_row      ),
  .vec_wr_data         (vec_rf_wr_data     )
);

endmodule
