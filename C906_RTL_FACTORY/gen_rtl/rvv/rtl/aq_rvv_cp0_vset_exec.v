//======================================================================
// aq_rvv_cp0_vset_exec.v -- P2g-3d-2e CP0 vset execution/rd block
//
// Packages the vsetvli/vsetvl/vsetivli operand handoff and the real vector
// CSR so CP0 can execute vset and return the new VL as the integer rd.
// This is the vset execution contract; wiring it into aq_cp0_top and the
// scalar GPR writeback port is a separate integration step.
//======================================================================
module aq_rvv_cp0_vset_exec (
    input             cpurst_b,
    input             rvv_clk,
    input             vset_valid,
    input      [1:0]  vset_kind,   // 0=vsetvli, 1=vsetvl, 2=vsetivli
    input             rs1_x0,
    input      [63:0] rs1,
    input      [11:0] rs2,
    input      [4:0]  uimm,
    input             vstart_we,
    input      [6:0]  vstart_data,
    output            vset_vld,
    output     [63:0] rd_value,
    output     [63:0] vtype_value,
    output            vill,
    output     [2:0]  vsew,
    output     [2:0]  vlmul,
    output     [7:0]  vl,
    output     [6:0]  vstart,
    output            vtype_illegal
);
    wire        avl_x0, imm_vld;
    wire [4:0]  uimm_i;
    wire [63:0] avl;
    wire [7:0]  vtype_i;
    wire [7:0]  vset_vl;
    aq_rvv_vset_handoff hand(
        .vset_valid(vset_valid), .vset_kind(vset_kind), .rs1_x0(rs1_x0),
        .rs1(rs1), .rs2(rs2), .uimm(uimm),
        .vset_vld(vset_vld), .vset_avl_x0(avl_x0),
        .vset_imm_vld(imm_vld), .vset_uimm(uimm_i),
        .vset_avl(avl), .vset_vtype(vtype_i));
    aq_rvv_csr csr(
        .cpurst_b(cpurst_b), .rvv_clk(rvv_clk), .vset_vld(vset_vld),
        .vset_avl_x0(avl_x0), .vset_imm_vld(imm_vld), .vset_uimm(uimm_i),
        .vset_avl(avl), .vset_vtype(vtype_i),
        .csr_vstart_we(vstart_we), .csr_vxrm_we(1'b0), .csr_vxsat_we(1'b0),
        .csr_vcsr_we(1'b0), .csr_wdata({57'b0, vstart_data}),
        .rvv_vtype_value(vtype_value), .rvv_vill(vill),
        .rvv_vsew(vsew), .rvv_vlmul(vlmul), .rvv_vta(), .rvv_vma(),
        .rvv_vl(vl), .rvv_vl_value(), .rvv_vlmax(),
        .rvv_vset_vl(vset_vl), .rvv_vtype_illegal(vtype_illegal),
        .rvv_vstart(vstart), .rvv_vstart_eq_0(), .rvv_vxrm(),
        .rvv_vxsat(), .rvv_vlenb_value());
    assign rd_value = {56'b0, vset_vl};
endmodule
