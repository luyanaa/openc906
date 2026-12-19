//======================================================================
// aq_rvv_cp0_vset_exec.v -- CP0 vset execution/rd and vector CSR state
//
// Packages the RVV 1.0 vset operand handoff and the real vector CSR so
// CP0 can execute vset and return the new VL as the integer rd.  The
// handoff receives the full XLEN vtype operand and the rd_is_x0/current
// VL distinction required by the vsetvl rs1=x0 encoding.
//======================================================================
module aq_rvv_cp0_vset_exec (
    input             cpurst_b,
    input             rvv_clk,
    input             vset_valid,
    input      [1:0]  vset_kind,   // 0=vsetvli, 1=vsetvl, 2=vsetivli
    input             rs1_is_x0,
    input             rd_is_x0,
    input      [63:0] avl_value,
    input      [63:0] requested_vtype,
    input      [4:0]  uimm,
    input             vstart_we,
    input      [6:0]  vstart_data,
    input             vl_we,
    input      [7:0]  vl_data,
    input             vxrm_we,
    input             vxsat_we,
    input             vxsat_set,   // hardware sticky set from a saturating op
    input             vcsr_we,
    input      [63:0] csr_wdata,
    output            vset_vld,
    output     [63:0] rd_value,
    output     [63:0] vtype_value,
    output            vill,
    output     [2:0]  vsew,
    output     [2:0]  vlmul,
    output     [7:0]  vl,
    output     [7:0]  vlmax,
    output     [6:0]  vstart,
    output            vtype_illegal,
    output     [1:0]  vxrm,
    output            vxsat
);
    wire        avl_x0, imm_vld, vset_keep_vl;
    wire [4:0]  uimm_i;
    wire [63:0] avl;
    wire [63:0] vtype_i;
    wire [7:0]  vset_vl;
    wire [63:0] csr_wdata_i = vstart_we ? {57'b0, vstart_data} : csr_wdata;
    wire [7:0]  cur_vl, cur_vlmax;

    aq_rvv_vset_handoff hand(
        .vset_valid(vset_valid), .vset_kind(vset_kind),
        .rs1_is_x0(rs1_is_x0), .rd_is_x0(rd_is_x0),
        .avl_value(avl_value), .requested_vtype(requested_vtype),
        .current_vl(cur_vl), .current_vlmax(cur_vlmax), .uimm(uimm),
        .vset_vld(vset_vld), .vset_keep_vl(vset_keep_vl),
        .vset_avl_x0(avl_x0),
        .vset_imm_vld(imm_vld), .vset_uimm(uimm_i),
        .vset_avl(avl), .vset_vtype(vtype_i));

    aq_rvv_csr csr(
        .cpurst_b(cpurst_b), .rvv_clk(rvv_clk), .vset_vld(vset_vld),
        .vset_keep_vl(vset_keep_vl),
        .vset_avl_x0(avl_x0), .vset_imm_vld(imm_vld), .vset_uimm(uimm_i),
        .vset_avl(avl), .vset_vtype(vtype_i),
        .csr_vstart_we(vstart_we), .csr_vl_we(vl_we),
        .csr_vl_data(vl_data), .csr_vxrm_we(vxrm_we),
        .csr_vxsat_we(vxsat_we), .csr_vcsr_we(vcsr_we),
        .csr_vxsat_set(vxsat_set),
        .csr_wdata(csr_wdata_i),
        .rvv_vtype_value(vtype_value), .rvv_vill(vill),
        .rvv_vsew(vsew), .rvv_vlmul(vlmul), .rvv_vta(), .rvv_vma(),
        .rvv_vl(cur_vl), .rvv_vl_value(), .rvv_vlmax(cur_vlmax),
        .rvv_vset_vl(vset_vl), .rvv_vtype_illegal(vtype_illegal),
        .rvv_vstart(vstart), .rvv_vstart_eq_0(), .rvv_vxrm(vxrm),
        .rvv_vxsat(vxsat), .rvv_vlenb_value());
    assign vl = cur_vl;
    assign vlmax = cur_vlmax;
    assign rd_value = {56'b0, vset_vl};
endmodule
