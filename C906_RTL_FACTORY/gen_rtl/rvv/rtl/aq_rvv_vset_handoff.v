//======================================================================
// aq_rvv_vset_handoff.v -- P2g-3b CP0 vset operand handoff
//
// Translates the three vset instruction forms into the vset_vld/AVL/vtype
// operands consumed by aq_rvv_csr.  The CSR owns the actual AVL->vl rule,
// vill handling and architectural vtype/vl state; this block only removes
// the form-specific operand muxing from CP0.
//
//   vsetvli : AVL = rs1 (or VLMAX when rs1=x0), vtype = rs2[7:0]
//   vsetvl  : same operand form as vsetvli
//   vsetivli: AVL = uimm5, vtype = rs2[7:0]
//======================================================================
module aq_rvv_vset_handoff (
    input             vset_valid,
    input      [1:0]  vset_kind,   // 0=vsetvli, 1=vsetvl, 2=vsetivli
    input             rs1_x0,
    input      [63:0] rs1,
    input      [11:0] rs2,
    input      [4:0]  uimm,
    output            vset_vld,
    output            vset_avl_x0,
    output            vset_imm_vld,
    output     [4:0]  vset_uimm,
    output     [63:0] vset_avl,
    output     [7:0]  vset_vtype
);
    wire is_ivli = (vset_kind == 2'd2);

    assign vset_vld     = vset_valid;
    assign vset_avl_x0  = is_ivli ? 1'b0 : rs1_x0;
    assign vset_imm_vld = is_ivli;
    assign vset_uimm    = is_ivli ? uimm : 5'b0;
    assign vset_avl     = is_ivli ? 64'b0 : rs1;
    assign vset_vtype   = rs2[7:0];
endmodule
