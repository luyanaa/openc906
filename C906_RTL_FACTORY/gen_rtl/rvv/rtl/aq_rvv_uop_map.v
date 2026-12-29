//======================================================================
// aq_rvv_uop_map.v -- vector instruction encoding -> engine uop
//
// The mapping is generated, not hand-kept.  rvv/isa/rvv_int_isa.tbl states
// which operation each instruction performs; rvv/isa/gen_rvv_isa.py reads that
// instruction's encoding out of an assembler and emits aq_rvv_isa_tbl.v,
// which is the only place in the RTL where a funct6 value acquires a meaning.
//
// This module is now nothing but the adaptation to the engine's port list.
// Anything absent from the generated table resolves to supported=0, which is
// what makes an unimplemented RVV instruction trap instead of quietly running
// as a different operation.
//
// Regenerate after touching the table:
//     python3 rvv/isa/gen_rvv_isa.py
// Verify the checked-in result is current (drift gate):
//     python3 rvv/isa/gen_rvv_isa.py --check
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_uop_map (
    input      [2:0] form,
    input      [5:0] funct6,
    input            vm,
    input      [4:0] vs2,
    input      [4:0] vs1,
    input      [4:0] vd,
    input      [2:0] vsew,
    input      [2:0] vlmul,
    input      [7:0] vl,
    input      [6:0] vstart,
    // per-role decoder metadata, passed through to the dispatch/engine
    input      [2:0] dst_eew,
    input      [2:0] dst_emul,
    input      [2:0] s0_eew,
    input      [2:0] s0_emul,
    input      [2:0] s1_eew,
    input      [2:0] s1_emul,
    output reg       supported,
    output reg [7:0] uop_op,
    output     [2:0] uop_sew,
    output     [2:0] uop_vlmul,
    output     [7:0] uop_vl,
    output     [6:0] uop_vstart,
    output           uop_vm,
    output     [4:0] uop_vd,
    output     [4:0] uop_vs2,
    output     [4:0] uop_vs1,
    output     [2:0] uop_vd_eew,
    output     [2:0] uop_vd_emul,
    output     [2:0] uop_vs2_eew,
    output     [2:0] uop_vs2_emul,
    output     [2:0] uop_vs1_eew,
    output     [2:0] uop_vs1_emul,
    output           uop_scalar_en,
    output           uop_fp_scalar
);
    localparam [2:0] F_OPMVX = 3'b110;

    // The table resolves {form, funct6, vm, vs2, vs1} to
    // {supported, uop_op[7:0]}.  vs1 is only a predicate for the selector
    // spaces (vzext/vsext); everywhere else it carries register/immediate data.
    wire [8:0] sel;

    aq_rvv_isa_tbl u_isa (
        .form   (form),
        .funct6 (funct6),
        .vm     (vm),
        .vs2    (vs2),
        .vs1    (vs1),
        .sel    (sel)
    );

    always @(*) begin
        supported = sel[8];
        uop_op    = sel[8] ? sel[7:0] : 8'd0;
    end

    assign uop_sew    = vsew;
    assign uop_vlmul  = vlmul;
    assign uop_vl     = vl;
    assign uop_vstart = vstart;
    assign uop_vm     = vm;
    assign uop_vd     = vd;
    assign uop_vs2    = vs2;
    assign uop_vs1    = vs1;
    assign uop_vd_eew  = dst_eew;
    assign uop_vd_emul = dst_emul;
    assign uop_vs2_eew = s0_eew;
    assign uop_vs2_emul= s0_emul;
    assign uop_vs1_eew = s1_eew;
    assign uop_vs1_emul= s1_emul;
    // Every scalar form takes its second operand from outside the vector
    // register file: the .vx forms from x[rs1], the .vi forms from a
    // sign-extended immediate in the vs1 field.  The engine does not need to
    // tell those apart, because both arrive already sign-extended to 64 bits.
    localparam [2:0] F_OPIVX = 3'b100;
    localparam [2:0] F_OPIVI = 3'b011;
    localparam [2:0] F_OPFVF = 3'b101;

    // OPFVF joins the scalar-operand forms for A5: the operand is the fp
    // scalar register rather than x[rs1], but the engine sees the same
    // broadcast-one-scalar shape; the FPR read path distinguishes them
    // upstream.
    assign uop_scalar_en = (form == F_OPMVX) || (form == F_OPIVX) ||
                           (form == F_OPIVI) || (form == F_OPFVF);
    // A5 .vf forms take their scalar from the FP register file, not
    // x[rs1]; everything upstream of the engine's broadcast treats the
    // two identically except this selection bit.
    assign uop_fp_scalar = (form == F_OPFVF);
endmodule
