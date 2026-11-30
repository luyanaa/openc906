//======================================================================
// aq_rvv_isa_tbl.vh -- GENERATED FILE, DO NOT EDIT
//
// Source:    rvv/isa/rvv_int_isa.tbl   (mnemonic -> operation)
//            rvv/isa/rvv_int_isa.enc   (mnemonic -> encoding)
// Generator: rvv/isa/gen_rvv_isa.py
//
// The funct6 values below were read out of a RISC-V assembler by
// --encode, never typed by hand, so the encoding half of this mapping
// cannot drift from the ratified ISA.  The table names the operation.
//
// Every encoding the integer vector engine can execute appears here and
// nowhere else.  An encoding absent from this table is unsupported,
// which is what makes an unimplemented RVV instruction trap instead of
// quietly computing a different operation.
//
// Check for drift:  python3 rvv/isa/gen_rvv_isa.py --check
//======================================================================


`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"        // RVV_ALU_*/RVV_MDU_* values
`endif

`ifndef AQ_RVV_ISA_N
`define AQ_RVV_ISA_N 108        // rows in the table below
`endif

// 108 executable (form, funct6) encodings
//   vadd.vv       OPIVV funct6=0x00 vm=any guard=none  -> RVV_ALU_ADD
//   vsub.vv       OPIVV funct6=0x02 vm=any guard=none  -> RVV_ALU_SUB
//   vminu.vv      OPIVV funct6=0x04 vm=any guard=none  -> RVV_ALU_MINU
//   vmin.vv       OPIVV funct6=0x05 vm=any guard=none  -> RVV_ALU_MIN
//   vmaxu.vv      OPIVV funct6=0x06 vm=any guard=none  -> RVV_ALU_MAXU
//   vmax.vv       OPIVV funct6=0x07 vm=any guard=none  -> RVV_ALU_MAX
//   vand.vv       OPIVV funct6=0x09 vm=any guard=none  -> RVV_ALU_AND
//   vor.vv        OPIVV funct6=0x0a vm=any guard=none  -> RVV_ALU_OR
//   vxor.vv       OPIVV funct6=0x0b vm=any guard=none  -> RVV_ALU_XOR
//   vror.vv       OPIVV funct6=0x14 vm=any guard=none  -> RVV_ALU_ROR
//   vrol.vv       OPIVV funct6=0x15 vm=any guard=none  -> RVV_ALU_ROL
//   vmv.v.v       OPIVV funct6=0x17 vm=1   guard=vs2=0 -> RVV_ALU_MV
//   vmseq.vv      OPIVV funct6=0x18 vm=any guard=none  -> RVV_ALU_SEQ
//   vmsne.vv      OPIVV funct6=0x19 vm=any guard=none  -> RVV_ALU_SNE
//   vmsltu.vv     OPIVV funct6=0x1a vm=any guard=none  -> RVV_ALU_SLTU
//   vmslt.vv      OPIVV funct6=0x1b vm=any guard=none  -> RVV_ALU_SLT
//   vmsleu.vv     OPIVV funct6=0x1c vm=any guard=none  -> RVV_ALU_SLEU
//   vmsle.vv      OPIVV funct6=0x1d vm=any guard=none  -> RVV_ALU_SLE
//   vsaddu.vv     OPIVV funct6=0x20 vm=any guard=none  -> RVV_ALU_SADDU
//   vsadd.vv      OPIVV funct6=0x21 vm=any guard=none  -> RVV_ALU_SADD
//   vssubu.vv     OPIVV funct6=0x22 vm=any guard=none  -> RVV_ALU_SSUBU
//   vssub.vv      OPIVV funct6=0x23 vm=any guard=none  -> RVV_ALU_SSUB
//   vsll.vv       OPIVV funct6=0x25 vm=any guard=none  -> RVV_ALU_SLL
//   vsrl.vv       OPIVV funct6=0x28 vm=any guard=none  -> RVV_ALU_SRL
//   vsra.vv       OPIVV funct6=0x29 vm=any guard=none  -> RVV_ALU_SRA
//   vssrl.vv      OPIVV funct6=0x2a vm=any guard=none  -> RVV_ALU_SSRL
//   vssra.vv      OPIVV funct6=0x2b vm=any guard=none  -> RVV_ALU_SSRA
//   vaaddu.vv     OPMVV funct6=0x08 vm=any guard=none  -> RVV_ALU_VAADDU
//   vaadd.vv      OPMVV funct6=0x09 vm=any guard=none  -> RVV_ALU_VAADD
//   vasubu.vv     OPMVV funct6=0x0a vm=any guard=none  -> RVV_ALU_VASUBU
//   vasub.vv      OPMVV funct6=0x0b vm=any guard=none  -> RVV_ALU_VASUB
//   vdivu.vv      OPMVV funct6=0x20 vm=any guard=none  -> RVV_MDU_DIVU
//   vdiv.vv       OPMVV funct6=0x21 vm=any guard=none  -> RVV_MDU_DIV
//   vremu.vv      OPMVV funct6=0x22 vm=any guard=none  -> RVV_MDU_REMU
//   vrem.vv       OPMVV funct6=0x23 vm=any guard=none  -> RVV_MDU_REM
//   vmulhu.vv     OPMVV funct6=0x24 vm=any guard=none  -> RVV_MDU_MULHU
//   vmul.vv       OPMVV funct6=0x25 vm=any guard=none  -> RVV_MDU_MUL
//   vmulhsu.vv    OPMVV funct6=0x26 vm=any guard=none  -> RVV_MDU_MULHSU
//   vmulh.vv      OPMVV funct6=0x27 vm=any guard=none  -> RVV_MDU_MULH
//   vmadd.vv      OPMVV funct6=0x29 vm=any guard=none  -> RVV_MDU_MADD
//   vnmsub.vv     OPMVV funct6=0x2b vm=any guard=none  -> RVV_MDU_NMSUB
//   vmacc.vv      OPMVV funct6=0x2d vm=any guard=none  -> RVV_MDU_MAC
//   vnmsac.vv     OPMVV funct6=0x2f vm=any guard=none  -> RVV_MDU_NMSAC
//   vaaddu.vv     OPMVX funct6=0x08 vm=any guard=none  -> RVV_ALU_VAADDU
//   vaadd.vv      OPMVX funct6=0x09 vm=any guard=none  -> RVV_ALU_VAADD
//   vasubu.vv     OPMVX funct6=0x0a vm=any guard=none  -> RVV_ALU_VASUBU
//   vasub.vv      OPMVX funct6=0x0b vm=any guard=none  -> RVV_ALU_VASUB
//   vdivu.vv      OPMVX funct6=0x20 vm=any guard=none  -> RVV_MDU_DIVU
//   vdiv.vv       OPMVX funct6=0x21 vm=any guard=none  -> RVV_MDU_DIV
//   vremu.vv      OPMVX funct6=0x22 vm=any guard=none  -> RVV_MDU_REMU
//   vrem.vv       OPMVX funct6=0x23 vm=any guard=none  -> RVV_MDU_REM
//   vmulhu.vv     OPMVX funct6=0x24 vm=any guard=none  -> RVV_MDU_MULHU
//   vmul.vv       OPMVX funct6=0x25 vm=any guard=none  -> RVV_MDU_MUL
//   vmulhsu.vv    OPMVX funct6=0x26 vm=any guard=none  -> RVV_MDU_MULHSU
//   vmulh.vv      OPMVX funct6=0x27 vm=any guard=none  -> RVV_MDU_MULH
//   vmadd.vv      OPMVX funct6=0x29 vm=any guard=none  -> RVV_MDU_MADD
//   vnmsub.vv     OPMVX funct6=0x2b vm=any guard=none  -> RVV_MDU_NMSUB
//   vmacc.vv      OPMVX funct6=0x2d vm=any guard=none  -> RVV_MDU_MAC
//   vnmsac.vv     OPMVX funct6=0x2f vm=any guard=none  -> RVV_MDU_NMSAC
//   vadd.vv       OPIVX funct6=0x00 vm=any guard=none  -> RVV_ALU_ADD
//   vsub.vv       OPIVX funct6=0x02 vm=any guard=none  -> RVV_ALU_SUB
//   vrsub.vx      OPIVX funct6=0x03 vm=any guard=none  -> RVV_ALU_RSUB
//   vminu.vv      OPIVX funct6=0x04 vm=any guard=none  -> RVV_ALU_MINU
//   vmin.vv       OPIVX funct6=0x05 vm=any guard=none  -> RVV_ALU_MIN
//   vmaxu.vv      OPIVX funct6=0x06 vm=any guard=none  -> RVV_ALU_MAXU
//   vmax.vv       OPIVX funct6=0x07 vm=any guard=none  -> RVV_ALU_MAX
//   vand.vv       OPIVX funct6=0x09 vm=any guard=none  -> RVV_ALU_AND
//   vor.vv        OPIVX funct6=0x0a vm=any guard=none  -> RVV_ALU_OR
//   vxor.vv       OPIVX funct6=0x0b vm=any guard=none  -> RVV_ALU_XOR
//   vror.vv       OPIVX funct6=0x14 vm=any guard=none  -> RVV_ALU_ROR
//   vrol.vv       OPIVX funct6=0x15 vm=any guard=none  -> RVV_ALU_ROL
//   vmseq.vv      OPIVX funct6=0x18 vm=any guard=none  -> RVV_ALU_SEQ
//   vmsne.vv      OPIVX funct6=0x19 vm=any guard=none  -> RVV_ALU_SNE
//   vmsltu.vv     OPIVX funct6=0x1a vm=any guard=none  -> RVV_ALU_SLTU
//   vmslt.vv      OPIVX funct6=0x1b vm=any guard=none  -> RVV_ALU_SLT
//   vmsleu.vv     OPIVX funct6=0x1c vm=any guard=none  -> RVV_ALU_SLEU
//   vmsle.vv      OPIVX funct6=0x1d vm=any guard=none  -> RVV_ALU_SLE
//   vmsgtu.vx     OPIVX funct6=0x1e vm=any guard=none  -> RVV_ALU_SGTU
//   vmsgt.vx      OPIVX funct6=0x1f vm=any guard=none  -> RVV_ALU_SGT
//   vsaddu.vv     OPIVX funct6=0x20 vm=any guard=none  -> RVV_ALU_SADDU
//   vsadd.vv      OPIVX funct6=0x21 vm=any guard=none  -> RVV_ALU_SADD
//   vssubu.vv     OPIVX funct6=0x22 vm=any guard=none  -> RVV_ALU_SSUBU
//   vssub.vv      OPIVX funct6=0x23 vm=any guard=none  -> RVV_ALU_SSUB
//   vsll.vv       OPIVX funct6=0x25 vm=any guard=none  -> RVV_ALU_SLL
//   vsrl.vv       OPIVX funct6=0x28 vm=any guard=none  -> RVV_ALU_SRL
//   vsra.vv       OPIVX funct6=0x29 vm=any guard=none  -> RVV_ALU_SRA
//   vssrl.vv      OPIVX funct6=0x2a vm=any guard=none  -> RVV_ALU_SSRL
//   vssra.vv      OPIVX funct6=0x2b vm=any guard=none  -> RVV_ALU_SSRA
//   vadd.vv       OPIVI funct6=0x00 vm=any guard=none  -> RVV_ALU_ADD
//   vrsub.vx      OPIVI funct6=0x03 vm=any guard=none  -> RVV_ALU_RSUB
//   vand.vv       OPIVI funct6=0x09 vm=any guard=none  -> RVV_ALU_AND
//   vor.vv        OPIVI funct6=0x0a vm=any guard=none  -> RVV_ALU_OR
//   vxor.vv       OPIVI funct6=0x0b vm=any guard=none  -> RVV_ALU_XOR
//   vror.vv       OPIVI funct6=0x14 vm=any guard=none  -> RVV_ALU_ROR
//   vror.vv       OPIVI funct6=0x15 vm=any guard=none  -> RVV_ALU_ROR
//   vmseq.vv      OPIVI funct6=0x18 vm=any guard=none  -> RVV_ALU_SEQ
//   vmsne.vv      OPIVI funct6=0x19 vm=any guard=none  -> RVV_ALU_SNE
//   vmsleu.vv     OPIVI funct6=0x1c vm=any guard=none  -> RVV_ALU_SLEU
//   vmsle.vv      OPIVI funct6=0x1d vm=any guard=none  -> RVV_ALU_SLE
//   vmsgtu.vx     OPIVI funct6=0x1e vm=any guard=none  -> RVV_ALU_SGTU
//   vmsgt.vx      OPIVI funct6=0x1f vm=any guard=none  -> RVV_ALU_SGT
//   vsaddu.vv     OPIVI funct6=0x20 vm=any guard=none  -> RVV_ALU_SADDU
//   vsadd.vv      OPIVI funct6=0x21 vm=any guard=none  -> RVV_ALU_SADD
//   vsll.vv       OPIVI funct6=0x25 vm=any guard=none  -> RVV_ALU_SLL
//   vsrl.vv       OPIVI funct6=0x28 vm=any guard=none  -> RVV_ALU_SRL
//   vsra.vv       OPIVI funct6=0x29 vm=any guard=none  -> RVV_ALU_SRA
//   vssrl.vv      OPIVI funct6=0x2a vm=any guard=none  -> RVV_ALU_SSRL
//   vssra.vv      OPIVI funct6=0x2b vm=any guard=none  -> RVV_ALU_SSRA
//
module aq_rvv_isa_tbl (
    input      [2:0] form,
    input      [5:0] funct6,
    input            vm,
    input      [4:0] vs2,
    output reg [6:0] sel             // {supported, uop_op}
);
    always @(*) begin
        sel = 7'd0;
        case (form)
        3'b000: begin                   // OPIVV
            case (funct6)
            6'h00: sel = {1'b1, {1{1'b0}}, `RVV_ALU_ADD};  // vadd.vv
            6'h02: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SUB};  // vsub.vv
            6'h04: sel = {1'b1, {1{1'b0}}, `RVV_ALU_MINU};  // vminu.vv
            6'h05: sel = {1'b1, {1{1'b0}}, `RVV_ALU_MIN};  // vmin.vv
            6'h06: sel = {1'b1, {1{1'b0}}, `RVV_ALU_MAXU};  // vmaxu.vv
            6'h07: sel = {1'b1, {1{1'b0}}, `RVV_ALU_MAX};  // vmax.vv
            6'h09: sel = {1'b1, {1{1'b0}}, `RVV_ALU_AND};  // vand.vv
            6'h0a: sel = {1'b1, {1{1'b0}}, `RVV_ALU_OR};  // vor.vv
            6'h0b: sel = {1'b1, {1{1'b0}}, `RVV_ALU_XOR};  // vxor.vv
            6'h14: sel = {1'b1, {1{1'b0}}, `RVV_ALU_ROR};  // vror.vv
            6'h15: sel = {1'b1, {1{1'b0}}, `RVV_ALU_ROL};  // vrol.vv
            6'h17: if (vm && (vs2 == 5'd0)) sel = {1'b1, {1{1'b0}}, `RVV_ALU_MV};  // vmv.v.v
            6'h18: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SEQ};  // vmseq.vv
            6'h19: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SNE};  // vmsne.vv
            6'h1a: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SLTU};  // vmsltu.vv
            6'h1b: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SLT};  // vmslt.vv
            6'h1c: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SLEU};  // vmsleu.vv
            6'h1d: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SLE};  // vmsle.vv
            6'h20: sel = {1'b1, `RVV_ALU_SADDU}  ;  // vsaddu.vv
            6'h21: sel = {1'b1, `RVV_ALU_SADD}   ;  // vsadd.vv
            6'h22: sel = {1'b1, `RVV_ALU_SSUBU}  ;  // vssubu.vv
            6'h23: sel = {1'b1, `RVV_ALU_SSUB}   ;  // vssub.vv
            6'h25: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SLL};  // vsll.vv
            6'h28: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SRL};  // vsrl.vv
            6'h29: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SRA};  // vsra.vv
            6'h2a: sel = {1'b1, `RVV_ALU_SSRL}   ;  // vssrl.vv
            6'h2b: sel = {1'b1, `RVV_ALU_SSRA}   ;  // vssra.vv
            default: ;
            endcase
        end
        3'b010: begin                   // OPMVV
            case (funct6)
            6'h08: sel = {1'b1, `RVV_ALU_VAADDU} ;  // vaaddu.vv
            6'h09: sel = {1'b1, `RVV_ALU_VAADD}  ;  // vaadd.vv
            6'h0a: sel = {1'b1, `RVV_ALU_VASUBU} ;  // vasubu.vv
            6'h0b: sel = {1'b1, `RVV_ALU_VASUB}  ;  // vasub.vv
            6'h20: sel = {1'b1, `RVV_MDU_DIVU}   ;  // vdivu.vv
            6'h21: sel = {1'b1, `RVV_MDU_DIV}    ;  // vdiv.vv
            6'h22: sel = {1'b1, `RVV_MDU_REMU}   ;  // vremu.vv
            6'h23: sel = {1'b1, `RVV_MDU_REM}    ;  // vrem.vv
            6'h24: sel = {1'b1, `RVV_MDU_MULHU}  ;  // vmulhu.vv
            6'h25: sel = {1'b1, `RVV_MDU_MUL}    ;  // vmul.vv
            6'h26: sel = {1'b1, `RVV_MDU_MULHSU} ;  // vmulhsu.vv
            6'h27: sel = {1'b1, `RVV_MDU_MULH}   ;  // vmulh.vv
            6'h29: sel = {1'b1, `RVV_MDU_MADD}   ;  // vmadd.vv
            6'h2b: sel = {1'b1, `RVV_MDU_NMSUB}  ;  // vnmsub.vv
            6'h2d: sel = {1'b1, `RVV_MDU_MAC}    ;  // vmacc.vv
            6'h2f: sel = {1'b1, `RVV_MDU_NMSAC}  ;  // vnmsac.vv
            default: ;
            endcase
        end
        3'b110: begin                   // OPMVX
            case (funct6)
            6'h08: sel = {1'b1, `RVV_ALU_VAADDU} ;  // vaaddu.vv
            6'h09: sel = {1'b1, `RVV_ALU_VAADD}  ;  // vaadd.vv
            6'h0a: sel = {1'b1, `RVV_ALU_VASUBU} ;  // vasubu.vv
            6'h0b: sel = {1'b1, `RVV_ALU_VASUB}  ;  // vasub.vv
            6'h20: sel = {1'b1, `RVV_MDU_DIVU}   ;  // vdivu.vv
            6'h21: sel = {1'b1, `RVV_MDU_DIV}    ;  // vdiv.vv
            6'h22: sel = {1'b1, `RVV_MDU_REMU}   ;  // vremu.vv
            6'h23: sel = {1'b1, `RVV_MDU_REM}    ;  // vrem.vv
            6'h24: sel = {1'b1, `RVV_MDU_MULHU}  ;  // vmulhu.vv
            6'h25: sel = {1'b1, `RVV_MDU_MUL}    ;  // vmul.vv
            6'h26: sel = {1'b1, `RVV_MDU_MULHSU} ;  // vmulhsu.vv
            6'h27: sel = {1'b1, `RVV_MDU_MULH}   ;  // vmulh.vv
            6'h29: sel = {1'b1, `RVV_MDU_MADD}   ;  // vmadd.vv
            6'h2b: sel = {1'b1, `RVV_MDU_NMSUB}  ;  // vnmsub.vv
            6'h2d: sel = {1'b1, `RVV_MDU_MAC}    ;  // vmacc.vv
            6'h2f: sel = {1'b1, `RVV_MDU_NMSAC}  ;  // vnmsac.vv
            default: ;
            endcase
        end
        3'b100: begin                   // OPIVX
            case (funct6)
            6'h00: sel = {1'b1, {1{1'b0}}, `RVV_ALU_ADD};  // vadd.vv
            6'h02: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SUB};  // vsub.vv
            6'h03: sel = {1'b1, {1{1'b0}}, `RVV_ALU_RSUB};  // vrsub.vx
            6'h04: sel = {1'b1, {1{1'b0}}, `RVV_ALU_MINU};  // vminu.vv
            6'h05: sel = {1'b1, {1{1'b0}}, `RVV_ALU_MIN};  // vmin.vv
            6'h06: sel = {1'b1, {1{1'b0}}, `RVV_ALU_MAXU};  // vmaxu.vv
            6'h07: sel = {1'b1, {1{1'b0}}, `RVV_ALU_MAX};  // vmax.vv
            6'h09: sel = {1'b1, {1{1'b0}}, `RVV_ALU_AND};  // vand.vv
            6'h0a: sel = {1'b1, {1{1'b0}}, `RVV_ALU_OR};  // vor.vv
            6'h0b: sel = {1'b1, {1{1'b0}}, `RVV_ALU_XOR};  // vxor.vv
            6'h14: sel = {1'b1, {1{1'b0}}, `RVV_ALU_ROR};  // vror.vv
            6'h15: sel = {1'b1, {1{1'b0}}, `RVV_ALU_ROL};  // vrol.vv
            6'h18: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SEQ};  // vmseq.vv
            6'h19: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SNE};  // vmsne.vv
            6'h1a: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SLTU};  // vmsltu.vv
            6'h1b: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SLT};  // vmslt.vv
            6'h1c: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SLEU};  // vmsleu.vv
            6'h1d: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SLE};  // vmsle.vv
            6'h1e: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SGTU};  // vmsgtu.vx
            6'h1f: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SGT};  // vmsgt.vx
            6'h20: sel = {1'b1, `RVV_ALU_SADDU}  ;  // vsaddu.vv
            6'h21: sel = {1'b1, `RVV_ALU_SADD}   ;  // vsadd.vv
            6'h22: sel = {1'b1, `RVV_ALU_SSUBU}  ;  // vssubu.vv
            6'h23: sel = {1'b1, `RVV_ALU_SSUB}   ;  // vssub.vv
            6'h25: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SLL};  // vsll.vv
            6'h28: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SRL};  // vsrl.vv
            6'h29: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SRA};  // vsra.vv
            6'h2a: sel = {1'b1, `RVV_ALU_SSRL}   ;  // vssrl.vv
            6'h2b: sel = {1'b1, `RVV_ALU_SSRA}   ;  // vssra.vv
            default: ;
            endcase
        end
        3'b011: begin                   // OPIVI
            case (funct6)
            6'h00: sel = {1'b1, {1{1'b0}}, `RVV_ALU_ADD};  // vadd.vv
            6'h03: sel = {1'b1, {1{1'b0}}, `RVV_ALU_RSUB};  // vrsub.vx
            6'h09: sel = {1'b1, {1{1'b0}}, `RVV_ALU_AND};  // vand.vv
            6'h0a: sel = {1'b1, {1{1'b0}}, `RVV_ALU_OR};  // vor.vv
            6'h0b: sel = {1'b1, {1{1'b0}}, `RVV_ALU_XOR};  // vxor.vv
            6'h14: sel = {1'b1, {1{1'b0}}, `RVV_ALU_ROR};  // vror.vv
            6'h15: sel = {1'b1, {1{1'b0}}, `RVV_ALU_ROR};  // vror.vv
            6'h18: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SEQ};  // vmseq.vv
            6'h19: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SNE};  // vmsne.vv
            6'h1c: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SLEU};  // vmsleu.vv
            6'h1d: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SLE};  // vmsle.vv
            6'h1e: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SGTU};  // vmsgtu.vx
            6'h1f: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SGT};  // vmsgt.vx
            6'h20: sel = {1'b1, `RVV_ALU_SADDU}  ;  // vsaddu.vv
            6'h21: sel = {1'b1, `RVV_ALU_SADD}   ;  // vsadd.vv
            6'h25: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SLL};  // vsll.vv
            6'h28: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SRL};  // vsrl.vv
            6'h29: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SRA};  // vsra.vv
            6'h2a: sel = {1'b1, `RVV_ALU_SSRL}   ;  // vssrl.vv
            6'h2b: sel = {1'b1, `RVV_ALU_SSRA}   ;  // vssra.vv
            default: ;
            endcase
        end
        default: ;
        endcase
    end
endmodule

`ifndef SYNTHESIS
// Golden tuples for the unit test.  Layout: [20:18] form, [17:12] funct6,
// [11] vm required, [10:6] vs2 predicate value, [5:0] uop_op.  A test
// that needs to know whether an encoding is executable asks this array
// rather than keeping another list.
module aq_rvv_isa_golden (
    input  [6:0]  i,
    output reg [20:0] g
);
    always @(*) begin
        g = 21'd0;
        case (i)
         0: g = {3'b000, 6'h00, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_ADD }; // vadd.vv
         1: g = {3'b000, 6'h02, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SUB }; // vsub.vv
         2: g = {3'b000, 6'h04, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_MINU}; // vminu.vv
         3: g = {3'b000, 6'h05, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_MIN }; // vmin.vv
         4: g = {3'b000, 6'h06, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_MAXU}; // vmaxu.vv
         5: g = {3'b000, 6'h07, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_MAX }; // vmax.vv
         6: g = {3'b000, 6'h09, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_AND }; // vand.vv
         7: g = {3'b000, 6'h0a, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_OR  }; // vor.vv
         8: g = {3'b000, 6'h0b, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_XOR }; // vxor.vv
         9: g = {3'b000, 6'h14, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_ROR }; // vror.vv
        10: g = {3'b000, 6'h15, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_ROL }; // vrol.vv
        11: g = {3'b000, 6'h17, 1'b1, 5'd0, {1{1'b0}}, `RVV_ALU_MV  }; // vmv.v.v
        12: g = {3'b000, 6'h18, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SEQ }; // vmseq.vv
        13: g = {3'b000, 6'h19, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SNE }; // vmsne.vv
        14: g = {3'b000, 6'h1a, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SLTU}; // vmsltu.vv
        15: g = {3'b000, 6'h1b, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SLT }; // vmslt.vv
        16: g = {3'b000, 6'h1c, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SLEU}; // vmsleu.vv
        17: g = {3'b000, 6'h1d, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SLE }; // vmsle.vv
        18: g = {3'b000, 6'h20, 1'b0, 5'd2, `RVV_ALU_SADDU          }; // vsaddu.vv
        19: g = {3'b000, 6'h21, 1'b0, 5'd2, `RVV_ALU_SADD           }; // vsadd.vv
        20: g = {3'b000, 6'h22, 1'b0, 5'd2, `RVV_ALU_SSUBU          }; // vssubu.vv
        21: g = {3'b000, 6'h23, 1'b0, 5'd2, `RVV_ALU_SSUB           }; // vssub.vv
        22: g = {3'b000, 6'h25, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SLL }; // vsll.vv
        23: g = {3'b000, 6'h28, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SRL }; // vsrl.vv
        24: g = {3'b000, 6'h29, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SRA }; // vsra.vv
        25: g = {3'b000, 6'h2a, 1'b0, 5'd2, `RVV_ALU_SSRL           }; // vssrl.vv
        26: g = {3'b000, 6'h2b, 1'b0, 5'd2, `RVV_ALU_SSRA           }; // vssra.vv
        27: g = {3'b010, 6'h08, 1'b0, 5'd2, `RVV_ALU_VAADDU         }; // vaaddu.vv
        28: g = {3'b010, 6'h09, 1'b0, 5'd2, `RVV_ALU_VAADD          }; // vaadd.vv
        29: g = {3'b010, 6'h0a, 1'b0, 5'd2, `RVV_ALU_VASUBU         }; // vasubu.vv
        30: g = {3'b010, 6'h0b, 1'b0, 5'd2, `RVV_ALU_VASUB          }; // vasub.vv
        31: g = {3'b010, 6'h20, 1'b0, 5'd2, `RVV_MDU_DIVU           }; // vdivu.vv
        32: g = {3'b010, 6'h21, 1'b0, 5'd2, `RVV_MDU_DIV            }; // vdiv.vv
        33: g = {3'b010, 6'h22, 1'b0, 5'd2, `RVV_MDU_REMU           }; // vremu.vv
        34: g = {3'b010, 6'h23, 1'b0, 5'd2, `RVV_MDU_REM            }; // vrem.vv
        35: g = {3'b010, 6'h24, 1'b0, 5'd2, `RVV_MDU_MULHU          }; // vmulhu.vv
        36: g = {3'b010, 6'h25, 1'b0, 5'd2, `RVV_MDU_MUL            }; // vmul.vv
        37: g = {3'b010, 6'h26, 1'b0, 5'd2, `RVV_MDU_MULHSU         }; // vmulhsu.vv
        38: g = {3'b010, 6'h27, 1'b0, 5'd2, `RVV_MDU_MULH           }; // vmulh.vv
        39: g = {3'b010, 6'h29, 1'b0, 5'd2, `RVV_MDU_MADD           }; // vmadd.vv
        40: g = {3'b010, 6'h2b, 1'b0, 5'd2, `RVV_MDU_NMSUB          }; // vnmsub.vv
        41: g = {3'b010, 6'h2d, 1'b0, 5'd2, `RVV_MDU_MAC            }; // vmacc.vv
        42: g = {3'b010, 6'h2f, 1'b0, 5'd2, `RVV_MDU_NMSAC          }; // vnmsac.vv
        43: g = {3'b110, 6'h08, 1'b0, 5'd2, `RVV_ALU_VAADDU         }; // vaaddu.vv
        44: g = {3'b110, 6'h09, 1'b0, 5'd2, `RVV_ALU_VAADD          }; // vaadd.vv
        45: g = {3'b110, 6'h0a, 1'b0, 5'd2, `RVV_ALU_VASUBU         }; // vasubu.vv
        46: g = {3'b110, 6'h0b, 1'b0, 5'd2, `RVV_ALU_VASUB          }; // vasub.vv
        47: g = {3'b110, 6'h20, 1'b0, 5'd2, `RVV_MDU_DIVU           }; // vdivu.vv
        48: g = {3'b110, 6'h21, 1'b0, 5'd2, `RVV_MDU_DIV            }; // vdiv.vv
        49: g = {3'b110, 6'h22, 1'b0, 5'd2, `RVV_MDU_REMU           }; // vremu.vv
        50: g = {3'b110, 6'h23, 1'b0, 5'd2, `RVV_MDU_REM            }; // vrem.vv
        51: g = {3'b110, 6'h24, 1'b0, 5'd2, `RVV_MDU_MULHU          }; // vmulhu.vv
        52: g = {3'b110, 6'h25, 1'b0, 5'd2, `RVV_MDU_MUL            }; // vmul.vv
        53: g = {3'b110, 6'h26, 1'b0, 5'd2, `RVV_MDU_MULHSU         }; // vmulhsu.vv
        54: g = {3'b110, 6'h27, 1'b0, 5'd2, `RVV_MDU_MULH           }; // vmulh.vv
        55: g = {3'b110, 6'h29, 1'b0, 5'd2, `RVV_MDU_MADD           }; // vmadd.vv
        56: g = {3'b110, 6'h2b, 1'b0, 5'd2, `RVV_MDU_NMSUB          }; // vnmsub.vv
        57: g = {3'b110, 6'h2d, 1'b0, 5'd2, `RVV_MDU_MAC            }; // vmacc.vv
        58: g = {3'b110, 6'h2f, 1'b0, 5'd2, `RVV_MDU_NMSAC          }; // vnmsac.vv
        59: g = {3'b100, 6'h00, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_ADD }; // vadd.vv
        60: g = {3'b100, 6'h02, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SUB }; // vsub.vv
        61: g = {3'b100, 6'h03, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_RSUB}; // vrsub.vx
        62: g = {3'b100, 6'h04, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_MINU}; // vminu.vv
        63: g = {3'b100, 6'h05, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_MIN }; // vmin.vv
        64: g = {3'b100, 6'h06, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_MAXU}; // vmaxu.vv
        65: g = {3'b100, 6'h07, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_MAX }; // vmax.vv
        66: g = {3'b100, 6'h09, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_AND }; // vand.vv
        67: g = {3'b100, 6'h0a, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_OR  }; // vor.vv
        68: g = {3'b100, 6'h0b, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_XOR }; // vxor.vv
        69: g = {3'b100, 6'h14, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_ROR }; // vror.vv
        70: g = {3'b100, 6'h15, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_ROL }; // vrol.vv
        71: g = {3'b100, 6'h18, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SEQ }; // vmseq.vv
        72: g = {3'b100, 6'h19, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SNE }; // vmsne.vv
        73: g = {3'b100, 6'h1a, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SLTU}; // vmsltu.vv
        74: g = {3'b100, 6'h1b, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SLT }; // vmslt.vv
        75: g = {3'b100, 6'h1c, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SLEU}; // vmsleu.vv
        76: g = {3'b100, 6'h1d, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SLE }; // vmsle.vv
        77: g = {3'b100, 6'h1e, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SGTU}; // vmsgtu.vx
        78: g = {3'b100, 6'h1f, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SGT }; // vmsgt.vx
        79: g = {3'b100, 6'h20, 1'b0, 5'd2, `RVV_ALU_SADDU          }; // vsaddu.vv
        80: g = {3'b100, 6'h21, 1'b0, 5'd2, `RVV_ALU_SADD           }; // vsadd.vv
        81: g = {3'b100, 6'h22, 1'b0, 5'd2, `RVV_ALU_SSUBU          }; // vssubu.vv
        82: g = {3'b100, 6'h23, 1'b0, 5'd2, `RVV_ALU_SSUB           }; // vssub.vv
        83: g = {3'b100, 6'h25, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SLL }; // vsll.vv
        84: g = {3'b100, 6'h28, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SRL }; // vsrl.vv
        85: g = {3'b100, 6'h29, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SRA }; // vsra.vv
        86: g = {3'b100, 6'h2a, 1'b0, 5'd2, `RVV_ALU_SSRL           }; // vssrl.vv
        87: g = {3'b100, 6'h2b, 1'b0, 5'd2, `RVV_ALU_SSRA           }; // vssra.vv
        88: g = {3'b011, 6'h00, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_ADD }; // vadd.vv
        89: g = {3'b011, 6'h03, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_RSUB}; // vrsub.vx
        90: g = {3'b011, 6'h09, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_AND }; // vand.vv
        91: g = {3'b011, 6'h0a, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_OR  }; // vor.vv
        92: g = {3'b011, 6'h0b, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_XOR }; // vxor.vv
        93: g = {3'b011, 6'h14, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_ROR }; // vror.vv
        94: g = {3'b011, 6'h15, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_ROR }; // vror.vv
        95: g = {3'b011, 6'h18, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SEQ }; // vmseq.vv
        96: g = {3'b011, 6'h19, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SNE }; // vmsne.vv
        97: g = {3'b011, 6'h1c, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SLEU}; // vmsleu.vv
        98: g = {3'b011, 6'h1d, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SLE }; // vmsle.vv
        99: g = {3'b011, 6'h1e, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SGTU}; // vmsgtu.vx
        100: g = {3'b011, 6'h1f, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SGT }; // vmsgt.vx
        101: g = {3'b011, 6'h20, 1'b0, 5'd2, `RVV_ALU_SADDU          }; // vsaddu.vv
        102: g = {3'b011, 6'h21, 1'b0, 5'd2, `RVV_ALU_SADD           }; // vsadd.vv
        103: g = {3'b011, 6'h25, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SLL }; // vsll.vv
        104: g = {3'b011, 6'h28, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SRL }; // vsrl.vv
        105: g = {3'b011, 6'h29, 1'b0, 5'd2, {1{1'b0}}, `RVV_ALU_SRA }; // vsra.vv
        106: g = {3'b011, 6'h2a, 1'b0, 5'd2, `RVV_ALU_SSRL           }; // vssrl.vv
        107: g = {3'b011, 6'h2b, 1'b0, 5'd2, `RVV_ALU_SSRA           }; // vssra.vv
        default: ;
        endcase
    end
endmodule
`endif
