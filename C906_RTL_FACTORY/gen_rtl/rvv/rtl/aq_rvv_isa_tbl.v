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
`define AQ_RVV_ISA_N 188        // rows in the table below
`endif

// 188 executable encodings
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
//   vsmul.vv      OPIVV funct6=0x27 vm=any guard=none  -> RVV_ALU_VSMUL
//   vsrl.vv       OPIVV funct6=0x28 vm=any guard=none  -> RVV_ALU_SRL
//   vsra.vv       OPIVV funct6=0x29 vm=any guard=none  -> RVV_ALU_SRA
//   vssrl.vv      OPIVV funct6=0x2a vm=any guard=none  -> RVV_ALU_SSRL
//   vssra.vv      OPIVV funct6=0x2b vm=any guard=none  -> RVV_ALU_SSRA
//   vnsrl.wv      OPIVV funct6=0x2c vm=any guard=none  -> RVV_ALU_VNSRL
//   vnsra.wv      OPIVV funct6=0x2d vm=any guard=none  -> RVV_ALU_VNSRA
//   vnclipu.wv    OPIVV funct6=0x2e vm=any guard=none  -> RVV_ALU_VNCLIPU
//   vnclip.wv     OPIVV funct6=0x2f vm=any guard=none  -> RVV_ALU_VNCLIP
//   vwsll.vv      OPIVV funct6=0x35 vm=any guard=none  -> RVV_ALU_VWSLL
//   vaaddu.vv     OPMVV funct6=0x08 vm=any guard=none  -> RVV_ALU_VAADDU
//   vaadd.vv      OPMVV funct6=0x09 vm=any guard=none  -> RVV_ALU_VAADD
//   vasubu.vv     OPMVV funct6=0x0a vm=any guard=none  -> RVV_ALU_VASUBU
//   vasub.vv      OPMVV funct6=0x0b vm=any guard=none  -> RVV_ALU_VASUB
//   vzext.vf8     OPMVV funct6=0x12 vm=any vs1=2       -> RVV_ALU_VZEXT
//   vsext.vf8     OPMVV funct6=0x12 vm=any vs1=3       -> RVV_ALU_VSEXT
//   vzext.vf4     OPMVV funct6=0x12 vm=any vs1=4       -> RVV_ALU_VZEXT
//   vsext.vf4     OPMVV funct6=0x12 vm=any vs1=5       -> RVV_ALU_VSEXT
//   vzext.vf2     OPMVV funct6=0x12 vm=any vs1=6       -> RVV_ALU_VZEXT
//   vsext.vf2     OPMVV funct6=0x12 vm=any vs1=7       -> RVV_ALU_VSEXT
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
//   vwaddu.vv     OPMVV funct6=0x30 vm=any guard=none  -> RVV_ALU_WADDU
//   vwadd.vv      OPMVV funct6=0x31 vm=any guard=none  -> RVV_ALU_WADD
//   vwsubu.vv     OPMVV funct6=0x32 vm=any guard=none  -> RVV_ALU_WSUBU
//   vwsub.vv      OPMVV funct6=0x33 vm=any guard=none  -> RVV_ALU_WSUB
//   vwaddu.wv     OPMVV funct6=0x34 vm=any guard=none  -> RVV_ALU_WADDUW
//   vwadd.wv      OPMVV funct6=0x35 vm=any guard=none  -> RVV_ALU_WADDW
//   vwsubu.wv     OPMVV funct6=0x36 vm=any guard=none  -> RVV_ALU_WSUBUW
//   vwsub.wv      OPMVV funct6=0x37 vm=any guard=none  -> RVV_ALU_WSUBW
//   vwmulu.vv     OPMVV funct6=0x38 vm=any guard=none  -> RVV_MDU_WMULU
//   vwmulsu.vv    OPMVV funct6=0x3a vm=any guard=none  -> RVV_MDU_WMULSU
//   vwmul.vv      OPMVV funct6=0x3b vm=any guard=none  -> RVV_MDU_WMUL
//   vwmaccu.vv    OPMVV funct6=0x3c vm=any guard=none  -> RVV_MDU_WMACCU
//   vwmacc.vv     OPMVV funct6=0x3d vm=any guard=none  -> RVV_MDU_WMACC
//   vwmaccsu.vv   OPMVV funct6=0x3f vm=any guard=none  -> RVV_MDU_WMACCSU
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
//   vwaddu.vv     OPMVX funct6=0x30 vm=any guard=none  -> RVV_ALU_WADDU
//   vwadd.vv      OPMVX funct6=0x31 vm=any guard=none  -> RVV_ALU_WADD
//   vwsubu.vv     OPMVX funct6=0x32 vm=any guard=none  -> RVV_ALU_WSUBU
//   vwsub.vv      OPMVX funct6=0x33 vm=any guard=none  -> RVV_ALU_WSUB
//   vwaddu.wv     OPMVX funct6=0x34 vm=any guard=none  -> RVV_ALU_WADDUW
//   vwadd.wv      OPMVX funct6=0x35 vm=any guard=none  -> RVV_ALU_WADDW
//   vwsubu.wv     OPMVX funct6=0x36 vm=any guard=none  -> RVV_ALU_WSUBUW
//   vwsub.wv      OPMVX funct6=0x37 vm=any guard=none  -> RVV_ALU_WSUBW
//   vwmulu.vv     OPMVX funct6=0x38 vm=any guard=none  -> RVV_MDU_WMULU
//   vwmulsu.vv    OPMVX funct6=0x3a vm=any guard=none  -> RVV_MDU_WMULSU
//   vwmul.vv      OPMVX funct6=0x3b vm=any guard=none  -> RVV_MDU_WMUL
//   vwmaccu.vv    OPMVX funct6=0x3c vm=any guard=none  -> RVV_MDU_WMACCU
//   vwmacc.vv     OPMVX funct6=0x3d vm=any guard=none  -> RVV_MDU_WMACC
//   vwmaccus.vx   OPMVX funct6=0x3e vm=any guard=none  -> RVV_MDU_WMACCUS
//   vwmaccsu.vv   OPMVX funct6=0x3f vm=any guard=none  -> RVV_MDU_WMACCSU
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
//   vsmul.vv      OPIVX funct6=0x27 vm=any guard=none  -> RVV_ALU_VSMUL
//   vsrl.vv       OPIVX funct6=0x28 vm=any guard=none  -> RVV_ALU_SRL
//   vsra.vv       OPIVX funct6=0x29 vm=any guard=none  -> RVV_ALU_SRA
//   vssrl.vv      OPIVX funct6=0x2a vm=any guard=none  -> RVV_ALU_SSRL
//   vssra.vv      OPIVX funct6=0x2b vm=any guard=none  -> RVV_ALU_SSRA
//   vnsrl.wv      OPIVX funct6=0x2c vm=any guard=none  -> RVV_ALU_VNSRL
//   vnsra.wv      OPIVX funct6=0x2d vm=any guard=none  -> RVV_ALU_VNSRA
//   vnclipu.wv    OPIVX funct6=0x2e vm=any guard=none  -> RVV_ALU_VNCLIPU
//   vnclip.wv     OPIVX funct6=0x2f vm=any guard=none  -> RVV_ALU_VNCLIP
//   vwsll.vv      OPIVX funct6=0x35 vm=any guard=none  -> RVV_ALU_VWSLL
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
//   vnsrl.wv      OPIVI funct6=0x2c vm=any guard=none  -> RVV_ALU_VNSRL
//   vnsra.wv      OPIVI funct6=0x2d vm=any guard=none  -> RVV_ALU_VNSRA
//   vnclipu.wv    OPIVI funct6=0x2e vm=any guard=none  -> RVV_ALU_VNCLIPU
//   vnclip.wv     OPIVI funct6=0x2f vm=any guard=none  -> RVV_ALU_VNCLIP
//   vwsll.vv      OPIVI funct6=0x35 vm=any guard=none  -> RVV_ALU_VWSLL
//   vfmul.vv      OPFVV funct6=0x24 vm=any guard=none  -> RVV_FPU_MUL
//   vfmadd.vv     OPFVV funct6=0x28 vm=any guard=none  -> RVV_FPU_MADD
//   vfnmadd.vv    OPFVV funct6=0x29 vm=any guard=none  -> RVV_FPU_NMADD
//   vfmsub.vv     OPFVV funct6=0x2a vm=any guard=none  -> RVV_FPU_MSUB
//   vfnmsub.vv    OPFVV funct6=0x2b vm=any guard=none  -> RVV_FPU_NMSUB
//   vfmacc.vv     OPFVV funct6=0x2c vm=any guard=none  -> RVV_FPU_MACC
//   vfnmacc.vv    OPFVV funct6=0x2d vm=any guard=none  -> RVV_FPU_NMACC
//   vfmsac.vv     OPFVV funct6=0x2e vm=any guard=none  -> RVV_FPU_MSAC
//   vfnmsac.vv    OPFVV funct6=0x2f vm=any guard=none  -> RVV_FPU_NMSAC
//   vfwmul.vv     OPFVV funct6=0x38 vm=any guard=none  -> RVV_FPU_WMUL
//   vfwmacc.vv    OPFVV funct6=0x3c vm=any guard=none  -> RVV_FPU_WMACC
//   vfwnmacc.vv   OPFVV funct6=0x3d vm=any guard=none  -> RVV_FPU_WNMACC
//   vfwmsac.vv    OPFVV funct6=0x3e vm=any guard=none  -> RVV_FPU_WMSAC
//   vfwnmsac.vv   OPFVV funct6=0x3f vm=any guard=none  -> RVV_FPU_WNMSAC
//   vfmul.vv      OPFVF funct6=0x24 vm=any guard=none  -> RVV_FPU_MUL
//   vfmadd.vv     OPFVF funct6=0x28 vm=any guard=none  -> RVV_FPU_MADD
//   vfnmadd.vv    OPFVF funct6=0x29 vm=any guard=none  -> RVV_FPU_NMADD
//   vfmsub.vv     OPFVF funct6=0x2a vm=any guard=none  -> RVV_FPU_MSUB
//   vfnmsub.vv    OPFVF funct6=0x2b vm=any guard=none  -> RVV_FPU_NMSUB
//   vfmacc.vv     OPFVF funct6=0x2c vm=any guard=none  -> RVV_FPU_MACC
//   vfnmacc.vv    OPFVF funct6=0x2d vm=any guard=none  -> RVV_FPU_NMACC
//   vfmsac.vv     OPFVF funct6=0x2e vm=any guard=none  -> RVV_FPU_MSAC
//   vfnmsac.vv    OPFVF funct6=0x2f vm=any guard=none  -> RVV_FPU_NMSAC
//   vfwmul.vv     OPFVF funct6=0x38 vm=any guard=none  -> RVV_FPU_WMUL
//   vfwmacc.vv    OPFVF funct6=0x3c vm=any guard=none  -> RVV_FPU_WMACC
//   vfwnmacc.vv   OPFVF funct6=0x3d vm=any guard=none  -> RVV_FPU_WNMACC
//   vfwmsac.vv    OPFVF funct6=0x3e vm=any guard=none  -> RVV_FPU_WMSAC
//   vfwnmsac.vv   OPFVF funct6=0x3f vm=any guard=none  -> RVV_FPU_WNMSAC
//
module aq_rvv_isa_tbl (
    input      [2:0] form,
    input      [5:0] funct6,
    input            vm,
    input      [4:0] vs2,
    input      [4:0] vs1,
    output reg [7:0] sel             // {supported, uop_op[6:0]}
);
    always @(*) begin
        sel = 8'd0;
        case (form)
        3'b000: begin                   // OPIVV
            case (funct6)
            6'h00: sel = {1'b1, {2{1'b0}}, `RVV_ALU_ADD};  // vadd.vv
            6'h02: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SUB};  // vsub.vv
            6'h04: sel = {1'b1, {2{1'b0}}, `RVV_ALU_MINU};  // vminu.vv
            6'h05: sel = {1'b1, {2{1'b0}}, `RVV_ALU_MIN};  // vmin.vv
            6'h06: sel = {1'b1, {2{1'b0}}, `RVV_ALU_MAXU};  // vmaxu.vv
            6'h07: sel = {1'b1, {2{1'b0}}, `RVV_ALU_MAX};  // vmax.vv
            6'h09: sel = {1'b1, {2{1'b0}}, `RVV_ALU_AND};  // vand.vv
            6'h0a: sel = {1'b1, {2{1'b0}}, `RVV_ALU_OR};  // vor.vv
            6'h0b: sel = {1'b1, {2{1'b0}}, `RVV_ALU_XOR};  // vxor.vv
            6'h14: sel = {1'b1, {2{1'b0}}, `RVV_ALU_ROR};  // vror.vv
            6'h15: sel = {1'b1, {2{1'b0}}, `RVV_ALU_ROL};  // vrol.vv
            6'h17: begin
                if (vm && (vs2 == 5'd0))
                    sel = {1'b1, {2{1'b0}}, `RVV_ALU_MV}; // vmv.v.v
            end
            6'h18: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SEQ};  // vmseq.vv
            6'h19: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SNE};  // vmsne.vv
            6'h1a: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SLTU};  // vmsltu.vv
            6'h1b: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SLT};  // vmslt.vv
            6'h1c: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SLEU};  // vmsleu.vv
            6'h1d: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SLE};  // vmsle.vv
            6'h20: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SADDU};  // vsaddu.vv
            6'h21: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SADD};  // vsadd.vv
            6'h22: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SSUBU};  // vssubu.vv
            6'h23: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SSUB};  // vssub.vv
            6'h25: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SLL};  // vsll.vv
            6'h27: sel = {1'b1, `RVV_ALU_VSMUL}      ;  // vsmul.vv
            6'h28: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SRL};  // vsrl.vv
            6'h29: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SRA};  // vsra.vv
            6'h2a: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SSRL};  // vssrl.vv
            6'h2b: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SSRA};  // vssra.vv
            6'h2c: sel = {1'b1, `RVV_ALU_VNSRL}      ;  // vnsrl.wv
            6'h2d: sel = {1'b1, `RVV_ALU_VNSRA}      ;  // vnsra.wv
            6'h2e: sel = {1'b1, `RVV_ALU_VNCLIPU}    ;  // vnclipu.wv
            6'h2f: sel = {1'b1, `RVV_ALU_VNCLIP}     ;  // vnclip.wv
            6'h35: sel = {1'b1, `RVV_ALU_VWSLL}      ;  // vwsll.vv
            default: ;
            endcase
        end
        3'b010: begin                   // OPMVV
            case (funct6)
            6'h08: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VAADDU};  // vaaddu.vv
            6'h09: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VAADD};  // vaadd.vv
            6'h0a: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VASUBU};  // vasubu.vv
            6'h0b: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VASUB};  // vasub.vv
            6'h12: begin
                if ((vs1 == 5'd2))
                    sel = {1'b1, `RVV_ALU_VZEXT}      ; // vzext.vf8
                else if ((vs1 == 5'd3))
                    sel = {1'b1, `RVV_ALU_VSEXT}      ; // vsext.vf8
                else if ((vs1 == 5'd4))
                    sel = {1'b1, `RVV_ALU_VZEXT}      ; // vzext.vf4
                else if ((vs1 == 5'd5))
                    sel = {1'b1, `RVV_ALU_VSEXT}      ; // vsext.vf4
                else if ((vs1 == 5'd6))
                    sel = {1'b1, `RVV_ALU_VZEXT}      ; // vzext.vf2
                else if ((vs1 == 5'd7))
                    sel = {1'b1, `RVV_ALU_VSEXT}      ; // vsext.vf2
            end
            6'h20: sel = {1'b1, {1{1'b0}}, `RVV_MDU_DIVU};  // vdivu.vv
            6'h21: sel = {1'b1, {1{1'b0}}, `RVV_MDU_DIV};  // vdiv.vv
            6'h22: sel = {1'b1, {1{1'b0}}, `RVV_MDU_REMU};  // vremu.vv
            6'h23: sel = {1'b1, {1{1'b0}}, `RVV_MDU_REM};  // vrem.vv
            6'h24: sel = {1'b1, {1{1'b0}}, `RVV_MDU_MULHU};  // vmulhu.vv
            6'h25: sel = {1'b1, {1{1'b0}}, `RVV_MDU_MUL};  // vmul.vv
            6'h26: sel = {1'b1, {1{1'b0}}, `RVV_MDU_MULHSU};  // vmulhsu.vv
            6'h27: sel = {1'b1, {1{1'b0}}, `RVV_MDU_MULH};  // vmulh.vv
            6'h29: sel = {1'b1, {1{1'b0}}, `RVV_MDU_MADD};  // vmadd.vv
            6'h2b: sel = {1'b1, {1{1'b0}}, `RVV_MDU_NMSUB};  // vnmsub.vv
            6'h2d: sel = {1'b1, {1{1'b0}}, `RVV_MDU_MAC};  // vmacc.vv
            6'h2f: sel = {1'b1, {1{1'b0}}, `RVV_MDU_NMSAC};  // vnmsac.vv
            6'h30: sel = {1'b1, `RVV_ALU_WADDU}      ;  // vwaddu.vv
            6'h31: sel = {1'b1, `RVV_ALU_WADD}       ;  // vwadd.vv
            6'h32: sel = {1'b1, `RVV_ALU_WSUBU}      ;  // vwsubu.vv
            6'h33: sel = {1'b1, `RVV_ALU_WSUB}       ;  // vwsub.vv
            6'h34: sel = {1'b1, `RVV_ALU_WADDUW}     ;  // vwaddu.wv
            6'h35: sel = {1'b1, `RVV_ALU_WADDW}      ;  // vwadd.wv
            6'h36: sel = {1'b1, `RVV_ALU_WSUBUW}     ;  // vwsubu.wv
            6'h37: sel = {1'b1, `RVV_ALU_WSUBW}      ;  // vwsub.wv
            6'h38: sel = {1'b1, `RVV_MDU_WMULU}      ;  // vwmulu.vv
            6'h3a: sel = {1'b1, `RVV_MDU_WMULSU}     ;  // vwmulsu.vv
            6'h3b: sel = {1'b1, `RVV_MDU_WMUL}       ;  // vwmul.vv
            6'h3c: sel = {1'b1, `RVV_MDU_WMACCU}     ;  // vwmaccu.vv
            6'h3d: sel = {1'b1, `RVV_MDU_WMACC}      ;  // vwmacc.vv
            6'h3f: sel = {1'b1, `RVV_MDU_WMACCSU}    ;  // vwmaccsu.vv
            default: ;
            endcase
        end
        3'b110: begin                   // OPMVX
            case (funct6)
            6'h08: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VAADDU};  // vaaddu.vv
            6'h09: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VAADD};  // vaadd.vv
            6'h0a: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VASUBU};  // vasubu.vv
            6'h0b: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VASUB};  // vasub.vv
            6'h20: sel = {1'b1, {1{1'b0}}, `RVV_MDU_DIVU};  // vdivu.vv
            6'h21: sel = {1'b1, {1{1'b0}}, `RVV_MDU_DIV};  // vdiv.vv
            6'h22: sel = {1'b1, {1{1'b0}}, `RVV_MDU_REMU};  // vremu.vv
            6'h23: sel = {1'b1, {1{1'b0}}, `RVV_MDU_REM};  // vrem.vv
            6'h24: sel = {1'b1, {1{1'b0}}, `RVV_MDU_MULHU};  // vmulhu.vv
            6'h25: sel = {1'b1, {1{1'b0}}, `RVV_MDU_MUL};  // vmul.vv
            6'h26: sel = {1'b1, {1{1'b0}}, `RVV_MDU_MULHSU};  // vmulhsu.vv
            6'h27: sel = {1'b1, {1{1'b0}}, `RVV_MDU_MULH};  // vmulh.vv
            6'h29: sel = {1'b1, {1{1'b0}}, `RVV_MDU_MADD};  // vmadd.vv
            6'h2b: sel = {1'b1, {1{1'b0}}, `RVV_MDU_NMSUB};  // vnmsub.vv
            6'h2d: sel = {1'b1, {1{1'b0}}, `RVV_MDU_MAC};  // vmacc.vv
            6'h2f: sel = {1'b1, {1{1'b0}}, `RVV_MDU_NMSAC};  // vnmsac.vv
            6'h30: sel = {1'b1, `RVV_ALU_WADDU}      ;  // vwaddu.vv
            6'h31: sel = {1'b1, `RVV_ALU_WADD}       ;  // vwadd.vv
            6'h32: sel = {1'b1, `RVV_ALU_WSUBU}      ;  // vwsubu.vv
            6'h33: sel = {1'b1, `RVV_ALU_WSUB}       ;  // vwsub.vv
            6'h34: sel = {1'b1, `RVV_ALU_WADDUW}     ;  // vwaddu.wv
            6'h35: sel = {1'b1, `RVV_ALU_WADDW}      ;  // vwadd.wv
            6'h36: sel = {1'b1, `RVV_ALU_WSUBUW}     ;  // vwsubu.wv
            6'h37: sel = {1'b1, `RVV_ALU_WSUBW}      ;  // vwsub.wv
            6'h38: sel = {1'b1, `RVV_MDU_WMULU}      ;  // vwmulu.vv
            6'h3a: sel = {1'b1, `RVV_MDU_WMULSU}     ;  // vwmulsu.vv
            6'h3b: sel = {1'b1, `RVV_MDU_WMUL}       ;  // vwmul.vv
            6'h3c: sel = {1'b1, `RVV_MDU_WMACCU}     ;  // vwmaccu.vv
            6'h3d: sel = {1'b1, `RVV_MDU_WMACC}      ;  // vwmacc.vv
            6'h3e: sel = {1'b1, `RVV_MDU_WMACCUS}    ;  // vwmaccus.vx
            6'h3f: sel = {1'b1, `RVV_MDU_WMACCSU}    ;  // vwmaccsu.vv
            default: ;
            endcase
        end
        3'b100: begin                   // OPIVX
            case (funct6)
            6'h00: sel = {1'b1, {2{1'b0}}, `RVV_ALU_ADD};  // vadd.vv
            6'h02: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SUB};  // vsub.vv
            6'h03: sel = {1'b1, {2{1'b0}}, `RVV_ALU_RSUB};  // vrsub.vx
            6'h04: sel = {1'b1, {2{1'b0}}, `RVV_ALU_MINU};  // vminu.vv
            6'h05: sel = {1'b1, {2{1'b0}}, `RVV_ALU_MIN};  // vmin.vv
            6'h06: sel = {1'b1, {2{1'b0}}, `RVV_ALU_MAXU};  // vmaxu.vv
            6'h07: sel = {1'b1, {2{1'b0}}, `RVV_ALU_MAX};  // vmax.vv
            6'h09: sel = {1'b1, {2{1'b0}}, `RVV_ALU_AND};  // vand.vv
            6'h0a: sel = {1'b1, {2{1'b0}}, `RVV_ALU_OR};  // vor.vv
            6'h0b: sel = {1'b1, {2{1'b0}}, `RVV_ALU_XOR};  // vxor.vv
            6'h14: sel = {1'b1, {2{1'b0}}, `RVV_ALU_ROR};  // vror.vv
            6'h15: sel = {1'b1, {2{1'b0}}, `RVV_ALU_ROL};  // vrol.vv
            6'h18: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SEQ};  // vmseq.vv
            6'h19: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SNE};  // vmsne.vv
            6'h1a: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SLTU};  // vmsltu.vv
            6'h1b: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SLT};  // vmslt.vv
            6'h1c: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SLEU};  // vmsleu.vv
            6'h1d: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SLE};  // vmsle.vv
            6'h1e: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SGTU};  // vmsgtu.vx
            6'h1f: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SGT};  // vmsgt.vx
            6'h20: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SADDU};  // vsaddu.vv
            6'h21: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SADD};  // vsadd.vv
            6'h22: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SSUBU};  // vssubu.vv
            6'h23: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SSUB};  // vssub.vv
            6'h25: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SLL};  // vsll.vv
            6'h27: sel = {1'b1, `RVV_ALU_VSMUL}      ;  // vsmul.vv
            6'h28: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SRL};  // vsrl.vv
            6'h29: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SRA};  // vsra.vv
            6'h2a: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SSRL};  // vssrl.vv
            6'h2b: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SSRA};  // vssra.vv
            6'h2c: sel = {1'b1, `RVV_ALU_VNSRL}      ;  // vnsrl.wv
            6'h2d: sel = {1'b1, `RVV_ALU_VNSRA}      ;  // vnsra.wv
            6'h2e: sel = {1'b1, `RVV_ALU_VNCLIPU}    ;  // vnclipu.wv
            6'h2f: sel = {1'b1, `RVV_ALU_VNCLIP}     ;  // vnclip.wv
            6'h35: sel = {1'b1, `RVV_ALU_VWSLL}      ;  // vwsll.vv
            default: ;
            endcase
        end
        3'b011: begin                   // OPIVI
            case (funct6)
            6'h00: sel = {1'b1, {2{1'b0}}, `RVV_ALU_ADD};  // vadd.vv
            6'h03: sel = {1'b1, {2{1'b0}}, `RVV_ALU_RSUB};  // vrsub.vx
            6'h09: sel = {1'b1, {2{1'b0}}, `RVV_ALU_AND};  // vand.vv
            6'h0a: sel = {1'b1, {2{1'b0}}, `RVV_ALU_OR};  // vor.vv
            6'h0b: sel = {1'b1, {2{1'b0}}, `RVV_ALU_XOR};  // vxor.vv
            6'h14: sel = {1'b1, {2{1'b0}}, `RVV_ALU_ROR};  // vror.vv
            6'h15: sel = {1'b1, {2{1'b0}}, `RVV_ALU_ROR};  // vror.vv
            6'h18: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SEQ};  // vmseq.vv
            6'h19: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SNE};  // vmsne.vv
            6'h1c: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SLEU};  // vmsleu.vv
            6'h1d: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SLE};  // vmsle.vv
            6'h1e: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SGTU};  // vmsgtu.vx
            6'h1f: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SGT};  // vmsgt.vx
            6'h20: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SADDU};  // vsaddu.vv
            6'h21: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SADD};  // vsadd.vv
            6'h25: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SLL};  // vsll.vv
            6'h28: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SRL};  // vsrl.vv
            6'h29: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SRA};  // vsra.vv
            6'h2a: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SSRL};  // vssrl.vv
            6'h2b: sel = {1'b1, {1{1'b0}}, `RVV_ALU_SSRA};  // vssra.vv
            6'h2c: sel = {1'b1, `RVV_ALU_VNSRL}      ;  // vnsrl.wv
            6'h2d: sel = {1'b1, `RVV_ALU_VNSRA}      ;  // vnsra.wv
            6'h2e: sel = {1'b1, `RVV_ALU_VNCLIPU}    ;  // vnclipu.wv
            6'h2f: sel = {1'b1, `RVV_ALU_VNCLIP}     ;  // vnclip.wv
            6'h35: sel = {1'b1, `RVV_ALU_VWSLL}      ;  // vwsll.vv
            default: ;
            endcase
        end
        3'b001: begin                   // OPFVV
            case (funct6)
            6'h24: sel = {1'b1, `RVV_FPU_MUL}        ;  // vfmul.vv
            6'h28: sel = {1'b1, `RVV_FPU_MADD}       ;  // vfmadd.vv
            6'h29: sel = {1'b1, `RVV_FPU_NMADD}      ;  // vfnmadd.vv
            6'h2a: sel = {1'b1, `RVV_FPU_MSUB}       ;  // vfmsub.vv
            6'h2b: sel = {1'b1, `RVV_FPU_NMSUB}      ;  // vfnmsub.vv
            6'h2c: sel = {1'b1, `RVV_FPU_MACC}       ;  // vfmacc.vv
            6'h2d: sel = {1'b1, `RVV_FPU_NMACC}      ;  // vfnmacc.vv
            6'h2e: sel = {1'b1, `RVV_FPU_MSAC}       ;  // vfmsac.vv
            6'h2f: sel = {1'b1, `RVV_FPU_NMSAC}      ;  // vfnmsac.vv
            6'h38: sel = {1'b1, `RVV_FPU_WMUL}       ;  // vfwmul.vv
            6'h3c: sel = {1'b1, `RVV_FPU_WMACC}      ;  // vfwmacc.vv
            6'h3d: sel = {1'b1, `RVV_FPU_WNMACC}     ;  // vfwnmacc.vv
            6'h3e: sel = {1'b1, `RVV_FPU_WMSAC}      ;  // vfwmsac.vv
            6'h3f: sel = {1'b1, `RVV_FPU_WNMSAC}     ;  // vfwnmsac.vv
            default: ;
            endcase
        end
        3'b101: begin                   // OPFVF
            case (funct6)
            6'h24: sel = {1'b1, `RVV_FPU_MUL}        ;  // vfmul.vv
            6'h28: sel = {1'b1, `RVV_FPU_MADD}       ;  // vfmadd.vv
            6'h29: sel = {1'b1, `RVV_FPU_NMADD}      ;  // vfnmadd.vv
            6'h2a: sel = {1'b1, `RVV_FPU_MSUB}       ;  // vfmsub.vv
            6'h2b: sel = {1'b1, `RVV_FPU_NMSUB}      ;  // vfnmsub.vv
            6'h2c: sel = {1'b1, `RVV_FPU_MACC}       ;  // vfmacc.vv
            6'h2d: sel = {1'b1, `RVV_FPU_NMACC}      ;  // vfnmacc.vv
            6'h2e: sel = {1'b1, `RVV_FPU_MSAC}       ;  // vfmsac.vv
            6'h2f: sel = {1'b1, `RVV_FPU_NMSAC}      ;  // vfnmsac.vv
            6'h38: sel = {1'b1, `RVV_FPU_WMUL}       ;  // vfwmul.vv
            6'h3c: sel = {1'b1, `RVV_FPU_WMACC}      ;  // vfwmacc.vv
            6'h3d: sel = {1'b1, `RVV_FPU_WNMACC}     ;  // vfwnmacc.vv
            6'h3e: sel = {1'b1, `RVV_FPU_WMSAC}      ;  // vfwmsac.vv
            6'h3f: sel = {1'b1, `RVV_FPU_WNMSAC}     ;  // vfwnmsac.vv
            default: ;
            endcase
        end
        default: ;
        endcase
    end
endmodule

`ifndef SYNTHESIS
// Golden tuples for the unit test.  Layout: [21:19] form, [18:13] funct6,
// [12] vm required, [11:7] predicate value (vs2 value for vs2=0 and
// unconstrained rows; vs1 selector for the extension rows), [6:0] uop_op.
// A test that needs to know whether an encoding is executable asks this
// array rather than keeping another list.
module aq_rvv_isa_golden (
    input  [7:0]  i,
    output reg [21:0] g
);
    always @(*) begin
        g = 22'd0;
        case (i)
         0: g = {3'b000, 6'h00, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_ADD  }; // vadd.vv
         1: g = {3'b000, 6'h02, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SUB  }; // vsub.vv
         2: g = {3'b000, 6'h04, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_MINU }; // vminu.vv
         3: g = {3'b000, 6'h05, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_MIN  }; // vmin.vv
         4: g = {3'b000, 6'h06, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_MAXU }; // vmaxu.vv
         5: g = {3'b000, 6'h07, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_MAX  }; // vmax.vv
         6: g = {3'b000, 6'h09, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_AND  }; // vand.vv
         7: g = {3'b000, 6'h0a, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_OR   }; // vor.vv
         8: g = {3'b000, 6'h0b, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_XOR  }; // vxor.vv
         9: g = {3'b000, 6'h14, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_ROR  }; // vror.vv
        10: g = {3'b000, 6'h15, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_ROL  }; // vrol.vv
        11: g = {3'b000, 6'h17, 1'b1, 5'd0 , {2{1'b0}}, `RVV_ALU_MV   }; // vmv.v.v
        12: g = {3'b000, 6'h18, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SEQ  }; // vmseq.vv
        13: g = {3'b000, 6'h19, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SNE  }; // vmsne.vv
        14: g = {3'b000, 6'h1a, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SLTU }; // vmsltu.vv
        15: g = {3'b000, 6'h1b, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SLT  }; // vmslt.vv
        16: g = {3'b000, 6'h1c, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SLEU }; // vmsleu.vv
        17: g = {3'b000, 6'h1d, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SLE  }; // vmsle.vv
        18: g = {3'b000, 6'h20, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_SADDU}; // vsaddu.vv
        19: g = {3'b000, 6'h21, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_SADD }; // vsadd.vv
        20: g = {3'b000, 6'h22, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_SSUBU}; // vssubu.vv
        21: g = {3'b000, 6'h23, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_SSUB }; // vssub.vv
        22: g = {3'b000, 6'h25, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SLL  }; // vsll.vv
        23: g = {3'b000, 6'h27, 1'b0, 5'd2 , `RVV_ALU_VSMUL           }; // vsmul.vv
        24: g = {3'b000, 6'h28, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SRL  }; // vsrl.vv
        25: g = {3'b000, 6'h29, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SRA  }; // vsra.vv
        26: g = {3'b000, 6'h2a, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_SSRL }; // vssrl.vv
        27: g = {3'b000, 6'h2b, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_SSRA }; // vssra.vv
        28: g = {3'b000, 6'h2c, 1'b0, 5'd2 , `RVV_ALU_VNSRL           }; // vnsrl.wv
        29: g = {3'b000, 6'h2d, 1'b0, 5'd2 , `RVV_ALU_VNSRA           }; // vnsra.wv
        30: g = {3'b000, 6'h2e, 1'b0, 5'd2 , `RVV_ALU_VNCLIPU         }; // vnclipu.wv
        31: g = {3'b000, 6'h2f, 1'b0, 5'd2 , `RVV_ALU_VNCLIP          }; // vnclip.wv
        32: g = {3'b000, 6'h35, 1'b0, 5'd2 , `RVV_ALU_VWSLL           }; // vwsll.vv
        33: g = {3'b010, 6'h08, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_VAADDU}; // vaaddu.vv
        34: g = {3'b010, 6'h09, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_VAADD}; // vaadd.vv
        35: g = {3'b010, 6'h0a, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_VASUBU}; // vasubu.vv
        36: g = {3'b010, 6'h0b, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_VASUB}; // vasub.vv
        37: g = {3'b010, 6'h12, 1'b0, 5'd2 , `RVV_ALU_VZEXT           }; // vzext.vf8
        38: g = {3'b010, 6'h12, 1'b0, 5'd3 , `RVV_ALU_VSEXT           }; // vsext.vf8
        39: g = {3'b010, 6'h12, 1'b0, 5'd4 , `RVV_ALU_VZEXT           }; // vzext.vf4
        40: g = {3'b010, 6'h12, 1'b0, 5'd5 , `RVV_ALU_VSEXT           }; // vsext.vf4
        41: g = {3'b010, 6'h12, 1'b0, 5'd6 , `RVV_ALU_VZEXT           }; // vzext.vf2
        42: g = {3'b010, 6'h12, 1'b0, 5'd7 , `RVV_ALU_VSEXT           }; // vsext.vf2
        43: g = {3'b010, 6'h20, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_DIVU }; // vdivu.vv
        44: g = {3'b010, 6'h21, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_DIV  }; // vdiv.vv
        45: g = {3'b010, 6'h22, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_REMU }; // vremu.vv
        46: g = {3'b010, 6'h23, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_REM  }; // vrem.vv
        47: g = {3'b010, 6'h24, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_MULHU}; // vmulhu.vv
        48: g = {3'b010, 6'h25, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_MUL  }; // vmul.vv
        49: g = {3'b010, 6'h26, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_MULHSU}; // vmulhsu.vv
        50: g = {3'b010, 6'h27, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_MULH }; // vmulh.vv
        51: g = {3'b010, 6'h29, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_MADD }; // vmadd.vv
        52: g = {3'b010, 6'h2b, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_NMSUB}; // vnmsub.vv
        53: g = {3'b010, 6'h2d, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_MAC  }; // vmacc.vv
        54: g = {3'b010, 6'h2f, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_NMSAC}; // vnmsac.vv
        55: g = {3'b010, 6'h30, 1'b0, 5'd2 , `RVV_ALU_WADDU           }; // vwaddu.vv
        56: g = {3'b010, 6'h31, 1'b0, 5'd2 , `RVV_ALU_WADD            }; // vwadd.vv
        57: g = {3'b010, 6'h32, 1'b0, 5'd2 , `RVV_ALU_WSUBU           }; // vwsubu.vv
        58: g = {3'b010, 6'h33, 1'b0, 5'd2 , `RVV_ALU_WSUB            }; // vwsub.vv
        59: g = {3'b010, 6'h34, 1'b0, 5'd2 , `RVV_ALU_WADDUW          }; // vwaddu.wv
        60: g = {3'b010, 6'h35, 1'b0, 5'd2 , `RVV_ALU_WADDW           }; // vwadd.wv
        61: g = {3'b010, 6'h36, 1'b0, 5'd2 , `RVV_ALU_WSUBUW          }; // vwsubu.wv
        62: g = {3'b010, 6'h37, 1'b0, 5'd2 , `RVV_ALU_WSUBW           }; // vwsub.wv
        63: g = {3'b010, 6'h38, 1'b0, 5'd2 , `RVV_MDU_WMULU           }; // vwmulu.vv
        64: g = {3'b010, 6'h3a, 1'b0, 5'd2 , `RVV_MDU_WMULSU          }; // vwmulsu.vv
        65: g = {3'b010, 6'h3b, 1'b0, 5'd2 , `RVV_MDU_WMUL            }; // vwmul.vv
        66: g = {3'b010, 6'h3c, 1'b0, 5'd2 , `RVV_MDU_WMACCU          }; // vwmaccu.vv
        67: g = {3'b010, 6'h3d, 1'b0, 5'd2 , `RVV_MDU_WMACC           }; // vwmacc.vv
        68: g = {3'b010, 6'h3f, 1'b0, 5'd2 , `RVV_MDU_WMACCSU         }; // vwmaccsu.vv
        69: g = {3'b110, 6'h08, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_VAADDU}; // vaaddu.vv
        70: g = {3'b110, 6'h09, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_VAADD}; // vaadd.vv
        71: g = {3'b110, 6'h0a, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_VASUBU}; // vasubu.vv
        72: g = {3'b110, 6'h0b, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_VASUB}; // vasub.vv
        73: g = {3'b110, 6'h20, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_DIVU }; // vdivu.vv
        74: g = {3'b110, 6'h21, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_DIV  }; // vdiv.vv
        75: g = {3'b110, 6'h22, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_REMU }; // vremu.vv
        76: g = {3'b110, 6'h23, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_REM  }; // vrem.vv
        77: g = {3'b110, 6'h24, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_MULHU}; // vmulhu.vv
        78: g = {3'b110, 6'h25, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_MUL  }; // vmul.vv
        79: g = {3'b110, 6'h26, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_MULHSU}; // vmulhsu.vv
        80: g = {3'b110, 6'h27, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_MULH }; // vmulh.vv
        81: g = {3'b110, 6'h29, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_MADD }; // vmadd.vv
        82: g = {3'b110, 6'h2b, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_NMSUB}; // vnmsub.vv
        83: g = {3'b110, 6'h2d, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_MAC  }; // vmacc.vv
        84: g = {3'b110, 6'h2f, 1'b0, 5'd2 , {1{1'b0}}, `RVV_MDU_NMSAC}; // vnmsac.vv
        85: g = {3'b110, 6'h30, 1'b0, 5'd2 , `RVV_ALU_WADDU           }; // vwaddu.vv
        86: g = {3'b110, 6'h31, 1'b0, 5'd2 , `RVV_ALU_WADD            }; // vwadd.vv
        87: g = {3'b110, 6'h32, 1'b0, 5'd2 , `RVV_ALU_WSUBU           }; // vwsubu.vv
        88: g = {3'b110, 6'h33, 1'b0, 5'd2 , `RVV_ALU_WSUB            }; // vwsub.vv
        89: g = {3'b110, 6'h34, 1'b0, 5'd2 , `RVV_ALU_WADDUW          }; // vwaddu.wv
        90: g = {3'b110, 6'h35, 1'b0, 5'd2 , `RVV_ALU_WADDW           }; // vwadd.wv
        91: g = {3'b110, 6'h36, 1'b0, 5'd2 , `RVV_ALU_WSUBUW          }; // vwsubu.wv
        92: g = {3'b110, 6'h37, 1'b0, 5'd2 , `RVV_ALU_WSUBW           }; // vwsub.wv
        93: g = {3'b110, 6'h38, 1'b0, 5'd2 , `RVV_MDU_WMULU           }; // vwmulu.vv
        94: g = {3'b110, 6'h3a, 1'b0, 5'd2 , `RVV_MDU_WMULSU          }; // vwmulsu.vv
        95: g = {3'b110, 6'h3b, 1'b0, 5'd2 , `RVV_MDU_WMUL            }; // vwmul.vv
        96: g = {3'b110, 6'h3c, 1'b0, 5'd2 , `RVV_MDU_WMACCU          }; // vwmaccu.vv
        97: g = {3'b110, 6'h3d, 1'b0, 5'd2 , `RVV_MDU_WMACC           }; // vwmacc.vv
        98: g = {3'b110, 6'h3e, 1'b0, 5'd2 , `RVV_MDU_WMACCUS         }; // vwmaccus.vx
        99: g = {3'b110, 6'h3f, 1'b0, 5'd2 , `RVV_MDU_WMACCSU         }; // vwmaccsu.vv
        100: g = {3'b100, 6'h00, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_ADD  }; // vadd.vv
        101: g = {3'b100, 6'h02, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SUB  }; // vsub.vv
        102: g = {3'b100, 6'h03, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_RSUB }; // vrsub.vx
        103: g = {3'b100, 6'h04, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_MINU }; // vminu.vv
        104: g = {3'b100, 6'h05, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_MIN  }; // vmin.vv
        105: g = {3'b100, 6'h06, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_MAXU }; // vmaxu.vv
        106: g = {3'b100, 6'h07, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_MAX  }; // vmax.vv
        107: g = {3'b100, 6'h09, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_AND  }; // vand.vv
        108: g = {3'b100, 6'h0a, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_OR   }; // vor.vv
        109: g = {3'b100, 6'h0b, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_XOR  }; // vxor.vv
        110: g = {3'b100, 6'h14, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_ROR  }; // vror.vv
        111: g = {3'b100, 6'h15, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_ROL  }; // vrol.vv
        112: g = {3'b100, 6'h18, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SEQ  }; // vmseq.vv
        113: g = {3'b100, 6'h19, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SNE  }; // vmsne.vv
        114: g = {3'b100, 6'h1a, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SLTU }; // vmsltu.vv
        115: g = {3'b100, 6'h1b, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SLT  }; // vmslt.vv
        116: g = {3'b100, 6'h1c, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SLEU }; // vmsleu.vv
        117: g = {3'b100, 6'h1d, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SLE  }; // vmsle.vv
        118: g = {3'b100, 6'h1e, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SGTU }; // vmsgtu.vx
        119: g = {3'b100, 6'h1f, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SGT  }; // vmsgt.vx
        120: g = {3'b100, 6'h20, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_SADDU}; // vsaddu.vv
        121: g = {3'b100, 6'h21, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_SADD }; // vsadd.vv
        122: g = {3'b100, 6'h22, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_SSUBU}; // vssubu.vv
        123: g = {3'b100, 6'h23, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_SSUB }; // vssub.vv
        124: g = {3'b100, 6'h25, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SLL  }; // vsll.vv
        125: g = {3'b100, 6'h27, 1'b0, 5'd2 , `RVV_ALU_VSMUL           }; // vsmul.vv
        126: g = {3'b100, 6'h28, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SRL  }; // vsrl.vv
        127: g = {3'b100, 6'h29, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SRA  }; // vsra.vv
        128: g = {3'b100, 6'h2a, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_SSRL }; // vssrl.vv
        129: g = {3'b100, 6'h2b, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_SSRA }; // vssra.vv
        130: g = {3'b100, 6'h2c, 1'b0, 5'd2 , `RVV_ALU_VNSRL           }; // vnsrl.wv
        131: g = {3'b100, 6'h2d, 1'b0, 5'd2 , `RVV_ALU_VNSRA           }; // vnsra.wv
        132: g = {3'b100, 6'h2e, 1'b0, 5'd2 , `RVV_ALU_VNCLIPU         }; // vnclipu.wv
        133: g = {3'b100, 6'h2f, 1'b0, 5'd2 , `RVV_ALU_VNCLIP          }; // vnclip.wv
        134: g = {3'b100, 6'h35, 1'b0, 5'd2 , `RVV_ALU_VWSLL           }; // vwsll.vv
        135: g = {3'b011, 6'h00, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_ADD  }; // vadd.vv
        136: g = {3'b011, 6'h03, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_RSUB }; // vrsub.vx
        137: g = {3'b011, 6'h09, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_AND  }; // vand.vv
        138: g = {3'b011, 6'h0a, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_OR   }; // vor.vv
        139: g = {3'b011, 6'h0b, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_XOR  }; // vxor.vv
        140: g = {3'b011, 6'h14, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_ROR  }; // vror.vv
        141: g = {3'b011, 6'h15, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_ROR  }; // vror.vv
        142: g = {3'b011, 6'h18, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SEQ  }; // vmseq.vv
        143: g = {3'b011, 6'h19, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SNE  }; // vmsne.vv
        144: g = {3'b011, 6'h1c, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SLEU }; // vmsleu.vv
        145: g = {3'b011, 6'h1d, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SLE  }; // vmsle.vv
        146: g = {3'b011, 6'h1e, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SGTU }; // vmsgtu.vx
        147: g = {3'b011, 6'h1f, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SGT  }; // vmsgt.vx
        148: g = {3'b011, 6'h20, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_SADDU}; // vsaddu.vv
        149: g = {3'b011, 6'h21, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_SADD }; // vsadd.vv
        150: g = {3'b011, 6'h25, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SLL  }; // vsll.vv
        151: g = {3'b011, 6'h28, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SRL  }; // vsrl.vv
        152: g = {3'b011, 6'h29, 1'b0, 5'd2 , {2{1'b0}}, `RVV_ALU_SRA  }; // vsra.vv
        153: g = {3'b011, 6'h2a, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_SSRL }; // vssrl.vv
        154: g = {3'b011, 6'h2b, 1'b0, 5'd2 , {1{1'b0}}, `RVV_ALU_SSRA }; // vssra.vv
        155: g = {3'b011, 6'h2c, 1'b0, 5'd2 , `RVV_ALU_VNSRL           }; // vnsrl.wv
        156: g = {3'b011, 6'h2d, 1'b0, 5'd2 , `RVV_ALU_VNSRA           }; // vnsra.wv
        157: g = {3'b011, 6'h2e, 1'b0, 5'd2 , `RVV_ALU_VNCLIPU         }; // vnclipu.wv
        158: g = {3'b011, 6'h2f, 1'b0, 5'd2 , `RVV_ALU_VNCLIP          }; // vnclip.wv
        159: g = {3'b011, 6'h35, 1'b0, 5'd2 , `RVV_ALU_VWSLL           }; // vwsll.vv
        160: g = {3'b001, 6'h24, 1'b0, 5'd2 , `RVV_FPU_MUL             }; // vfmul.vv
        161: g = {3'b001, 6'h28, 1'b0, 5'd2 , `RVV_FPU_MADD            }; // vfmadd.vv
        162: g = {3'b001, 6'h29, 1'b0, 5'd2 , `RVV_FPU_NMADD           }; // vfnmadd.vv
        163: g = {3'b001, 6'h2a, 1'b0, 5'd2 , `RVV_FPU_MSUB            }; // vfmsub.vv
        164: g = {3'b001, 6'h2b, 1'b0, 5'd2 , `RVV_FPU_NMSUB           }; // vfnmsub.vv
        165: g = {3'b001, 6'h2c, 1'b0, 5'd2 , `RVV_FPU_MACC            }; // vfmacc.vv
        166: g = {3'b001, 6'h2d, 1'b0, 5'd2 , `RVV_FPU_NMACC           }; // vfnmacc.vv
        167: g = {3'b001, 6'h2e, 1'b0, 5'd2 , `RVV_FPU_MSAC            }; // vfmsac.vv
        168: g = {3'b001, 6'h2f, 1'b0, 5'd2 , `RVV_FPU_NMSAC           }; // vfnmsac.vv
        169: g = {3'b001, 6'h38, 1'b0, 5'd2 , `RVV_FPU_WMUL            }; // vfwmul.vv
        170: g = {3'b001, 6'h3c, 1'b0, 5'd2 , `RVV_FPU_WMACC           }; // vfwmacc.vv
        171: g = {3'b001, 6'h3d, 1'b0, 5'd2 , `RVV_FPU_WNMACC          }; // vfwnmacc.vv
        172: g = {3'b001, 6'h3e, 1'b0, 5'd2 , `RVV_FPU_WMSAC           }; // vfwmsac.vv
        173: g = {3'b001, 6'h3f, 1'b0, 5'd2 , `RVV_FPU_WNMSAC          }; // vfwnmsac.vv
        174: g = {3'b101, 6'h24, 1'b0, 5'd2 , `RVV_FPU_MUL             }; // vfmul.vv
        175: g = {3'b101, 6'h28, 1'b0, 5'd2 , `RVV_FPU_MADD            }; // vfmadd.vv
        176: g = {3'b101, 6'h29, 1'b0, 5'd2 , `RVV_FPU_NMADD           }; // vfnmadd.vv
        177: g = {3'b101, 6'h2a, 1'b0, 5'd2 , `RVV_FPU_MSUB            }; // vfmsub.vv
        178: g = {3'b101, 6'h2b, 1'b0, 5'd2 , `RVV_FPU_NMSUB           }; // vfnmsub.vv
        179: g = {3'b101, 6'h2c, 1'b0, 5'd2 , `RVV_FPU_MACC            }; // vfmacc.vv
        180: g = {3'b101, 6'h2d, 1'b0, 5'd2 , `RVV_FPU_NMACC           }; // vfnmacc.vv
        181: g = {3'b101, 6'h2e, 1'b0, 5'd2 , `RVV_FPU_MSAC            }; // vfmsac.vv
        182: g = {3'b101, 6'h2f, 1'b0, 5'd2 , `RVV_FPU_NMSAC           }; // vfnmsac.vv
        183: g = {3'b101, 6'h38, 1'b0, 5'd2 , `RVV_FPU_WMUL            }; // vfwmul.vv
        184: g = {3'b101, 6'h3c, 1'b0, 5'd2 , `RVV_FPU_WMACC           }; // vfwmacc.vv
        185: g = {3'b101, 6'h3d, 1'b0, 5'd2 , `RVV_FPU_WNMACC          }; // vfwnmacc.vv
        186: g = {3'b101, 6'h3e, 1'b0, 5'd2 , `RVV_FPU_WMSAC           }; // vfwmsac.vv
        187: g = {3'b101, 6'h3f, 1'b0, 5'd2 , `RVV_FPU_WNMSAC          }; // vfwnmsac.vv
        default: ;
        endcase
    end
endmodule
`endif
