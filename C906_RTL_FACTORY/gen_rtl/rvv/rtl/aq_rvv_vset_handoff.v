//======================================================================
// aq_rvv_vset_handoff.v -- RVV 1.0 vset operand handoff
//
// Selects the AVL source and forwards the full XLEN vtype operand.  The
// CSR owns the AVL->VL/VLMAX/illegal-vtype rules; this block only removes
// the form-specific muxing:
//
//   vsetvli  rs1!=x0           AVL = x[rs1],       vtype = imm[10:0]
//   vsetvli  rs1==x0           AVL = uimm5,        vtype = imm[10:0]
//   vsetivli                   AVL = uimm5,        vtype = imm[9:0]
//   vsetvl   rs1!=x0           AVL = x[rs1],       vtype = x[rs2]
//   vsetvl   rs1==x0, rd!=x0   AVL = VLMAX,        vtype = x[rs2]
//   vsetvl   rs1==x0, rd==x0   AVL = current VL,   vtype = x[rs2]
//
// The last case is why rd_is_x0 and current_vl are explicit inputs.  The
// requested_vtype is XLEN wide: aqv_rvv_csr must see reserved bits above
// bit 7 so that an otherwise zero vsew/vlmul field still sets vill.
//======================================================================
module aq_rvv_vset_handoff (
    input             vset_valid,
    input      [1:0]  vset_kind,   // 0=vsetvli, 1=vsetvl, 2=vsetivli
    input             rs1_is_x0,
    input             rd_is_x0,
    input      [63:0] avl_value,
    input      [63:0] requested_vtype,
    input      [7:0]  current_vl,
    input      [7:0]  current_vlmax,
    input      [4:0]  uimm,
    output            vset_vld,
    output            vset_keep_vl,
    output            vset_avl_x0,
    output            vset_imm_vld,
    output     [4:0]  vset_uimm,
    output     [63:0] vset_avl,
    output     [63:0] vset_vtype
);
    wire is_ivli   = (vset_kind == 2'd2);
    wire is_vsetvl = (vset_kind == 2'd1);

    assign vset_vld     = vset_valid;
    // vsetvl rs1=x0, rd=x0 keeps the current VL.  The CSR checks that the
    // requested vtype does not change VLMAX; that combination is reserved.
    assign vset_keep_vl = is_vsetvl && rs1_is_x0 && rd_is_x0;
    // The CSR substitutes the requested-vtype VLMAX only for the
    // vsetvl rs1=x0, rd!=x0 case.
    assign vset_avl_x0  = is_vsetvl && rs1_is_x0 && !rd_is_x0;
    // vsetvli with rs1=x0 uses its uimm5 AVL; vsetivli always does.
    assign vset_imm_vld = is_ivli || (!is_vsetvl && rs1_is_x0);
    assign vset_uimm    = uimm;
    assign vset_avl     = is_ivli   ? 64'b0 :
                          (!is_vsetvl && rs1_is_x0) ? 64'b0 :
                          (is_vsetvl && rs1_is_x0 && rd_is_x0)
                              ? {56'b0, current_vl}
                              : avl_value;
    assign vset_vtype   = requested_vtype;
endmodule
