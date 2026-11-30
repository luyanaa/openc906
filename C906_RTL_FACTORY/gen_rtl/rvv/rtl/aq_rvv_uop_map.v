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
    output reg       supported,
    output reg [5:0] uop_op,
    output     [2:0] uop_sew,
    output     [2:0] uop_vlmul,
    output     [7:0] uop_vl,
    output     [6:0] uop_vstart,
    output           uop_vm,
    output     [4:0] uop_vd,
    output     [4:0] uop_vs2,
    output     [4:0] uop_vs1,
    output           uop_scalar_en
);
    localparam [2:0] F_OPMVX = 3'b110;

    // The table resolves {form, funct6, vm, vs2} to {supported, uop_op}.
    wire [6:0] sel;

    aq_rvv_isa_tbl u_isa (
        .form   (form),
        .funct6 (funct6),
        .vm     (vm),
        .vs2    (vs2),
        .sel    (sel)
    );

    always @(*) begin
        supported = sel[6];
        uop_op    = sel[6] ? sel[5:0] : 6'd0;
    end

    assign uop_sew    = vsew;
    assign uop_vlmul  = vlmul;
    assign uop_vl     = vl;
    assign uop_vstart = vstart;
    assign uop_vm     = vm;
    assign uop_vd     = vd;
    assign uop_vs2    = vs2;
    assign uop_vs1    = vs1;
    // Only the scalar multiply/divide forms take an x-register operand.
    assign uop_scalar_en = (form == F_OPMVX);
endmodule
