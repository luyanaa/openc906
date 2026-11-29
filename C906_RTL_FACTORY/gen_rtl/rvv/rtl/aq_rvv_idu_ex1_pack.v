//======================================================================
// aq_rvv_idu_ex1_pack.v -- IDU ex1 vector payload to engine instruction
//
// The IDU dispatch payload already contains the RVV 1.0 vector micro-op:
//   func = {form[2:0], funct6[5:0], vm, subop[4:0], 5'b0}
// plus the vector register fields.  Reconstruct the OP-V instruction word
// so the vector unit's decoder and uop mapper can consume the actual IDU
// ex1 issue instead of the IFU side tap.  PC is the IFU ex1 predicted PC.
//======================================================================
module aq_rvv_idu_ex1_pack (
    input      [179:0] payload,
    input      [31:0]  raw_inst,
    input      [39:0]  pc_pred,
    output     [31:0]  inst,
    output     [63:0]  pc,
    output     [4:0]   vd,
    output     [4:0]   vs1,
    output     [4:0]   vs2,
    output     [63:0]  rs1_data,
    output             rs1_is_x0
);
    assign vd = payload[133:129];
    assign vs1 = payload[99:95];
    assign vs2 = payload[112:108];
    // DIS_VEC_SRC1_DATA is the low 64 bits of the vector dispatch payload;
    // the OPIVX/OPMVX forms consume it as the scalar rs1 operand.
    assign rs1_data = payload[63:0];
    assign rs1_is_x0 = (vs1 == 5'd0);
    // Preserve the architectural instruction; the fields above are still
    // exposed for descriptor/scoreboard consumers, but are not used to
    // reconstruct mtval or to re-decode the instruction.
    assign inst = raw_inst;
    assign pc = {24'b0, pc_pred};
endmodule
