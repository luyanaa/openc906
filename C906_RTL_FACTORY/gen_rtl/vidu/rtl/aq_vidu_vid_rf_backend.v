//======================================================================
// aq_vidu_vid_rf_backend.v -- the scalar FP register file, behind the
// swap interface the F-plan pinned (F6, 2dv)
//
// The F-plan's F6 row: "RF backend -- allow legacy FPR / future
// Unified Math RF to swap behind one interface."  The port list
// below IS that interface: the VIDU codes against it (the one
// instantiation site, aq_vidu_top.v), and the register file behind
// it is an implementation detail.  The first implementation is the
// legacy file, unmodified and still in place: aq_vidu_vid_gpr_fp
// (vidu/rtl/aq_vidu_vid_gpr_fp.v) -- 32 gated cells
// (aq_vidu_vid_gpr_reg_fp), a one-hot write decode
// (aq_idu_expand_32 over the write reg, qualified by
// vpu_vidu_fp_wb_vld), and three combinational 32:1 read muxes.  A
// future Unified Math RF -- one physical file serving the scalar
// f0..f31 and the RVV math rows -- replaces x_aq_vidu_vid_gpr_fp
// inside this module and nothing outside moves: the VIDU's site,
// the dispatch read addresses (dp_gpr_fp_src0/1/2_reg, including
// the FSD store-data operand), and the merged writeback that
// drives the single write port (aq_core.v:3012-3014 -- the rbus's
// registered write and the F5 presenter's, exclusive by
// construction) all speak this port list.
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

module aq_vidu_vid_rf_backend(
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
  vec_fprd_data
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

// The legacy file, unmodified, behind the interface.  The inner
// instance name stays the legacy one so the model's scope churn on
// a future swap is one level deep, here.
aq_vidu_vid_gpr_fp  x_aq_vidu_vid_gpr_fp (
  .cp0_idu_icg_en      (cp0_idu_icg_en     ),
  .cp0_yy_clk_en       (cp0_yy_clk_en      ),
  .dp_gpr_fp_src0_reg  (dp_gpr_fp_src0_reg ),
  .dp_gpr_fp_src1_reg  (dp_gpr_fp_src1_reg ),
  .dp_gpr_fp_src2_reg  (dp_gpr_fp_src2_reg ),
  .forever_cpuclk      (forever_cpuclk     ),
  .gpr_fp_dp_src0_data (gpr_fp_dp_src0_data),
  .gpr_fp_dp_src1_data (gpr_fp_dp_src1_data),
  .gpr_fp_dp_src2_data (gpr_fp_dp_src2_data),
  .pad_yy_icg_scan_en  (pad_yy_icg_scan_en ),
  .vpu_vidu_fp_wb_data (vpu_vidu_fp_wb_data),
  .vpu_vidu_fp_wb_reg  (vpu_vidu_fp_wb_reg ),
  .vpu_vidu_fp_wb_vld  (vpu_vidu_fp_wb_vld ),
  .vec_fprd_addr       (vec_fprd_addr      ),
  .vec_fprd_data       (vec_fprd_data      )
);

endmodule
