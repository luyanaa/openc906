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
`define AQ_RVV_ISA_N 331        // rows in the table below
`endif

// 331 executable encodings
//   vadd.vv       OPIVV funct6=0x00 vm=any guard=none  -> RVV_ALU_ADD
//   vandn.vv      OPIVV funct6=0x01 vm=any guard=none  -> RVV_ALU_ANDN
//   vsub.vv       OPIVV funct6=0x02 vm=any guard=none  -> RVV_ALU_SUB
//   vminu.vv      OPIVV funct6=0x04 vm=any guard=none  -> RVV_ALU_MINU
//   vmin.vv       OPIVV funct6=0x05 vm=any guard=none  -> RVV_ALU_MIN
//   vmaxu.vv      OPIVV funct6=0x06 vm=any guard=none  -> RVV_ALU_MAXU
//   vmax.vv       OPIVV funct6=0x07 vm=any guard=none  -> RVV_ALU_MAX
//   vand.vv       OPIVV funct6=0x09 vm=any guard=none  -> RVV_ALU_AND
//   vor.vv        OPIVV funct6=0x0a vm=any guard=none  -> RVV_ALU_OR
//   vxor.vv       OPIVV funct6=0x0b vm=any guard=none  -> RVV_ALU_XOR
//   vrgather.vv   OPIVV funct6=0x0c vm=any guard=none  -> RVV_ALU_VRGATHER
//   vrgatherei16.vv OPIVV funct6=0x0e vm=any guard=none  -> RVV_ALU_VRGATHER
//   vadc.vvm      OPIVV funct6=0x10 vm=0   guard=none  -> RVV_ALU_VADC
//   vmadc.vvm     OPIVV funct6=0x11 vm=0   guard=none  -> RVV_ALU_VMADC
//   vmadc.vv      OPIVV funct6=0x11 vm=1   guard=none  -> RVV_ALU_VMADC
//   vsbc.vvm      OPIVV funct6=0x12 vm=0   guard=none  -> RVV_ALU_VSBC
//   vmsbc.vvm     OPIVV funct6=0x13 vm=0   guard=none  -> RVV_ALU_VMSBC
//   vmsbc.vv      OPIVV funct6=0x13 vm=1   guard=none  -> RVV_ALU_VMSBC
//   vror.vv       OPIVV funct6=0x14 vm=any guard=none  -> RVV_ALU_ROR
//   vrol.vv       OPIVV funct6=0x15 vm=any guard=none  -> RVV_ALU_ROL
//   vmerge.vvm    OPIVV funct6=0x17 vm=0   guard=none  -> RVV_ALU_MERGE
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
//   vwredsumu.vs  OPIVV funct6=0x30 vm=any guard=none  -> RVV_ALU_VWREDSUMU
//   vwredsum.vs   OPIVV funct6=0x31 vm=any guard=none  -> RVV_ALU_VWREDSUM
//   vwsll.vv      OPIVV funct6=0x35 vm=any guard=none  -> RVV_ALU_VWSLL
//   vredsum.vs    OPMVV funct6=0x00 vm=any guard=none  -> RVV_ALU_VREDSUM
//   vredand.vs    OPMVV funct6=0x01 vm=any guard=none  -> RVV_ALU_VREDAND
//   vredor.vs     OPMVV funct6=0x02 vm=any guard=none  -> RVV_ALU_VREDOR
//   vredxor.vs    OPMVV funct6=0x03 vm=any guard=none  -> RVV_ALU_VREDXOR
//   vredminu.vs   OPMVV funct6=0x04 vm=any guard=none  -> RVV_ALU_VREDMINU
//   vredmin.vs    OPMVV funct6=0x05 vm=any guard=none  -> RVV_ALU_VREDMIN
//   vredmaxu.vs   OPMVV funct6=0x06 vm=any guard=none  -> RVV_ALU_VREDMAXU
//   vredmax.vs    OPMVV funct6=0x07 vm=any guard=none  -> RVV_ALU_VREDMAX
//   vaaddu.vv     OPMVV funct6=0x08 vm=any guard=none  -> RVV_ALU_VAADDU
//   vaadd.vv      OPMVV funct6=0x09 vm=any guard=none  -> RVV_ALU_VAADD
//   vasubu.vv     OPMVV funct6=0x0a vm=any guard=none  -> RVV_ALU_VASUBU
//   vasub.vv      OPMVV funct6=0x0b vm=any guard=none  -> RVV_ALU_VASUB
//   vmv.x.s       OPMVV funct6=0x10 vm=1   vs1=0       -> RVV_ALU_VMVXS
//   vcpop.m       OPMVV funct6=0x10 vm=any vs1=16      -> RVV_ALU_VCPOPM
//   vfirst.m      OPMVV funct6=0x10 vm=any vs1=17      -> RVV_ALU_VFIRSTM
//   vzext.vf8     OPMVV funct6=0x12 vm=any vs1=2       -> RVV_ALU_VZEXT
//   vsext.vf8     OPMVV funct6=0x12 vm=any vs1=3       -> RVV_ALU_VSEXT
//   vzext.vf4     OPMVV funct6=0x12 vm=any vs1=4       -> RVV_ALU_VZEXT
//   vsext.vf4     OPMVV funct6=0x12 vm=any vs1=5       -> RVV_ALU_VSEXT
//   vzext.vf2     OPMVV funct6=0x12 vm=any vs1=6       -> RVV_ALU_VZEXT
//   vsext.vf2     OPMVV funct6=0x12 vm=any vs1=7       -> RVV_ALU_VSEXT
//   vbrev8.v      OPMVV funct6=0x12 vm=any vs1=8       -> RVV_ALU_VBREV8
//   vrev8.v       OPMVV funct6=0x12 vm=any vs1=9       -> RVV_ALU_VREV8
//   vbrev.v       OPMVV funct6=0x12 vm=any vs1=10      -> RVV_ALU_VBREV
//   vclz.v        OPMVV funct6=0x12 vm=any vs1=12      -> RVV_ALU_VCLZ
//   vctz.v        OPMVV funct6=0x12 vm=any vs1=13      -> RVV_ALU_VCTZ
//   vcpop.v       OPMVV funct6=0x12 vm=any vs1=14      -> RVV_ALU_VCPOPV
//   vmsbf.m       OPMVV funct6=0x14 vm=any vs1=1       -> RVV_ALU_VMSBF
//   vmsof.m       OPMVV funct6=0x14 vm=any vs1=2       -> RVV_ALU_VMSOF
//   vmsif.m       OPMVV funct6=0x14 vm=any vs1=3       -> RVV_ALU_VMSIF
//   viota.m       OPMVV funct6=0x14 vm=any vs1=16      -> RVV_ALU_VIOTA
//   vid.v         OPMVV funct6=0x14 vm=any vs1=17      -> RVV_ALU_VID
//   vcompress.vm  OPMVV funct6=0x17 vm=1   guard=none  -> RVV_ALU_VCOMPRESS
//   vmandn.mm     OPMVV funct6=0x18 vm=1   guard=none  -> RVV_ALU_VMANDN
//   vmand.mm      OPMVV funct6=0x19 vm=1   guard=none  -> RVV_ALU_VMAND
//   vmor.mm       OPMVV funct6=0x1a vm=1   guard=none  -> RVV_ALU_VMOR
//   vmxor.mm      OPMVV funct6=0x1b vm=1   guard=none  -> RVV_ALU_VMXOR
//   vmorn.mm      OPMVV funct6=0x1c vm=1   guard=none  -> RVV_ALU_VMORN
//   vmnand.mm     OPMVV funct6=0x1d vm=1   guard=none  -> RVV_ALU_VMNAND
//   vmnor.mm      OPMVV funct6=0x1e vm=1   guard=none  -> RVV_ALU_VMNOR
//   vmxnor.mm     OPMVV funct6=0x1f vm=1   guard=none  -> RVV_ALU_VMXNOR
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
//   vslide1up.vx  OPMVX funct6=0x0e vm=any guard=none  -> RVV_ALU_VSLIDE1UP
//   vslide1down.vx OPMVX funct6=0x0f vm=any guard=none  -> RVV_ALU_VSLIDE1DOWN
//   vmv.s.x       OPMVX funct6=0x10 vm=1   guard=vs2=0 -> RVV_ALU_VMVSX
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
//   vandn.vv      OPIVX funct6=0x01 vm=any guard=none  -> RVV_ALU_ANDN
//   vsub.vv       OPIVX funct6=0x02 vm=any guard=none  -> RVV_ALU_SUB
//   vrsub.vx      OPIVX funct6=0x03 vm=any guard=none  -> RVV_ALU_RSUB
//   vminu.vv      OPIVX funct6=0x04 vm=any guard=none  -> RVV_ALU_MINU
//   vmin.vv       OPIVX funct6=0x05 vm=any guard=none  -> RVV_ALU_MIN
//   vmaxu.vv      OPIVX funct6=0x06 vm=any guard=none  -> RVV_ALU_MAXU
//   vmax.vv       OPIVX funct6=0x07 vm=any guard=none  -> RVV_ALU_MAX
//   vand.vv       OPIVX funct6=0x09 vm=any guard=none  -> RVV_ALU_AND
//   vor.vv        OPIVX funct6=0x0a vm=any guard=none  -> RVV_ALU_OR
//   vxor.vv       OPIVX funct6=0x0b vm=any guard=none  -> RVV_ALU_XOR
//   vrgather.vx   OPIVX funct6=0x0c vm=any guard=none  -> RVV_ALU_VRGATHER
//   vslideup.vx   OPIVX funct6=0x0e vm=any guard=none  -> RVV_ALU_VSLIDEUP
//   vslidedown.vx OPIVX funct6=0x0f vm=any guard=none  -> RVV_ALU_VSLIDEDOWN
//   vadc.vxm      OPIVX funct6=0x10 vm=0   guard=none  -> RVV_ALU_VADC
//   vmadc.vxm     OPIVX funct6=0x11 vm=0   guard=none  -> RVV_ALU_VMADC
//   vmadc.vx      OPIVX funct6=0x11 vm=1   guard=none  -> RVV_ALU_VMADC
//   vsbc.vxm      OPIVX funct6=0x12 vm=0   guard=none  -> RVV_ALU_VSBC
//   vmsbc.vxm     OPIVX funct6=0x13 vm=0   guard=none  -> RVV_ALU_VMSBC
//   vmsbc.vx      OPIVX funct6=0x13 vm=1   guard=none  -> RVV_ALU_VMSBC
//   vror.vv       OPIVX funct6=0x14 vm=any guard=none  -> RVV_ALU_ROR
//   vrol.vv       OPIVX funct6=0x15 vm=any guard=none  -> RVV_ALU_ROL
//   vmerge.vxm    OPIVX funct6=0x17 vm=0   guard=none  -> RVV_ALU_MERGE
//   vmv.v.x       OPIVX funct6=0x17 vm=1   guard=vs2=0 -> RVV_ALU_MV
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
//   vrgather.vi   OPIVI funct6=0x0c vm=any guard=none  -> RVV_ALU_VRGATHER
//   vslideup.vi   OPIVI funct6=0x0e vm=any guard=none  -> RVV_ALU_VSLIDEUP
//   vslidedown.vi OPIVI funct6=0x0f vm=any guard=none  -> RVV_ALU_VSLIDEDOWN
//   vadc.vim      OPIVI funct6=0x10 vm=0   guard=none  -> RVV_ALU_VADC
//   vmadc.vim     OPIVI funct6=0x11 vm=0   guard=none  -> RVV_ALU_VMADC
//   vmadc.vi      OPIVI funct6=0x11 vm=1   guard=none  -> RVV_ALU_VMADC
//   vror.vv       OPIVI funct6=0x14 vm=any guard=none  -> RVV_ALU_ROR
//   vror.vv       OPIVI funct6=0x15 vm=any guard=none  -> RVV_ALU_ROR
//   vmerge.vim    OPIVI funct6=0x17 vm=0   guard=none  -> RVV_ALU_MERGE
//   vmv.v.i       OPIVI funct6=0x17 vm=1   guard=vs2=0 -> RVV_ALU_MV
//   vmseq.vv      OPIVI funct6=0x18 vm=any guard=none  -> RVV_ALU_SEQ
//   vmsne.vv      OPIVI funct6=0x19 vm=any guard=none  -> RVV_ALU_SNE
//   vmsleu.vv     OPIVI funct6=0x1c vm=any guard=none  -> RVV_ALU_SLEU
//   vmsle.vv      OPIVI funct6=0x1d vm=any guard=none  -> RVV_ALU_SLE
//   vmsgtu.vx     OPIVI funct6=0x1e vm=any guard=none  -> RVV_ALU_SGTU
//   vmsgt.vx      OPIVI funct6=0x1f vm=any guard=none  -> RVV_ALU_SGT
//   vsaddu.vv     OPIVI funct6=0x20 vm=any guard=none  -> RVV_ALU_SADDU
//   vsadd.vv      OPIVI funct6=0x21 vm=any guard=none  -> RVV_ALU_SADD
//   vsll.vv       OPIVI funct6=0x25 vm=any guard=none  -> RVV_ALU_SLL
//   vmv1r.v       OPIVI funct6=0x27 vm=1   vs1=0       -> RVV_ALU_VMV1R
//   vmv2r.v       OPIVI funct6=0x27 vm=1   vs1=1       -> RVV_ALU_VMV2R
//   vmv4r.v       OPIVI funct6=0x27 vm=1   vs1=3       -> RVV_ALU_VMV4R
//   vmv8r.v       OPIVI funct6=0x27 vm=1   vs1=7       -> RVV_ALU_VMV8R
//   vsrl.vv       OPIVI funct6=0x28 vm=any guard=none  -> RVV_ALU_SRL
//   vsra.vv       OPIVI funct6=0x29 vm=any guard=none  -> RVV_ALU_SRA
//   vssrl.vv      OPIVI funct6=0x2a vm=any guard=none  -> RVV_ALU_SSRL
//   vssra.vv      OPIVI funct6=0x2b vm=any guard=none  -> RVV_ALU_SSRA
//   vnsrl.wv      OPIVI funct6=0x2c vm=any guard=none  -> RVV_ALU_VNSRL
//   vnsra.wv      OPIVI funct6=0x2d vm=any guard=none  -> RVV_ALU_VNSRA
//   vnclipu.wv    OPIVI funct6=0x2e vm=any guard=none  -> RVV_ALU_VNCLIPU
//   vnclip.wv     OPIVI funct6=0x2f vm=any guard=none  -> RVV_ALU_VNCLIP
//   vwsll.vv      OPIVI funct6=0x35 vm=any guard=none  -> RVV_ALU_VWSLL
//   vfadd.vv      OPFVV funct6=0x00 vm=any guard=none  -> RVV_FPU_ADD
//   vfredusum.vs  OPFVV funct6=0x01 vm=any guard=none  -> RVV_FPU_REDUSUM
//   vfsub.vv      OPFVV funct6=0x02 vm=any guard=none  -> RVV_FPU_SUB
//   vfredosum.vs  OPFVV funct6=0x03 vm=any guard=none  -> RVV_FPU_REDOSUM
//   vfmin.vv      OPFVV funct6=0x04 vm=any guard=none  -> RVV_FPU_MIN
//   vfredmin.vs   OPFVV funct6=0x05 vm=any guard=none  -> RVV_FPU_REDMIN
//   vfmax.vv      OPFVV funct6=0x06 vm=any guard=none  -> RVV_FPU_MAX
//   vfredmax.vs   OPFVV funct6=0x07 vm=any guard=none  -> RVV_FPU_REDMAX
//   vfsgnj.vv     OPFVV funct6=0x08 vm=any guard=none  -> RVV_FPU_SGNJ
//   vfsgnjn.vv    OPFVV funct6=0x09 vm=any guard=none  -> RVV_FPU_SGNJN
//   vfsgnjx.vv    OPFVV funct6=0x0a vm=any guard=none  -> RVV_FPU_SGNJX
//   vfmv.f.s      OPFVV funct6=0x10 vm=1   vs1=0       -> RVV_FPU_VFMVFS
//   vfcvt.xu.f.v  OPFVV funct6=0x12 vm=any vs1=0       -> RVV_FPU_VFCVTXUFV
//   vfcvt.x.f.v   OPFVV funct6=0x12 vm=any vs1=1       -> RVV_FPU_VFCVTXFV
//   vfcvt.f.xu.v  OPFVV funct6=0x12 vm=any vs1=2       -> RVV_FPU_VFCVTFXUV
//   vfcvt.f.x.v   OPFVV funct6=0x12 vm=any vs1=3       -> RVV_FPU_VFCVTFXV
//   vfcvt.rtz.xu.f.v OPFVV funct6=0x12 vm=any vs1=6       -> RVV_FPU_VFCVTRTZXUFV
//   vfcvt.rtz.x.f.v OPFVV funct6=0x12 vm=any vs1=7       -> RVV_FPU_VFCVTRTZXFV
//   vfwcvt.xu.f.v OPFVV funct6=0x12 vm=any vs1=8       -> RVV_FPU_VFWCVTXUFV
//   vfwcvt.x.f.v  OPFVV funct6=0x12 vm=any vs1=9       -> RVV_FPU_VFWCVTXFV
//   vfwcvt.f.xu.v OPFVV funct6=0x12 vm=any vs1=10      -> RVV_FPU_VFWCVTFXUV
//   vfwcvt.f.x.v  OPFVV funct6=0x12 vm=any vs1=11      -> RVV_FPU_VFWCVTFXV
//   vfwcvt.f.f.v  OPFVV funct6=0x12 vm=any vs1=12      -> RVV_FPU_VFWCVTFFV
//   vfwcvt.rtz.xu.f.v OPFVV funct6=0x12 vm=any vs1=14      -> RVV_FPU_VFWCVTRTZXUFV
//   vfwcvt.rtz.x.f.v OPFVV funct6=0x12 vm=any vs1=15      -> RVV_FPU_VFWCVTRTZXFV
//   vfncvt.xu.f.w OPFVV funct6=0x12 vm=any vs1=16      -> RVV_FPU_VFNCVTXUFW
//   vfncvt.x.f.w  OPFVV funct6=0x12 vm=any vs1=17      -> RVV_FPU_VFNCVTXFW
//   vfncvt.f.xu.w OPFVV funct6=0x12 vm=any vs1=18      -> RVV_FPU_VFNCVTFXUW
//   vfncvt.f.x.w  OPFVV funct6=0x12 vm=any vs1=19      -> RVV_FPU_VFNCVTFXW
//   vfncvt.f.f.w  OPFVV funct6=0x12 vm=any vs1=20      -> RVV_FPU_VFNCVTFFW
//   vfncvt.rod.f.f.w OPFVV funct6=0x12 vm=any vs1=21      -> RVV_FPU_VFNCVTRODFFW
//   vfncvt.rtz.xu.f.w OPFVV funct6=0x12 vm=any vs1=22      -> RVV_FPU_VFNCVTRTZXUFW
//   vfncvt.rtz.x.f.w OPFVV funct6=0x12 vm=any vs1=23      -> RVV_FPU_VFNCVTRTZXFW
//   vfsqrt.v      OPFVV funct6=0x13 vm=any vs1=0       -> RVV_FPU_SQRT
//   vfrsqrt7.v    OPFVV funct6=0x13 vm=any vs1=4       -> RVV_FPU_RSQRT7
//   vfrec7.v      OPFVV funct6=0x13 vm=any vs1=5       -> RVV_FPU_REC7
//   vfclass.v     OPFVV funct6=0x13 vm=any vs1=16      -> RVV_FPU_CLASS
//   vmfeq.vv      OPFVV funct6=0x18 vm=any guard=none  -> RVV_FPU_FEQ
//   vmfle.vv      OPFVV funct6=0x19 vm=any guard=none  -> RVV_FPU_FLE
//   vmflt.vv      OPFVV funct6=0x1b vm=any guard=none  -> RVV_FPU_FLT
//   vmfne.vv      OPFVV funct6=0x1c vm=any guard=none  -> RVV_FPU_FNE
//   vfdiv.vv      OPFVV funct6=0x20 vm=any guard=none  -> RVV_FPU_DIV
//   vfmul.vv      OPFVV funct6=0x24 vm=any guard=none  -> RVV_FPU_MUL
//   vfmadd.vv     OPFVV funct6=0x28 vm=any guard=none  -> RVV_FPU_MADD
//   vfnmadd.vv    OPFVV funct6=0x29 vm=any guard=none  -> RVV_FPU_NMADD
//   vfmsub.vv     OPFVV funct6=0x2a vm=any guard=none  -> RVV_FPU_MSUB
//   vfnmsub.vv    OPFVV funct6=0x2b vm=any guard=none  -> RVV_FPU_NMSUB
//   vfmacc.vv     OPFVV funct6=0x2c vm=any guard=none  -> RVV_FPU_MACC
//   vfnmacc.vv    OPFVV funct6=0x2d vm=any guard=none  -> RVV_FPU_NMACC
//   vfmsac.vv     OPFVV funct6=0x2e vm=any guard=none  -> RVV_FPU_MSAC
//   vfnmsac.vv    OPFVV funct6=0x2f vm=any guard=none  -> RVV_FPU_NMSAC
//   vfwadd.vv     OPFVV funct6=0x30 vm=any guard=none  -> RVV_FPU_VFWADD
//   vfwredusum.vs OPFVV funct6=0x31 vm=any guard=none  -> RVV_FPU_WREDUSUM
//   vfwsub.vv     OPFVV funct6=0x32 vm=any guard=none  -> RVV_FPU_VFWSUB
//   vfwredosum.vs OPFVV funct6=0x33 vm=any guard=none  -> RVV_FPU_WREDOSUM
//   vfwadd.wv     OPFVV funct6=0x34 vm=any guard=none  -> RVV_FPU_VFWADDW
//   vfwsub.wv     OPFVV funct6=0x36 vm=any guard=none  -> RVV_FPU_VFWSUBW
//   vfwmul.vv     OPFVV funct6=0x38 vm=any guard=none  -> RVV_FPU_WMUL
//   vfwmacc.vv    OPFVV funct6=0x3c vm=any guard=none  -> RVV_FPU_WMACC
//   vfwnmacc.vv   OPFVV funct6=0x3d vm=any guard=none  -> RVV_FPU_WNMACC
//   vfwmsac.vv    OPFVV funct6=0x3e vm=any guard=none  -> RVV_FPU_WMSAC
//   vfwnmsac.vv   OPFVV funct6=0x3f vm=any guard=none  -> RVV_FPU_WNMSAC
//   vfadd.vv      OPFVF funct6=0x00 vm=any guard=none  -> RVV_FPU_ADD
//   vfsub.vv      OPFVF funct6=0x02 vm=any guard=none  -> RVV_FPU_SUB
//   vfmin.vv      OPFVF funct6=0x04 vm=any guard=none  -> RVV_FPU_MIN
//   vfmax.vv      OPFVF funct6=0x06 vm=any guard=none  -> RVV_FPU_MAX
//   vfsgnj.vv     OPFVF funct6=0x08 vm=any guard=none  -> RVV_FPU_SGNJ
//   vfsgnjn.vv    OPFVF funct6=0x09 vm=any guard=none  -> RVV_FPU_SGNJN
//   vfsgnjx.vv    OPFVF funct6=0x0a vm=any guard=none  -> RVV_FPU_SGNJX
//   vfslide1up.vf OPFVF funct6=0x0e vm=any guard=none  -> RVV_FPU_VFSLIDE1UP
//   vfslide1down.vf OPFVF funct6=0x0f vm=any guard=none  -> RVV_FPU_VFSLIDE1DOWN
//   vfmv.s.f      OPFVF funct6=0x10 vm=1   guard=vs2=0 -> RVV_FPU_VFMVSF
//   vfmerge.vfm   OPFVF funct6=0x17 vm=0   guard=none  -> RVV_FPU_VFMERGE
//   vfmv.v.f      OPFVF funct6=0x17 vm=1   guard=vs2=0 -> RVV_FPU_VFMV
//   vmfeq.vv      OPFVF funct6=0x18 vm=any guard=none  -> RVV_FPU_FEQ
//   vmfle.vv      OPFVF funct6=0x19 vm=any guard=none  -> RVV_FPU_FLE
//   vmflt.vv      OPFVF funct6=0x1b vm=any guard=none  -> RVV_FPU_FLT
//   vmfne.vv      OPFVF funct6=0x1c vm=any guard=none  -> RVV_FPU_FNE
//   vmfgt.vf      OPFVF funct6=0x1d vm=any guard=none  -> RVV_FPU_FGT
//   vmfge.vf      OPFVF funct6=0x1f vm=any guard=none  -> RVV_FPU_FGE
//   vfdiv.vv      OPFVF funct6=0x20 vm=any guard=none  -> RVV_FPU_DIV
//   vfrdiv.vf     OPFVF funct6=0x21 vm=any guard=none  -> RVV_FPU_RDIV
//   vfmul.vv      OPFVF funct6=0x24 vm=any guard=none  -> RVV_FPU_MUL
//   vfrsub.vf     OPFVF funct6=0x27 vm=any guard=none  -> RVV_FPU_RSUB
//   vfmadd.vv     OPFVF funct6=0x28 vm=any guard=none  -> RVV_FPU_MADD
//   vfnmadd.vv    OPFVF funct6=0x29 vm=any guard=none  -> RVV_FPU_NMADD
//   vfmsub.vv     OPFVF funct6=0x2a vm=any guard=none  -> RVV_FPU_MSUB
//   vfnmsub.vv    OPFVF funct6=0x2b vm=any guard=none  -> RVV_FPU_NMSUB
//   vfmacc.vv     OPFVF funct6=0x2c vm=any guard=none  -> RVV_FPU_MACC
//   vfnmacc.vv    OPFVF funct6=0x2d vm=any guard=none  -> RVV_FPU_NMACC
//   vfmsac.vv     OPFVF funct6=0x2e vm=any guard=none  -> RVV_FPU_MSAC
//   vfnmsac.vv    OPFVF funct6=0x2f vm=any guard=none  -> RVV_FPU_NMSAC
//   vfwadd.vv     OPFVF funct6=0x30 vm=any guard=none  -> RVV_FPU_VFWADD
//   vfwsub.vv     OPFVF funct6=0x32 vm=any guard=none  -> RVV_FPU_VFWSUB
//   vfwadd.wv     OPFVF funct6=0x34 vm=any guard=none  -> RVV_FPU_VFWADDW
//   vfwsub.wv     OPFVF funct6=0x36 vm=any guard=none  -> RVV_FPU_VFWSUBW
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
    output reg [8:0] sel             // {supported, uop_op[7:0]}
);
    always @(*) begin
        sel = 8'd0;
        case (form)
        3'b000: begin                   // OPIVV
            case (funct6)
            6'h00: sel = {1'b1, {3{1'b0}}, `RVV_ALU_ADD};  // vadd.vv
            6'h01: sel = {1'b1, {1{1'b0}}, `RVV_ALU_ANDN};  // vandn.vv
            6'h02: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SUB};  // vsub.vv
            6'h04: sel = {1'b1, {3{1'b0}}, `RVV_ALU_MINU};  // vminu.vv
            6'h05: sel = {1'b1, {3{1'b0}}, `RVV_ALU_MIN};  // vmin.vv
            6'h06: sel = {1'b1, {3{1'b0}}, `RVV_ALU_MAXU};  // vmaxu.vv
            6'h07: sel = {1'b1, {3{1'b0}}, `RVV_ALU_MAX};  // vmax.vv
            6'h09: sel = {1'b1, {3{1'b0}}, `RVV_ALU_AND};  // vand.vv
            6'h0a: sel = {1'b1, {3{1'b0}}, `RVV_ALU_OR};  // vor.vv
            6'h0b: sel = {1'b1, {3{1'b0}}, `RVV_ALU_XOR};  // vxor.vv
            6'h0c: sel = {1'b1, `RVV_ALU_VRGATHER}   ;  // vrgather.vv
            6'h0e: sel = {1'b1, `RVV_ALU_VRGATHER}   ;  // vrgatherei16.vv
            6'h10: begin
                if (!vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VADC}; // vadc.vvm
            end
            6'h11: begin
                if (!vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMADC}; // vmadc.vvm
                else if (vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMADC}; // vmadc.vv
            end
            6'h12: begin
                if (!vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VSBC}; // vsbc.vvm
            end
            6'h13: begin
                if (!vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMSBC}; // vmsbc.vvm
                else if (vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMSBC}; // vmsbc.vv
            end
            6'h14: sel = {1'b1, {3{1'b0}}, `RVV_ALU_ROR};  // vror.vv
            6'h15: sel = {1'b1, {3{1'b0}}, `RVV_ALU_ROL};  // vrol.vv
            6'h17: begin
                if (!vm)
                    sel = {1'b1, {3{1'b0}}, `RVV_ALU_MERGE}; // vmerge.vvm
                else if (vm && (vs2 == 5'd0))
                    sel = {1'b1, {3{1'b0}}, `RVV_ALU_MV}; // vmv.v.v
            end
            6'h18: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SEQ};  // vmseq.vv
            6'h19: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SNE};  // vmsne.vv
            6'h1a: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SLTU};  // vmsltu.vv
            6'h1b: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SLT};  // vmslt.vv
            6'h1c: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SLEU};  // vmsleu.vv
            6'h1d: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SLE};  // vmsle.vv
            6'h20: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SADDU};  // vsaddu.vv
            6'h21: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SADD};  // vsadd.vv
            6'h22: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SSUBU};  // vssubu.vv
            6'h23: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SSUB};  // vssub.vv
            6'h25: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SLL};  // vsll.vv
            6'h27: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VSMUL};  // vsmul.vv
            6'h28: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SRL};  // vsrl.vv
            6'h29: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SRA};  // vsra.vv
            6'h2a: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SSRL};  // vssrl.vv
            6'h2b: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SSRA};  // vssra.vv
            6'h2c: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VNSRL};  // vnsrl.wv
            6'h2d: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VNSRA};  // vnsra.wv
            6'h2e: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VNCLIPU};  // vnclipu.wv
            6'h2f: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VNCLIP};  // vnclip.wv
            6'h30: sel = {1'b1, `RVV_ALU_VWREDSUMU}  ;  // vwredsumu.vs
            6'h31: sel = {1'b1, `RVV_ALU_VWREDSUM}   ;  // vwredsum.vs
            6'h35: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VWSLL};  // vwsll.vv
            default: ;
            endcase
        end
        3'b010: begin                   // OPMVV
            case (funct6)
            6'h00: sel = {1'b1, `RVV_ALU_VREDSUM}    ;  // vredsum.vs
            6'h01: sel = {1'b1, `RVV_ALU_VREDAND}    ;  // vredand.vs
            6'h02: sel = {1'b1, `RVV_ALU_VREDOR}     ;  // vredor.vs
            6'h03: sel = {1'b1, `RVV_ALU_VREDXOR}    ;  // vredxor.vs
            6'h04: sel = {1'b1, `RVV_ALU_VREDMINU}   ;  // vredminu.vs
            6'h05: sel = {1'b1, `RVV_ALU_VREDMIN}    ;  // vredmin.vs
            6'h06: sel = {1'b1, `RVV_ALU_VREDMAXU}   ;  // vredmaxu.vs
            6'h07: sel = {1'b1, `RVV_ALU_VREDMAX}    ;  // vredmax.vs
            6'h08: sel = {1'b1, {2{1'b0}}, `RVV_ALU_VAADDU};  // vaaddu.vv
            6'h09: sel = {1'b1, {2{1'b0}}, `RVV_ALU_VAADD};  // vaadd.vv
            6'h0a: sel = {1'b1, {2{1'b0}}, `RVV_ALU_VASUBU};  // vasubu.vv
            6'h0b: sel = {1'b1, {2{1'b0}}, `RVV_ALU_VASUB};  // vasub.vv
            6'h10: begin
                if (vm && (vs1 == 5'd0))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMVXS}; // vmv.x.s
                else if ((vs1 == 5'd16))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VCPOPM}; // vcpop.m
                else if ((vs1 == 5'd17))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VFIRSTM}; // vfirst.m
            end
            6'h12: begin
                if ((vs1 == 5'd2))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VZEXT}; // vzext.vf8
                else if ((vs1 == 5'd3))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VSEXT}; // vsext.vf8
                else if ((vs1 == 5'd4))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VZEXT}; // vzext.vf4
                else if ((vs1 == 5'd5))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VSEXT}; // vsext.vf4
                else if ((vs1 == 5'd6))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VZEXT}; // vzext.vf2
                else if ((vs1 == 5'd7))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VSEXT}; // vsext.vf2
                else if ((vs1 == 5'd8))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VBREV8}; // vbrev8.v
                else if ((vs1 == 5'd9))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VREV8}; // vrev8.v
                else if ((vs1 == 5'd10))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VBREV}; // vbrev.v
                else if ((vs1 == 5'd12))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VCLZ}; // vclz.v
                else if ((vs1 == 5'd13))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VCTZ}; // vctz.v
                else if ((vs1 == 5'd14))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VCPOPV}; // vcpop.v
            end
            6'h14: begin
                if ((vs1 == 5'd1))
                    sel = {1'b1, `RVV_ALU_VMSBF}      ; // vmsbf.m
                else if ((vs1 == 5'd2))
                    sel = {1'b1, `RVV_ALU_VMSOF}      ; // vmsof.m
                else if ((vs1 == 5'd3))
                    sel = {1'b1, `RVV_ALU_VMSIF}      ; // vmsif.m
                else if ((vs1 == 5'd16))
                    sel = {1'b1, `RVV_ALU_VIOTA}      ; // viota.m
                else if ((vs1 == 5'd17))
                    sel = {1'b1, `RVV_ALU_VID}        ; // vid.v
            end
            6'h17: begin
                if (vm)
                    sel = {1'b1, `RVV_ALU_VCOMPRESS}  ; // vcompress.vm
            end
            6'h18: begin
                if (vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMANDN}; // vmandn.mm
            end
            6'h19: begin
                if (vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMAND}; // vmand.mm
            end
            6'h1a: begin
                if (vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMOR}; // vmor.mm
            end
            6'h1b: begin
                if (vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMXOR}; // vmxor.mm
            end
            6'h1c: begin
                if (vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMORN}; // vmorn.mm
            end
            6'h1d: begin
                if (vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMNAND}; // vmnand.mm
            end
            6'h1e: begin
                if (vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMNOR}; // vmnor.mm
            end
            6'h1f: begin
                if (vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMXNOR}; // vmxnor.mm
            end
            6'h20: sel = {1'b1, {2{1'b0}}, `RVV_MDU_DIVU};  // vdivu.vv
            6'h21: sel = {1'b1, {2{1'b0}}, `RVV_MDU_DIV};  // vdiv.vv
            6'h22: sel = {1'b1, {2{1'b0}}, `RVV_MDU_REMU};  // vremu.vv
            6'h23: sel = {1'b1, {2{1'b0}}, `RVV_MDU_REM};  // vrem.vv
            6'h24: sel = {1'b1, {2{1'b0}}, `RVV_MDU_MULHU};  // vmulhu.vv
            6'h25: sel = {1'b1, {2{1'b0}}, `RVV_MDU_MUL};  // vmul.vv
            6'h26: sel = {1'b1, {2{1'b0}}, `RVV_MDU_MULHSU};  // vmulhsu.vv
            6'h27: sel = {1'b1, {2{1'b0}}, `RVV_MDU_MULH};  // vmulh.vv
            6'h29: sel = {1'b1, {2{1'b0}}, `RVV_MDU_MADD};  // vmadd.vv
            6'h2b: sel = {1'b1, {2{1'b0}}, `RVV_MDU_NMSUB};  // vnmsub.vv
            6'h2d: sel = {1'b1, {2{1'b0}}, `RVV_MDU_MAC};  // vmacc.vv
            6'h2f: sel = {1'b1, {2{1'b0}}, `RVV_MDU_NMSAC};  // vnmsac.vv
            6'h30: sel = {1'b1, {1{1'b0}}, `RVV_ALU_WADDU};  // vwaddu.vv
            6'h31: sel = {1'b1, {1{1'b0}}, `RVV_ALU_WADD};  // vwadd.vv
            6'h32: sel = {1'b1, {1{1'b0}}, `RVV_ALU_WSUBU};  // vwsubu.vv
            6'h33: sel = {1'b1, {1{1'b0}}, `RVV_ALU_WSUB};  // vwsub.vv
            6'h34: sel = {1'b1, {1{1'b0}}, `RVV_ALU_WADDUW};  // vwaddu.wv
            6'h35: sel = {1'b1, {1{1'b0}}, `RVV_ALU_WADDW};  // vwadd.wv
            6'h36: sel = {1'b1, {1{1'b0}}, `RVV_ALU_WSUBUW};  // vwsubu.wv
            6'h37: sel = {1'b1, {1{1'b0}}, `RVV_ALU_WSUBW};  // vwsub.wv
            6'h38: sel = {1'b1, {1{1'b0}}, `RVV_MDU_WMULU};  // vwmulu.vv
            6'h3a: sel = {1'b1, {1{1'b0}}, `RVV_MDU_WMULSU};  // vwmulsu.vv
            6'h3b: sel = {1'b1, {1{1'b0}}, `RVV_MDU_WMUL};  // vwmul.vv
            6'h3c: sel = {1'b1, {1{1'b0}}, `RVV_MDU_WMACCU};  // vwmaccu.vv
            6'h3d: sel = {1'b1, {1{1'b0}}, `RVV_MDU_WMACC};  // vwmacc.vv
            6'h3f: sel = {1'b1, {1{1'b0}}, `RVV_MDU_WMACCSU};  // vwmaccsu.vv
            default: ;
            endcase
        end
        3'b110: begin                   // OPMVX
            case (funct6)
            6'h08: sel = {1'b1, {2{1'b0}}, `RVV_ALU_VAADDU};  // vaaddu.vv
            6'h09: sel = {1'b1, {2{1'b0}}, `RVV_ALU_VAADD};  // vaadd.vv
            6'h0a: sel = {1'b1, {2{1'b0}}, `RVV_ALU_VASUBU};  // vasubu.vv
            6'h0b: sel = {1'b1, {2{1'b0}}, `RVV_ALU_VASUB};  // vasub.vv
            6'h0e: sel = {1'b1, `RVV_ALU_VSLIDE1UP}  ;  // vslide1up.vx
            6'h0f: sel = {1'b1, `RVV_ALU_VSLIDE1DOWN};  // vslide1down.vx
            6'h10: begin
                if (vm && (vs2 == 5'd0))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMVSX}; // vmv.s.x
            end
            6'h20: sel = {1'b1, {2{1'b0}}, `RVV_MDU_DIVU};  // vdivu.vv
            6'h21: sel = {1'b1, {2{1'b0}}, `RVV_MDU_DIV};  // vdiv.vv
            6'h22: sel = {1'b1, {2{1'b0}}, `RVV_MDU_REMU};  // vremu.vv
            6'h23: sel = {1'b1, {2{1'b0}}, `RVV_MDU_REM};  // vrem.vv
            6'h24: sel = {1'b1, {2{1'b0}}, `RVV_MDU_MULHU};  // vmulhu.vv
            6'h25: sel = {1'b1, {2{1'b0}}, `RVV_MDU_MUL};  // vmul.vv
            6'h26: sel = {1'b1, {2{1'b0}}, `RVV_MDU_MULHSU};  // vmulhsu.vv
            6'h27: sel = {1'b1, {2{1'b0}}, `RVV_MDU_MULH};  // vmulh.vv
            6'h29: sel = {1'b1, {2{1'b0}}, `RVV_MDU_MADD};  // vmadd.vv
            6'h2b: sel = {1'b1, {2{1'b0}}, `RVV_MDU_NMSUB};  // vnmsub.vv
            6'h2d: sel = {1'b1, {2{1'b0}}, `RVV_MDU_MAC};  // vmacc.vv
            6'h2f: sel = {1'b1, {2{1'b0}}, `RVV_MDU_NMSAC};  // vnmsac.vv
            6'h30: sel = {1'b1, {1{1'b0}}, `RVV_ALU_WADDU};  // vwaddu.vv
            6'h31: sel = {1'b1, {1{1'b0}}, `RVV_ALU_WADD};  // vwadd.vv
            6'h32: sel = {1'b1, {1{1'b0}}, `RVV_ALU_WSUBU};  // vwsubu.vv
            6'h33: sel = {1'b1, {1{1'b0}}, `RVV_ALU_WSUB};  // vwsub.vv
            6'h34: sel = {1'b1, {1{1'b0}}, `RVV_ALU_WADDUW};  // vwaddu.wv
            6'h35: sel = {1'b1, {1{1'b0}}, `RVV_ALU_WADDW};  // vwadd.wv
            6'h36: sel = {1'b1, {1{1'b0}}, `RVV_ALU_WSUBUW};  // vwsubu.wv
            6'h37: sel = {1'b1, {1{1'b0}}, `RVV_ALU_WSUBW};  // vwsub.wv
            6'h38: sel = {1'b1, {1{1'b0}}, `RVV_MDU_WMULU};  // vwmulu.vv
            6'h3a: sel = {1'b1, {1{1'b0}}, `RVV_MDU_WMULSU};  // vwmulsu.vv
            6'h3b: sel = {1'b1, {1{1'b0}}, `RVV_MDU_WMUL};  // vwmul.vv
            6'h3c: sel = {1'b1, {1{1'b0}}, `RVV_MDU_WMACCU};  // vwmaccu.vv
            6'h3d: sel = {1'b1, {1{1'b0}}, `RVV_MDU_WMACC};  // vwmacc.vv
            6'h3e: sel = {1'b1, {1{1'b0}}, `RVV_MDU_WMACCUS};  // vwmaccus.vx
            6'h3f: sel = {1'b1, {1{1'b0}}, `RVV_MDU_WMACCSU};  // vwmaccsu.vv
            default: ;
            endcase
        end
        3'b100: begin                   // OPIVX
            case (funct6)
            6'h00: sel = {1'b1, {3{1'b0}}, `RVV_ALU_ADD};  // vadd.vv
            6'h01: sel = {1'b1, {1{1'b0}}, `RVV_ALU_ANDN};  // vandn.vv
            6'h02: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SUB};  // vsub.vv
            6'h03: sel = {1'b1, {3{1'b0}}, `RVV_ALU_RSUB};  // vrsub.vx
            6'h04: sel = {1'b1, {3{1'b0}}, `RVV_ALU_MINU};  // vminu.vv
            6'h05: sel = {1'b1, {3{1'b0}}, `RVV_ALU_MIN};  // vmin.vv
            6'h06: sel = {1'b1, {3{1'b0}}, `RVV_ALU_MAXU};  // vmaxu.vv
            6'h07: sel = {1'b1, {3{1'b0}}, `RVV_ALU_MAX};  // vmax.vv
            6'h09: sel = {1'b1, {3{1'b0}}, `RVV_ALU_AND};  // vand.vv
            6'h0a: sel = {1'b1, {3{1'b0}}, `RVV_ALU_OR};  // vor.vv
            6'h0b: sel = {1'b1, {3{1'b0}}, `RVV_ALU_XOR};  // vxor.vv
            6'h0c: sel = {1'b1, `RVV_ALU_VRGATHER}   ;  // vrgather.vx
            6'h0e: sel = {1'b1, `RVV_ALU_VSLIDEUP}   ;  // vslideup.vx
            6'h0f: sel = {1'b1, `RVV_ALU_VSLIDEDOWN} ;  // vslidedown.vx
            6'h10: begin
                if (!vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VADC}; // vadc.vxm
            end
            6'h11: begin
                if (!vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMADC}; // vmadc.vxm
                else if (vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMADC}; // vmadc.vx
            end
            6'h12: begin
                if (!vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VSBC}; // vsbc.vxm
            end
            6'h13: begin
                if (!vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMSBC}; // vmsbc.vxm
                else if (vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMSBC}; // vmsbc.vx
            end
            6'h14: sel = {1'b1, {3{1'b0}}, `RVV_ALU_ROR};  // vror.vv
            6'h15: sel = {1'b1, {3{1'b0}}, `RVV_ALU_ROL};  // vrol.vv
            6'h17: begin
                if (!vm)
                    sel = {1'b1, {3{1'b0}}, `RVV_ALU_MERGE}; // vmerge.vxm
                else if (vm && (vs2 == 5'd0))
                    sel = {1'b1, {3{1'b0}}, `RVV_ALU_MV}; // vmv.v.x
            end
            6'h18: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SEQ};  // vmseq.vv
            6'h19: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SNE};  // vmsne.vv
            6'h1a: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SLTU};  // vmsltu.vv
            6'h1b: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SLT};  // vmslt.vv
            6'h1c: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SLEU};  // vmsleu.vv
            6'h1d: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SLE};  // vmsle.vv
            6'h1e: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SGTU};  // vmsgtu.vx
            6'h1f: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SGT};  // vmsgt.vx
            6'h20: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SADDU};  // vsaddu.vv
            6'h21: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SADD};  // vsadd.vv
            6'h22: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SSUBU};  // vssubu.vv
            6'h23: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SSUB};  // vssub.vv
            6'h25: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SLL};  // vsll.vv
            6'h27: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VSMUL};  // vsmul.vv
            6'h28: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SRL};  // vsrl.vv
            6'h29: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SRA};  // vsra.vv
            6'h2a: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SSRL};  // vssrl.vv
            6'h2b: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SSRA};  // vssra.vv
            6'h2c: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VNSRL};  // vnsrl.wv
            6'h2d: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VNSRA};  // vnsra.wv
            6'h2e: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VNCLIPU};  // vnclipu.wv
            6'h2f: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VNCLIP};  // vnclip.wv
            6'h35: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VWSLL};  // vwsll.vv
            default: ;
            endcase
        end
        3'b011: begin                   // OPIVI
            case (funct6)
            6'h00: sel = {1'b1, {3{1'b0}}, `RVV_ALU_ADD};  // vadd.vv
            6'h03: sel = {1'b1, {3{1'b0}}, `RVV_ALU_RSUB};  // vrsub.vx
            6'h09: sel = {1'b1, {3{1'b0}}, `RVV_ALU_AND};  // vand.vv
            6'h0a: sel = {1'b1, {3{1'b0}}, `RVV_ALU_OR};  // vor.vv
            6'h0b: sel = {1'b1, {3{1'b0}}, `RVV_ALU_XOR};  // vxor.vv
            6'h0c: sel = {1'b1, `RVV_ALU_VRGATHER}   ;  // vrgather.vi
            6'h0e: sel = {1'b1, `RVV_ALU_VSLIDEUP}   ;  // vslideup.vi
            6'h0f: sel = {1'b1, `RVV_ALU_VSLIDEDOWN} ;  // vslidedown.vi
            6'h10: begin
                if (!vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VADC}; // vadc.vim
            end
            6'h11: begin
                if (!vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMADC}; // vmadc.vim
                else if (vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMADC}; // vmadc.vi
            end
            6'h14: sel = {1'b1, {3{1'b0}}, `RVV_ALU_ROR};  // vror.vv
            6'h15: sel = {1'b1, {3{1'b0}}, `RVV_ALU_ROR};  // vror.vv
            6'h17: begin
                if (!vm)
                    sel = {1'b1, {3{1'b0}}, `RVV_ALU_MERGE}; // vmerge.vim
                else if (vm && (vs2 == 5'd0))
                    sel = {1'b1, {3{1'b0}}, `RVV_ALU_MV}; // vmv.v.i
            end
            6'h18: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SEQ};  // vmseq.vv
            6'h19: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SNE};  // vmsne.vv
            6'h1c: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SLEU};  // vmsleu.vv
            6'h1d: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SLE};  // vmsle.vv
            6'h1e: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SGTU};  // vmsgtu.vx
            6'h1f: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SGT};  // vmsgt.vx
            6'h20: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SADDU};  // vsaddu.vv
            6'h21: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SADD};  // vsadd.vv
            6'h25: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SLL};  // vsll.vv
            6'h27: begin
                if (vm && (vs1 == 5'd0))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMV1R}; // vmv1r.v
                else if (vm && (vs1 == 5'd1))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMV2R}; // vmv2r.v
                else if (vm && (vs1 == 5'd3))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMV4R}; // vmv4r.v
                else if (vm && (vs1 == 5'd7))
                    sel = {1'b1, {1{1'b0}}, `RVV_ALU_VMV8R}; // vmv8r.v
            end
            6'h28: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SRL};  // vsrl.vv
            6'h29: sel = {1'b1, {3{1'b0}}, `RVV_ALU_SRA};  // vsra.vv
            6'h2a: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SSRL};  // vssrl.vv
            6'h2b: sel = {1'b1, {2{1'b0}}, `RVV_ALU_SSRA};  // vssra.vv
            6'h2c: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VNSRL};  // vnsrl.wv
            6'h2d: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VNSRA};  // vnsra.wv
            6'h2e: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VNCLIPU};  // vnclipu.wv
            6'h2f: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VNCLIP};  // vnclip.wv
            6'h35: sel = {1'b1, {1{1'b0}}, `RVV_ALU_VWSLL};  // vwsll.vv
            default: ;
            endcase
        end
        3'b001: begin                   // OPFVV
            case (funct6)
            6'h00: sel = {1'b1, {1{1'b0}}, `RVV_FPU_ADD};  // vfadd.vv
            6'h01: sel = {1'b1, `RVV_FPU_REDUSUM}    ;  // vfredusum.vs
            6'h02: sel = {1'b1, {1{1'b0}}, `RVV_FPU_SUB};  // vfsub.vv
            6'h03: sel = {1'b1, `RVV_FPU_REDOSUM}    ;  // vfredosum.vs
            6'h04: sel = {1'b1, `RVV_FPU_MIN}        ;  // vfmin.vv
            6'h05: sel = {1'b1, `RVV_FPU_REDMIN}     ;  // vfredmin.vs
            6'h06: sel = {1'b1, `RVV_FPU_MAX}        ;  // vfmax.vv
            6'h07: sel = {1'b1, `RVV_FPU_REDMAX}     ;  // vfredmax.vs
            6'h08: sel = {1'b1, `RVV_FPU_SGNJ}       ;  // vfsgnj.vv
            6'h09: sel = {1'b1, `RVV_FPU_SGNJN}      ;  // vfsgnjn.vv
            6'h0a: sel = {1'b1, `RVV_FPU_SGNJX}      ;  // vfsgnjx.vv
            6'h10: begin
                if (vm && (vs1 == 5'd0))
                    sel = {1'b1, {1{1'b0}}, `RVV_FPU_VFMVFS}; // vfmv.f.s
            end
            6'h12: begin
                if ((vs1 == 5'd0))
                    sel = {1'b1, `RVV_FPU_VFCVTXUFV}  ; // vfcvt.xu.f.v
                else if ((vs1 == 5'd1))
                    sel = {1'b1, `RVV_FPU_VFCVTXFV}   ; // vfcvt.x.f.v
                else if ((vs1 == 5'd2))
                    sel = {1'b1, `RVV_FPU_VFCVTFXUV}  ; // vfcvt.f.xu.v
                else if ((vs1 == 5'd3))
                    sel = {1'b1, `RVV_FPU_VFCVTFXV}   ; // vfcvt.f.x.v
                else if ((vs1 == 5'd6))
                    sel = {1'b1, `RVV_FPU_VFCVTRTZXUFV}; // vfcvt.rtz.xu.f.v
                else if ((vs1 == 5'd7))
                    sel = {1'b1, `RVV_FPU_VFCVTRTZXFV}; // vfcvt.rtz.x.f.v
                else if ((vs1 == 5'd8))
                    sel = {1'b1, `RVV_FPU_VFWCVTXUFV} ; // vfwcvt.xu.f.v
                else if ((vs1 == 5'd9))
                    sel = {1'b1, `RVV_FPU_VFWCVTXFV}  ; // vfwcvt.x.f.v
                else if ((vs1 == 5'd10))
                    sel = {1'b1, `RVV_FPU_VFWCVTFXUV} ; // vfwcvt.f.xu.v
                else if ((vs1 == 5'd11))
                    sel = {1'b1, `RVV_FPU_VFWCVTFXV}  ; // vfwcvt.f.x.v
                else if ((vs1 == 5'd12))
                    sel = {1'b1, `RVV_FPU_VFWCVTFFV}  ; // vfwcvt.f.f.v
                else if ((vs1 == 5'd14))
                    sel = {1'b1, `RVV_FPU_VFWCVTRTZXUFV}; // vfwcvt.rtz.xu.f.v
                else if ((vs1 == 5'd15))
                    sel = {1'b1, `RVV_FPU_VFWCVTRTZXFV}; // vfwcvt.rtz.x.f.v
                else if ((vs1 == 5'd16))
                    sel = {1'b1, `RVV_FPU_VFNCVTXUFW} ; // vfncvt.xu.f.w
                else if ((vs1 == 5'd17))
                    sel = {1'b1, `RVV_FPU_VFNCVTXFW}  ; // vfncvt.x.f.w
                else if ((vs1 == 5'd18))
                    sel = {1'b1, `RVV_FPU_VFNCVTFXUW} ; // vfncvt.f.xu.w
                else if ((vs1 == 5'd19))
                    sel = {1'b1, `RVV_FPU_VFNCVTFXW}  ; // vfncvt.f.x.w
                else if ((vs1 == 5'd20))
                    sel = {1'b1, `RVV_FPU_VFNCVTFFW}  ; // vfncvt.f.f.w
                else if ((vs1 == 5'd21))
                    sel = {1'b1, `RVV_FPU_VFNCVTRODFFW}; // vfncvt.rod.f.f.w
                else if ((vs1 == 5'd22))
                    sel = {1'b1, `RVV_FPU_VFNCVTRTZXUFW}; // vfncvt.rtz.xu.f.w
                else if ((vs1 == 5'd23))
                    sel = {1'b1, `RVV_FPU_VFNCVTRTZXFW}; // vfncvt.rtz.x.f.w
            end
            6'h13: begin
                if ((vs1 == 5'd0))
                    sel = {1'b1, `RVV_FPU_SQRT}       ; // vfsqrt.v
                else if ((vs1 == 5'd4))
                    sel = {1'b1, `RVV_FPU_RSQRT7}     ; // vfrsqrt7.v
                else if ((vs1 == 5'd5))
                    sel = {1'b1, `RVV_FPU_REC7}       ; // vfrec7.v
                else if ((vs1 == 5'd16))
                    sel = {1'b1, `RVV_FPU_CLASS}      ; // vfclass.v
            end
            6'h18: sel = {1'b1, `RVV_FPU_FEQ}        ;  // vmfeq.vv
            6'h19: sel = {1'b1, `RVV_FPU_FLE}        ;  // vmfle.vv
            6'h1b: sel = {1'b1, `RVV_FPU_FLT}        ;  // vmflt.vv
            6'h1c: sel = {1'b1, `RVV_FPU_FNE}        ;  // vmfne.vv
            6'h20: sel = {1'b1, `RVV_FPU_DIV}        ;  // vfdiv.vv
            6'h24: sel = {1'b1, {1{1'b0}}, `RVV_FPU_MUL};  // vfmul.vv
            6'h28: sel = {1'b1, {1{1'b0}}, `RVV_FPU_MADD};  // vfmadd.vv
            6'h29: sel = {1'b1, {1{1'b0}}, `RVV_FPU_NMADD};  // vfnmadd.vv
            6'h2a: sel = {1'b1, {1{1'b0}}, `RVV_FPU_MSUB};  // vfmsub.vv
            6'h2b: sel = {1'b1, {1{1'b0}}, `RVV_FPU_NMSUB};  // vfnmsub.vv
            6'h2c: sel = {1'b1, {1{1'b0}}, `RVV_FPU_MACC};  // vfmacc.vv
            6'h2d: sel = {1'b1, {1{1'b0}}, `RVV_FPU_NMACC};  // vfnmacc.vv
            6'h2e: sel = {1'b1, {1{1'b0}}, `RVV_FPU_MSAC};  // vfmsac.vv
            6'h2f: sel = {1'b1, {1{1'b0}}, `RVV_FPU_NMSAC};  // vfnmsac.vv
            6'h30: sel = {1'b1, `RVV_FPU_VFWADD}     ;  // vfwadd.vv
            6'h31: sel = {1'b1, `RVV_FPU_WREDUSUM}   ;  // vfwredusum.vs
            6'h32: sel = {1'b1, `RVV_FPU_VFWSUB}     ;  // vfwsub.vv
            6'h33: sel = {1'b1, `RVV_FPU_WREDOSUM}   ;  // vfwredosum.vs
            6'h34: sel = {1'b1, `RVV_FPU_VFWADDW}    ;  // vfwadd.wv
            6'h36: sel = {1'b1, `RVV_FPU_VFWSUBW}    ;  // vfwsub.wv
            6'h38: sel = {1'b1, {1{1'b0}}, `RVV_FPU_WMUL};  // vfwmul.vv
            6'h3c: sel = {1'b1, {1{1'b0}}, `RVV_FPU_WMACC};  // vfwmacc.vv
            6'h3d: sel = {1'b1, {1{1'b0}}, `RVV_FPU_WNMACC};  // vfwnmacc.vv
            6'h3e: sel = {1'b1, {1{1'b0}}, `RVV_FPU_WMSAC};  // vfwmsac.vv
            6'h3f: sel = {1'b1, {1{1'b0}}, `RVV_FPU_WNMSAC};  // vfwnmsac.vv
            default: ;
            endcase
        end
        3'b101: begin                   // OPFVF
            case (funct6)
            6'h00: sel = {1'b1, {1{1'b0}}, `RVV_FPU_ADD};  // vfadd.vv
            6'h02: sel = {1'b1, {1{1'b0}}, `RVV_FPU_SUB};  // vfsub.vv
            6'h04: sel = {1'b1, `RVV_FPU_MIN}        ;  // vfmin.vv
            6'h06: sel = {1'b1, `RVV_FPU_MAX}        ;  // vfmax.vv
            6'h08: sel = {1'b1, `RVV_FPU_SGNJ}       ;  // vfsgnj.vv
            6'h09: sel = {1'b1, `RVV_FPU_SGNJN}      ;  // vfsgnjn.vv
            6'h0a: sel = {1'b1, `RVV_FPU_SGNJX}      ;  // vfsgnjx.vv
            6'h0e: sel = {1'b1, `RVV_FPU_VFSLIDE1UP} ;  // vfslide1up.vf
            6'h0f: sel = {1'b1, `RVV_FPU_VFSLIDE1DOWN};  // vfslide1down.vf
            6'h10: begin
                if (vm && (vs2 == 5'd0))
                    sel = {1'b1, {1{1'b0}}, `RVV_FPU_VFMVSF}; // vfmv.s.f
            end
            6'h17: begin
                if (!vm)
                    sel = {1'b1, {1{1'b0}}, `RVV_FPU_VFMERGE}; // vfmerge.vfm
                else if (vm && (vs2 == 5'd0))
                    sel = {1'b1, {1{1'b0}}, `RVV_FPU_VFMV}; // vfmv.v.f
            end
            6'h18: sel = {1'b1, `RVV_FPU_FEQ}        ;  // vmfeq.vv
            6'h19: sel = {1'b1, `RVV_FPU_FLE}        ;  // vmfle.vv
            6'h1b: sel = {1'b1, `RVV_FPU_FLT}        ;  // vmflt.vv
            6'h1c: sel = {1'b1, `RVV_FPU_FNE}        ;  // vmfne.vv
            6'h1d: sel = {1'b1, `RVV_FPU_FGT}        ;  // vmfgt.vf
            6'h1f: sel = {1'b1, `RVV_FPU_FGE}        ;  // vmfge.vf
            6'h20: sel = {1'b1, `RVV_FPU_DIV}        ;  // vfdiv.vv
            6'h21: sel = {1'b1, `RVV_FPU_RDIV}       ;  // vfrdiv.vf
            6'h24: sel = {1'b1, {1{1'b0}}, `RVV_FPU_MUL};  // vfmul.vv
            6'h27: sel = {1'b1, {1{1'b0}}, `RVV_FPU_RSUB};  // vfrsub.vf
            6'h28: sel = {1'b1, {1{1'b0}}, `RVV_FPU_MADD};  // vfmadd.vv
            6'h29: sel = {1'b1, {1{1'b0}}, `RVV_FPU_NMADD};  // vfnmadd.vv
            6'h2a: sel = {1'b1, {1{1'b0}}, `RVV_FPU_MSUB};  // vfmsub.vv
            6'h2b: sel = {1'b1, {1{1'b0}}, `RVV_FPU_NMSUB};  // vfnmsub.vv
            6'h2c: sel = {1'b1, {1{1'b0}}, `RVV_FPU_MACC};  // vfmacc.vv
            6'h2d: sel = {1'b1, {1{1'b0}}, `RVV_FPU_NMACC};  // vfnmacc.vv
            6'h2e: sel = {1'b1, {1{1'b0}}, `RVV_FPU_MSAC};  // vfmsac.vv
            6'h2f: sel = {1'b1, {1{1'b0}}, `RVV_FPU_NMSAC};  // vfnmsac.vv
            6'h30: sel = {1'b1, `RVV_FPU_VFWADD}     ;  // vfwadd.vv
            6'h32: sel = {1'b1, `RVV_FPU_VFWSUB}     ;  // vfwsub.vv
            6'h34: sel = {1'b1, `RVV_FPU_VFWADDW}    ;  // vfwadd.wv
            6'h36: sel = {1'b1, `RVV_FPU_VFWSUBW}    ;  // vfwsub.wv
            6'h38: sel = {1'b1, {1{1'b0}}, `RVV_FPU_WMUL};  // vfwmul.vv
            6'h3c: sel = {1'b1, {1{1'b0}}, `RVV_FPU_WMACC};  // vfwmacc.vv
            6'h3d: sel = {1'b1, {1{1'b0}}, `RVV_FPU_WNMACC};  // vfwnmacc.vv
            6'h3e: sel = {1'b1, {1{1'b0}}, `RVV_FPU_WMSAC};  // vfwmsac.vv
            6'h3f: sel = {1'b1, {1{1'b0}}, `RVV_FPU_WNMSAC};  // vfwnmsac.vv
            default: ;
            endcase
        end
        default: ;
        endcase
    end
endmodule

`ifndef SYNTHESIS
// Golden tuples for the unit test.  Layout: [23:21] form, [20:15] funct6,
// [14:13] vm requirement (0=any, 1=requires vm=1, 2=requires vm=0),
// [12:8] predicate value (vs2 value for vs2=0 and unconstrained rows;
// vs1 selector for the extension rows), [7:0] uop_op.
// A test that needs to know whether an encoding is executable asks this
// array rather than keeping another list.
module aq_rvv_isa_golden (
    input  [8:0]  i,
    output reg [23:0] g
);
    always @(*) begin
        g = 24'd0;
        case (i)
         0: g = {3'b000, 6'h00, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_ADD     }; // vadd.vv
         1: g = {3'b000, 6'h01, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_ANDN    }; // vandn.vv
         2: g = {3'b000, 6'h02, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SUB     }; // vsub.vv
         3: g = {3'b000, 6'h04, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_MINU    }; // vminu.vv
         4: g = {3'b000, 6'h05, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_MIN     }; // vmin.vv
         5: g = {3'b000, 6'h06, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_MAXU    }; // vmaxu.vv
         6: g = {3'b000, 6'h07, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_MAX     }; // vmax.vv
         7: g = {3'b000, 6'h09, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_AND     }; // vand.vv
         8: g = {3'b000, 6'h0a, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_OR      }; // vor.vv
         9: g = {3'b000, 6'h0b, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_XOR     }; // vxor.vv
        10: g = {3'b000, 6'h0c, 2'd0, 5'd2 , `RVV_ALU_VRGATHER           }; // vrgather.vv
        11: g = {3'b000, 6'h0e, 2'd0, 5'd2 , `RVV_ALU_VRGATHER           }; // vrgatherei16.vv
        12: g = {3'b000, 6'h10, 2'd2, 5'd2 , {1{1'b0}}, `RVV_ALU_VADC    }; // vadc.vvm
        13: g = {3'b000, 6'h11, 2'd2, 5'd2 , {1{1'b0}}, `RVV_ALU_VMADC   }; // vmadc.vvm
        14: g = {3'b000, 6'h11, 2'd1, 5'd2 , {1{1'b0}}, `RVV_ALU_VMADC   }; // vmadc.vv
        15: g = {3'b000, 6'h12, 2'd2, 5'd2 , {1{1'b0}}, `RVV_ALU_VSBC    }; // vsbc.vvm
        16: g = {3'b000, 6'h13, 2'd2, 5'd2 , {1{1'b0}}, `RVV_ALU_VMSBC   }; // vmsbc.vvm
        17: g = {3'b000, 6'h13, 2'd1, 5'd2 , {1{1'b0}}, `RVV_ALU_VMSBC   }; // vmsbc.vv
        18: g = {3'b000, 6'h14, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_ROR     }; // vror.vv
        19: g = {3'b000, 6'h15, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_ROL     }; // vrol.vv
        20: g = {3'b000, 6'h17, 2'd2, 5'd2 , {3{1'b0}}, `RVV_ALU_MERGE   }; // vmerge.vvm
        21: g = {3'b000, 6'h17, 2'd1, 5'd0 , {3{1'b0}}, `RVV_ALU_MV      }; // vmv.v.v
        22: g = {3'b000, 6'h18, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SEQ     }; // vmseq.vv
        23: g = {3'b000, 6'h19, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SNE     }; // vmsne.vv
        24: g = {3'b000, 6'h1a, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SLTU    }; // vmsltu.vv
        25: g = {3'b000, 6'h1b, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SLT     }; // vmslt.vv
        26: g = {3'b000, 6'h1c, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SLEU    }; // vmsleu.vv
        27: g = {3'b000, 6'h1d, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SLE     }; // vmsle.vv
        28: g = {3'b000, 6'h20, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_SADDU   }; // vsaddu.vv
        29: g = {3'b000, 6'h21, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_SADD    }; // vsadd.vv
        30: g = {3'b000, 6'h22, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_SSUBU   }; // vssubu.vv
        31: g = {3'b000, 6'h23, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_SSUB    }; // vssub.vv
        32: g = {3'b000, 6'h25, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SLL     }; // vsll.vv
        33: g = {3'b000, 6'h27, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VSMUL   }; // vsmul.vv
        34: g = {3'b000, 6'h28, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SRL     }; // vsrl.vv
        35: g = {3'b000, 6'h29, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SRA     }; // vsra.vv
        36: g = {3'b000, 6'h2a, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_SSRL    }; // vssrl.vv
        37: g = {3'b000, 6'h2b, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_SSRA    }; // vssra.vv
        38: g = {3'b000, 6'h2c, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VNSRL   }; // vnsrl.wv
        39: g = {3'b000, 6'h2d, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VNSRA   }; // vnsra.wv
        40: g = {3'b000, 6'h2e, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VNCLIPU }; // vnclipu.wv
        41: g = {3'b000, 6'h2f, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VNCLIP  }; // vnclip.wv
        42: g = {3'b000, 6'h30, 2'd0, 5'd2 , `RVV_ALU_VWREDSUMU          }; // vwredsumu.vs
        43: g = {3'b000, 6'h31, 2'd0, 5'd2 , `RVV_ALU_VWREDSUM           }; // vwredsum.vs
        44: g = {3'b000, 6'h35, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VWSLL   }; // vwsll.vv
        45: g = {3'b010, 6'h00, 2'd0, 5'd2 , `RVV_ALU_VREDSUM            }; // vredsum.vs
        46: g = {3'b010, 6'h01, 2'd0, 5'd2 , `RVV_ALU_VREDAND            }; // vredand.vs
        47: g = {3'b010, 6'h02, 2'd0, 5'd2 , `RVV_ALU_VREDOR             }; // vredor.vs
        48: g = {3'b010, 6'h03, 2'd0, 5'd2 , `RVV_ALU_VREDXOR            }; // vredxor.vs
        49: g = {3'b010, 6'h04, 2'd0, 5'd2 , `RVV_ALU_VREDMINU           }; // vredminu.vs
        50: g = {3'b010, 6'h05, 2'd0, 5'd2 , `RVV_ALU_VREDMIN            }; // vredmin.vs
        51: g = {3'b010, 6'h06, 2'd0, 5'd2 , `RVV_ALU_VREDMAXU           }; // vredmaxu.vs
        52: g = {3'b010, 6'h07, 2'd0, 5'd2 , `RVV_ALU_VREDMAX            }; // vredmax.vs
        53: g = {3'b010, 6'h08, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_VAADDU  }; // vaaddu.vv
        54: g = {3'b010, 6'h09, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_VAADD   }; // vaadd.vv
        55: g = {3'b010, 6'h0a, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_VASUBU  }; // vasubu.vv
        56: g = {3'b010, 6'h0b, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_VASUB   }; // vasub.vv
        57: g = {3'b010, 6'h10, 2'd1, 5'd0 , {1{1'b0}}, `RVV_ALU_VMVXS   }; // vmv.x.s
        58: g = {3'b010, 6'h10, 2'd0, 5'd16, {1{1'b0}}, `RVV_ALU_VCPOPM  }; // vcpop.m
        59: g = {3'b010, 6'h10, 2'd0, 5'd17, {1{1'b0}}, `RVV_ALU_VFIRSTM }; // vfirst.m
        60: g = {3'b010, 6'h12, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VZEXT   }; // vzext.vf8
        61: g = {3'b010, 6'h12, 2'd0, 5'd3 , {1{1'b0}}, `RVV_ALU_VSEXT   }; // vsext.vf8
        62: g = {3'b010, 6'h12, 2'd0, 5'd4 , {1{1'b0}}, `RVV_ALU_VZEXT   }; // vzext.vf4
        63: g = {3'b010, 6'h12, 2'd0, 5'd5 , {1{1'b0}}, `RVV_ALU_VSEXT   }; // vsext.vf4
        64: g = {3'b010, 6'h12, 2'd0, 5'd6 , {1{1'b0}}, `RVV_ALU_VZEXT   }; // vzext.vf2
        65: g = {3'b010, 6'h12, 2'd0, 5'd7 , {1{1'b0}}, `RVV_ALU_VSEXT   }; // vsext.vf2
        66: g = {3'b010, 6'h12, 2'd0, 5'd8 , {1{1'b0}}, `RVV_ALU_VBREV8  }; // vbrev8.v
        67: g = {3'b010, 6'h12, 2'd0, 5'd9 , {1{1'b0}}, `RVV_ALU_VREV8   }; // vrev8.v
        68: g = {3'b010, 6'h12, 2'd0, 5'd10, {1{1'b0}}, `RVV_ALU_VBREV   }; // vbrev.v
        69: g = {3'b010, 6'h12, 2'd0, 5'd12, {1{1'b0}}, `RVV_ALU_VCLZ    }; // vclz.v
        70: g = {3'b010, 6'h12, 2'd0, 5'd13, {1{1'b0}}, `RVV_ALU_VCTZ    }; // vctz.v
        71: g = {3'b010, 6'h12, 2'd0, 5'd14, {1{1'b0}}, `RVV_ALU_VCPOPV  }; // vcpop.v
        72: g = {3'b010, 6'h14, 2'd0, 5'd1 , `RVV_ALU_VMSBF              }; // vmsbf.m
        73: g = {3'b010, 6'h14, 2'd0, 5'd2 , `RVV_ALU_VMSOF              }; // vmsof.m
        74: g = {3'b010, 6'h14, 2'd0, 5'd3 , `RVV_ALU_VMSIF              }; // vmsif.m
        75: g = {3'b010, 6'h14, 2'd0, 5'd16, `RVV_ALU_VIOTA              }; // viota.m
        76: g = {3'b010, 6'h14, 2'd0, 5'd17, `RVV_ALU_VID                }; // vid.v
        77: g = {3'b010, 6'h17, 2'd1, 5'd2 , `RVV_ALU_VCOMPRESS          }; // vcompress.vm
        78: g = {3'b010, 6'h18, 2'd1, 5'd2 , {1{1'b0}}, `RVV_ALU_VMANDN  }; // vmandn.mm
        79: g = {3'b010, 6'h19, 2'd1, 5'd2 , {1{1'b0}}, `RVV_ALU_VMAND   }; // vmand.mm
        80: g = {3'b010, 6'h1a, 2'd1, 5'd2 , {1{1'b0}}, `RVV_ALU_VMOR    }; // vmor.mm
        81: g = {3'b010, 6'h1b, 2'd1, 5'd2 , {1{1'b0}}, `RVV_ALU_VMXOR   }; // vmxor.mm
        82: g = {3'b010, 6'h1c, 2'd1, 5'd2 , {1{1'b0}}, `RVV_ALU_VMORN   }; // vmorn.mm
        83: g = {3'b010, 6'h1d, 2'd1, 5'd2 , {1{1'b0}}, `RVV_ALU_VMNAND  }; // vmnand.mm
        84: g = {3'b010, 6'h1e, 2'd1, 5'd2 , {1{1'b0}}, `RVV_ALU_VMNOR   }; // vmnor.mm
        85: g = {3'b010, 6'h1f, 2'd1, 5'd2 , {1{1'b0}}, `RVV_ALU_VMXNOR  }; // vmxnor.mm
        86: g = {3'b010, 6'h20, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_DIVU    }; // vdivu.vv
        87: g = {3'b010, 6'h21, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_DIV     }; // vdiv.vv
        88: g = {3'b010, 6'h22, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_REMU    }; // vremu.vv
        89: g = {3'b010, 6'h23, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_REM     }; // vrem.vv
        90: g = {3'b010, 6'h24, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_MULHU   }; // vmulhu.vv
        91: g = {3'b010, 6'h25, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_MUL     }; // vmul.vv
        92: g = {3'b010, 6'h26, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_MULHSU  }; // vmulhsu.vv
        93: g = {3'b010, 6'h27, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_MULH    }; // vmulh.vv
        94: g = {3'b010, 6'h29, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_MADD    }; // vmadd.vv
        95: g = {3'b010, 6'h2b, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_NMSUB   }; // vnmsub.vv
        96: g = {3'b010, 6'h2d, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_MAC     }; // vmacc.vv
        97: g = {3'b010, 6'h2f, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_NMSAC   }; // vnmsac.vv
        98: g = {3'b010, 6'h30, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_WADDU   }; // vwaddu.vv
        99: g = {3'b010, 6'h31, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_WADD    }; // vwadd.vv
        100: g = {3'b010, 6'h32, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_WSUBU   }; // vwsubu.vv
        101: g = {3'b010, 6'h33, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_WSUB    }; // vwsub.vv
        102: g = {3'b010, 6'h34, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_WADDUW  }; // vwaddu.wv
        103: g = {3'b010, 6'h35, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_WADDW   }; // vwadd.wv
        104: g = {3'b010, 6'h36, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_WSUBUW  }; // vwsubu.wv
        105: g = {3'b010, 6'h37, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_WSUBW   }; // vwsub.wv
        106: g = {3'b010, 6'h38, 2'd0, 5'd2 , {1{1'b0}}, `RVV_MDU_WMULU   }; // vwmulu.vv
        107: g = {3'b010, 6'h3a, 2'd0, 5'd2 , {1{1'b0}}, `RVV_MDU_WMULSU  }; // vwmulsu.vv
        108: g = {3'b010, 6'h3b, 2'd0, 5'd2 , {1{1'b0}}, `RVV_MDU_WMUL    }; // vwmul.vv
        109: g = {3'b010, 6'h3c, 2'd0, 5'd2 , {1{1'b0}}, `RVV_MDU_WMACCU  }; // vwmaccu.vv
        110: g = {3'b010, 6'h3d, 2'd0, 5'd2 , {1{1'b0}}, `RVV_MDU_WMACC   }; // vwmacc.vv
        111: g = {3'b010, 6'h3f, 2'd0, 5'd2 , {1{1'b0}}, `RVV_MDU_WMACCSU }; // vwmaccsu.vv
        112: g = {3'b110, 6'h08, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_VAADDU  }; // vaaddu.vv
        113: g = {3'b110, 6'h09, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_VAADD   }; // vaadd.vv
        114: g = {3'b110, 6'h0a, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_VASUBU  }; // vasubu.vv
        115: g = {3'b110, 6'h0b, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_VASUB   }; // vasub.vv
        116: g = {3'b110, 6'h0e, 2'd0, 5'd2 , `RVV_ALU_VSLIDE1UP          }; // vslide1up.vx
        117: g = {3'b110, 6'h0f, 2'd0, 5'd2 , `RVV_ALU_VSLIDE1DOWN        }; // vslide1down.vx
        118: g = {3'b110, 6'h10, 2'd1, 5'd0 , {1{1'b0}}, `RVV_ALU_VMVSX   }; // vmv.s.x
        119: g = {3'b110, 6'h20, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_DIVU    }; // vdivu.vv
        120: g = {3'b110, 6'h21, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_DIV     }; // vdiv.vv
        121: g = {3'b110, 6'h22, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_REMU    }; // vremu.vv
        122: g = {3'b110, 6'h23, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_REM     }; // vrem.vv
        123: g = {3'b110, 6'h24, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_MULHU   }; // vmulhu.vv
        124: g = {3'b110, 6'h25, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_MUL     }; // vmul.vv
        125: g = {3'b110, 6'h26, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_MULHSU  }; // vmulhsu.vv
        126: g = {3'b110, 6'h27, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_MULH    }; // vmulh.vv
        127: g = {3'b110, 6'h29, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_MADD    }; // vmadd.vv
        128: g = {3'b110, 6'h2b, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_NMSUB   }; // vnmsub.vv
        129: g = {3'b110, 6'h2d, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_MAC     }; // vmacc.vv
        130: g = {3'b110, 6'h2f, 2'd0, 5'd2 , {2{1'b0}}, `RVV_MDU_NMSAC   }; // vnmsac.vv
        131: g = {3'b110, 6'h30, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_WADDU   }; // vwaddu.vv
        132: g = {3'b110, 6'h31, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_WADD    }; // vwadd.vv
        133: g = {3'b110, 6'h32, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_WSUBU   }; // vwsubu.vv
        134: g = {3'b110, 6'h33, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_WSUB    }; // vwsub.vv
        135: g = {3'b110, 6'h34, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_WADDUW  }; // vwaddu.wv
        136: g = {3'b110, 6'h35, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_WADDW   }; // vwadd.wv
        137: g = {3'b110, 6'h36, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_WSUBUW  }; // vwsubu.wv
        138: g = {3'b110, 6'h37, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_WSUBW   }; // vwsub.wv
        139: g = {3'b110, 6'h38, 2'd0, 5'd2 , {1{1'b0}}, `RVV_MDU_WMULU   }; // vwmulu.vv
        140: g = {3'b110, 6'h3a, 2'd0, 5'd2 , {1{1'b0}}, `RVV_MDU_WMULSU  }; // vwmulsu.vv
        141: g = {3'b110, 6'h3b, 2'd0, 5'd2 , {1{1'b0}}, `RVV_MDU_WMUL    }; // vwmul.vv
        142: g = {3'b110, 6'h3c, 2'd0, 5'd2 , {1{1'b0}}, `RVV_MDU_WMACCU  }; // vwmaccu.vv
        143: g = {3'b110, 6'h3d, 2'd0, 5'd2 , {1{1'b0}}, `RVV_MDU_WMACC   }; // vwmacc.vv
        144: g = {3'b110, 6'h3e, 2'd0, 5'd2 , {1{1'b0}}, `RVV_MDU_WMACCUS }; // vwmaccus.vx
        145: g = {3'b110, 6'h3f, 2'd0, 5'd2 , {1{1'b0}}, `RVV_MDU_WMACCSU }; // vwmaccsu.vv
        146: g = {3'b100, 6'h00, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_ADD     }; // vadd.vv
        147: g = {3'b100, 6'h01, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_ANDN    }; // vandn.vv
        148: g = {3'b100, 6'h02, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SUB     }; // vsub.vv
        149: g = {3'b100, 6'h03, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_RSUB    }; // vrsub.vx
        150: g = {3'b100, 6'h04, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_MINU    }; // vminu.vv
        151: g = {3'b100, 6'h05, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_MIN     }; // vmin.vv
        152: g = {3'b100, 6'h06, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_MAXU    }; // vmaxu.vv
        153: g = {3'b100, 6'h07, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_MAX     }; // vmax.vv
        154: g = {3'b100, 6'h09, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_AND     }; // vand.vv
        155: g = {3'b100, 6'h0a, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_OR      }; // vor.vv
        156: g = {3'b100, 6'h0b, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_XOR     }; // vxor.vv
        157: g = {3'b100, 6'h0c, 2'd0, 5'd2 , `RVV_ALU_VRGATHER           }; // vrgather.vx
        158: g = {3'b100, 6'h0e, 2'd0, 5'd2 , `RVV_ALU_VSLIDEUP           }; // vslideup.vx
        159: g = {3'b100, 6'h0f, 2'd0, 5'd2 , `RVV_ALU_VSLIDEDOWN         }; // vslidedown.vx
        160: g = {3'b100, 6'h10, 2'd2, 5'd2 , {1{1'b0}}, `RVV_ALU_VADC    }; // vadc.vxm
        161: g = {3'b100, 6'h11, 2'd2, 5'd2 , {1{1'b0}}, `RVV_ALU_VMADC   }; // vmadc.vxm
        162: g = {3'b100, 6'h11, 2'd1, 5'd2 , {1{1'b0}}, `RVV_ALU_VMADC   }; // vmadc.vx
        163: g = {3'b100, 6'h12, 2'd2, 5'd2 , {1{1'b0}}, `RVV_ALU_VSBC    }; // vsbc.vxm
        164: g = {3'b100, 6'h13, 2'd2, 5'd2 , {1{1'b0}}, `RVV_ALU_VMSBC   }; // vmsbc.vxm
        165: g = {3'b100, 6'h13, 2'd1, 5'd2 , {1{1'b0}}, `RVV_ALU_VMSBC   }; // vmsbc.vx
        166: g = {3'b100, 6'h14, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_ROR     }; // vror.vv
        167: g = {3'b100, 6'h15, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_ROL     }; // vrol.vv
        168: g = {3'b100, 6'h17, 2'd2, 5'd2 , {3{1'b0}}, `RVV_ALU_MERGE   }; // vmerge.vxm
        169: g = {3'b100, 6'h17, 2'd1, 5'd0 , {3{1'b0}}, `RVV_ALU_MV      }; // vmv.v.x
        170: g = {3'b100, 6'h18, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SEQ     }; // vmseq.vv
        171: g = {3'b100, 6'h19, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SNE     }; // vmsne.vv
        172: g = {3'b100, 6'h1a, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SLTU    }; // vmsltu.vv
        173: g = {3'b100, 6'h1b, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SLT     }; // vmslt.vv
        174: g = {3'b100, 6'h1c, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SLEU    }; // vmsleu.vv
        175: g = {3'b100, 6'h1d, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SLE     }; // vmsle.vv
        176: g = {3'b100, 6'h1e, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SGTU    }; // vmsgtu.vx
        177: g = {3'b100, 6'h1f, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SGT     }; // vmsgt.vx
        178: g = {3'b100, 6'h20, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_SADDU   }; // vsaddu.vv
        179: g = {3'b100, 6'h21, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_SADD    }; // vsadd.vv
        180: g = {3'b100, 6'h22, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_SSUBU   }; // vssubu.vv
        181: g = {3'b100, 6'h23, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_SSUB    }; // vssub.vv
        182: g = {3'b100, 6'h25, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SLL     }; // vsll.vv
        183: g = {3'b100, 6'h27, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VSMUL   }; // vsmul.vv
        184: g = {3'b100, 6'h28, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SRL     }; // vsrl.vv
        185: g = {3'b100, 6'h29, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SRA     }; // vsra.vv
        186: g = {3'b100, 6'h2a, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_SSRL    }; // vssrl.vv
        187: g = {3'b100, 6'h2b, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_SSRA    }; // vssra.vv
        188: g = {3'b100, 6'h2c, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VNSRL   }; // vnsrl.wv
        189: g = {3'b100, 6'h2d, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VNSRA   }; // vnsra.wv
        190: g = {3'b100, 6'h2e, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VNCLIPU }; // vnclipu.wv
        191: g = {3'b100, 6'h2f, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VNCLIP  }; // vnclip.wv
        192: g = {3'b100, 6'h35, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VWSLL   }; // vwsll.vv
        193: g = {3'b011, 6'h00, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_ADD     }; // vadd.vv
        194: g = {3'b011, 6'h03, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_RSUB    }; // vrsub.vx
        195: g = {3'b011, 6'h09, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_AND     }; // vand.vv
        196: g = {3'b011, 6'h0a, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_OR      }; // vor.vv
        197: g = {3'b011, 6'h0b, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_XOR     }; // vxor.vv
        198: g = {3'b011, 6'h0c, 2'd0, 5'd2 , `RVV_ALU_VRGATHER           }; // vrgather.vi
        199: g = {3'b011, 6'h0e, 2'd0, 5'd2 , `RVV_ALU_VSLIDEUP           }; // vslideup.vi
        200: g = {3'b011, 6'h0f, 2'd0, 5'd2 , `RVV_ALU_VSLIDEDOWN         }; // vslidedown.vi
        201: g = {3'b011, 6'h10, 2'd2, 5'd2 , {1{1'b0}}, `RVV_ALU_VADC    }; // vadc.vim
        202: g = {3'b011, 6'h11, 2'd2, 5'd2 , {1{1'b0}}, `RVV_ALU_VMADC   }; // vmadc.vim
        203: g = {3'b011, 6'h11, 2'd1, 5'd2 , {1{1'b0}}, `RVV_ALU_VMADC   }; // vmadc.vi
        204: g = {3'b011, 6'h14, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_ROR     }; // vror.vv
        205: g = {3'b011, 6'h15, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_ROR     }; // vror.vv
        206: g = {3'b011, 6'h17, 2'd2, 5'd2 , {3{1'b0}}, `RVV_ALU_MERGE   }; // vmerge.vim
        207: g = {3'b011, 6'h17, 2'd1, 5'd0 , {3{1'b0}}, `RVV_ALU_MV      }; // vmv.v.i
        208: g = {3'b011, 6'h18, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SEQ     }; // vmseq.vv
        209: g = {3'b011, 6'h19, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SNE     }; // vmsne.vv
        210: g = {3'b011, 6'h1c, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SLEU    }; // vmsleu.vv
        211: g = {3'b011, 6'h1d, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SLE     }; // vmsle.vv
        212: g = {3'b011, 6'h1e, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SGTU    }; // vmsgtu.vx
        213: g = {3'b011, 6'h1f, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SGT     }; // vmsgt.vx
        214: g = {3'b011, 6'h20, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_SADDU   }; // vsaddu.vv
        215: g = {3'b011, 6'h21, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_SADD    }; // vsadd.vv
        216: g = {3'b011, 6'h25, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SLL     }; // vsll.vv
        217: g = {3'b011, 6'h27, 2'd1, 5'd0 , {1{1'b0}}, `RVV_ALU_VMV1R   }; // vmv1r.v
        218: g = {3'b011, 6'h27, 2'd1, 5'd1 , {1{1'b0}}, `RVV_ALU_VMV2R   }; // vmv2r.v
        219: g = {3'b011, 6'h27, 2'd1, 5'd3 , {1{1'b0}}, `RVV_ALU_VMV4R   }; // vmv4r.v
        220: g = {3'b011, 6'h27, 2'd1, 5'd7 , {1{1'b0}}, `RVV_ALU_VMV8R   }; // vmv8r.v
        221: g = {3'b011, 6'h28, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SRL     }; // vsrl.vv
        222: g = {3'b011, 6'h29, 2'd0, 5'd2 , {3{1'b0}}, `RVV_ALU_SRA     }; // vsra.vv
        223: g = {3'b011, 6'h2a, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_SSRL    }; // vssrl.vv
        224: g = {3'b011, 6'h2b, 2'd0, 5'd2 , {2{1'b0}}, `RVV_ALU_SSRA    }; // vssra.vv
        225: g = {3'b011, 6'h2c, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VNSRL   }; // vnsrl.wv
        226: g = {3'b011, 6'h2d, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VNSRA   }; // vnsra.wv
        227: g = {3'b011, 6'h2e, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VNCLIPU }; // vnclipu.wv
        228: g = {3'b011, 6'h2f, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VNCLIP  }; // vnclip.wv
        229: g = {3'b011, 6'h35, 2'd0, 5'd2 , {1{1'b0}}, `RVV_ALU_VWSLL   }; // vwsll.vv
        230: g = {3'b001, 6'h00, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_ADD     }; // vfadd.vv
        231: g = {3'b001, 6'h01, 2'd0, 5'd2 , `RVV_FPU_REDUSUM            }; // vfredusum.vs
        232: g = {3'b001, 6'h02, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_SUB     }; // vfsub.vv
        233: g = {3'b001, 6'h03, 2'd0, 5'd2 , `RVV_FPU_REDOSUM            }; // vfredosum.vs
        234: g = {3'b001, 6'h04, 2'd0, 5'd2 , `RVV_FPU_MIN                }; // vfmin.vv
        235: g = {3'b001, 6'h05, 2'd0, 5'd2 , `RVV_FPU_REDMIN             }; // vfredmin.vs
        236: g = {3'b001, 6'h06, 2'd0, 5'd2 , `RVV_FPU_MAX                }; // vfmax.vv
        237: g = {3'b001, 6'h07, 2'd0, 5'd2 , `RVV_FPU_REDMAX             }; // vfredmax.vs
        238: g = {3'b001, 6'h08, 2'd0, 5'd2 , `RVV_FPU_SGNJ               }; // vfsgnj.vv
        239: g = {3'b001, 6'h09, 2'd0, 5'd2 , `RVV_FPU_SGNJN              }; // vfsgnjn.vv
        240: g = {3'b001, 6'h0a, 2'd0, 5'd2 , `RVV_FPU_SGNJX              }; // vfsgnjx.vv
        241: g = {3'b001, 6'h10, 2'd1, 5'd0 , {1{1'b0}}, `RVV_FPU_VFMVFS  }; // vfmv.f.s
        242: g = {3'b001, 6'h12, 2'd0, 5'd0 , `RVV_FPU_VFCVTXUFV          }; // vfcvt.xu.f.v
        243: g = {3'b001, 6'h12, 2'd0, 5'd1 , `RVV_FPU_VFCVTXFV           }; // vfcvt.x.f.v
        244: g = {3'b001, 6'h12, 2'd0, 5'd2 , `RVV_FPU_VFCVTFXUV          }; // vfcvt.f.xu.v
        245: g = {3'b001, 6'h12, 2'd0, 5'd3 , `RVV_FPU_VFCVTFXV           }; // vfcvt.f.x.v
        246: g = {3'b001, 6'h12, 2'd0, 5'd6 , `RVV_FPU_VFCVTRTZXUFV       }; // vfcvt.rtz.xu.f.v
        247: g = {3'b001, 6'h12, 2'd0, 5'd7 , `RVV_FPU_VFCVTRTZXFV        }; // vfcvt.rtz.x.f.v
        248: g = {3'b001, 6'h12, 2'd0, 5'd8 , `RVV_FPU_VFWCVTXUFV         }; // vfwcvt.xu.f.v
        249: g = {3'b001, 6'h12, 2'd0, 5'd9 , `RVV_FPU_VFWCVTXFV          }; // vfwcvt.x.f.v
        250: g = {3'b001, 6'h12, 2'd0, 5'd10, `RVV_FPU_VFWCVTFXUV         }; // vfwcvt.f.xu.v
        251: g = {3'b001, 6'h12, 2'd0, 5'd11, `RVV_FPU_VFWCVTFXV          }; // vfwcvt.f.x.v
        252: g = {3'b001, 6'h12, 2'd0, 5'd12, `RVV_FPU_VFWCVTFFV          }; // vfwcvt.f.f.v
        253: g = {3'b001, 6'h12, 2'd0, 5'd14, `RVV_FPU_VFWCVTRTZXUFV      }; // vfwcvt.rtz.xu.f.v
        254: g = {3'b001, 6'h12, 2'd0, 5'd15, `RVV_FPU_VFWCVTRTZXFV       }; // vfwcvt.rtz.x.f.v
        255: g = {3'b001, 6'h12, 2'd0, 5'd16, `RVV_FPU_VFNCVTXUFW         }; // vfncvt.xu.f.w
        256: g = {3'b001, 6'h12, 2'd0, 5'd17, `RVV_FPU_VFNCVTXFW          }; // vfncvt.x.f.w
        257: g = {3'b001, 6'h12, 2'd0, 5'd18, `RVV_FPU_VFNCVTFXUW         }; // vfncvt.f.xu.w
        258: g = {3'b001, 6'h12, 2'd0, 5'd19, `RVV_FPU_VFNCVTFXW          }; // vfncvt.f.x.w
        259: g = {3'b001, 6'h12, 2'd0, 5'd20, `RVV_FPU_VFNCVTFFW          }; // vfncvt.f.f.w
        260: g = {3'b001, 6'h12, 2'd0, 5'd21, `RVV_FPU_VFNCVTRODFFW       }; // vfncvt.rod.f.f.w
        261: g = {3'b001, 6'h12, 2'd0, 5'd22, `RVV_FPU_VFNCVTRTZXUFW      }; // vfncvt.rtz.xu.f.w
        262: g = {3'b001, 6'h12, 2'd0, 5'd23, `RVV_FPU_VFNCVTRTZXFW       }; // vfncvt.rtz.x.f.w
        263: g = {3'b001, 6'h13, 2'd0, 5'd0 , `RVV_FPU_SQRT               }; // vfsqrt.v
        264: g = {3'b001, 6'h13, 2'd0, 5'd4 , `RVV_FPU_RSQRT7             }; // vfrsqrt7.v
        265: g = {3'b001, 6'h13, 2'd0, 5'd5 , `RVV_FPU_REC7               }; // vfrec7.v
        266: g = {3'b001, 6'h13, 2'd0, 5'd16, `RVV_FPU_CLASS              }; // vfclass.v
        267: g = {3'b001, 6'h18, 2'd0, 5'd2 , `RVV_FPU_FEQ                }; // vmfeq.vv
        268: g = {3'b001, 6'h19, 2'd0, 5'd2 , `RVV_FPU_FLE                }; // vmfle.vv
        269: g = {3'b001, 6'h1b, 2'd0, 5'd2 , `RVV_FPU_FLT                }; // vmflt.vv
        270: g = {3'b001, 6'h1c, 2'd0, 5'd2 , `RVV_FPU_FNE                }; // vmfne.vv
        271: g = {3'b001, 6'h20, 2'd0, 5'd2 , `RVV_FPU_DIV                }; // vfdiv.vv
        272: g = {3'b001, 6'h24, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_MUL     }; // vfmul.vv
        273: g = {3'b001, 6'h28, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_MADD    }; // vfmadd.vv
        274: g = {3'b001, 6'h29, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_NMADD   }; // vfnmadd.vv
        275: g = {3'b001, 6'h2a, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_MSUB    }; // vfmsub.vv
        276: g = {3'b001, 6'h2b, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_NMSUB   }; // vfnmsub.vv
        277: g = {3'b001, 6'h2c, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_MACC    }; // vfmacc.vv
        278: g = {3'b001, 6'h2d, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_NMACC   }; // vfnmacc.vv
        279: g = {3'b001, 6'h2e, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_MSAC    }; // vfmsac.vv
        280: g = {3'b001, 6'h2f, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_NMSAC   }; // vfnmsac.vv
        281: g = {3'b001, 6'h30, 2'd0, 5'd2 , `RVV_FPU_VFWADD             }; // vfwadd.vv
        282: g = {3'b001, 6'h31, 2'd0, 5'd2 , `RVV_FPU_WREDUSUM           }; // vfwredusum.vs
        283: g = {3'b001, 6'h32, 2'd0, 5'd2 , `RVV_FPU_VFWSUB             }; // vfwsub.vv
        284: g = {3'b001, 6'h33, 2'd0, 5'd2 , `RVV_FPU_WREDOSUM           }; // vfwredosum.vs
        285: g = {3'b001, 6'h34, 2'd0, 5'd2 , `RVV_FPU_VFWADDW            }; // vfwadd.wv
        286: g = {3'b001, 6'h36, 2'd0, 5'd2 , `RVV_FPU_VFWSUBW            }; // vfwsub.wv
        287: g = {3'b001, 6'h38, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_WMUL    }; // vfwmul.vv
        288: g = {3'b001, 6'h3c, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_WMACC   }; // vfwmacc.vv
        289: g = {3'b001, 6'h3d, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_WNMACC  }; // vfwnmacc.vv
        290: g = {3'b001, 6'h3e, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_WMSAC   }; // vfwmsac.vv
        291: g = {3'b001, 6'h3f, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_WNMSAC  }; // vfwnmsac.vv
        292: g = {3'b101, 6'h00, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_ADD     }; // vfadd.vv
        293: g = {3'b101, 6'h02, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_SUB     }; // vfsub.vv
        294: g = {3'b101, 6'h04, 2'd0, 5'd2 , `RVV_FPU_MIN                }; // vfmin.vv
        295: g = {3'b101, 6'h06, 2'd0, 5'd2 , `RVV_FPU_MAX                }; // vfmax.vv
        296: g = {3'b101, 6'h08, 2'd0, 5'd2 , `RVV_FPU_SGNJ               }; // vfsgnj.vv
        297: g = {3'b101, 6'h09, 2'd0, 5'd2 , `RVV_FPU_SGNJN              }; // vfsgnjn.vv
        298: g = {3'b101, 6'h0a, 2'd0, 5'd2 , `RVV_FPU_SGNJX              }; // vfsgnjx.vv
        299: g = {3'b101, 6'h0e, 2'd0, 5'd2 , `RVV_FPU_VFSLIDE1UP         }; // vfslide1up.vf
        300: g = {3'b101, 6'h0f, 2'd0, 5'd2 , `RVV_FPU_VFSLIDE1DOWN       }; // vfslide1down.vf
        301: g = {3'b101, 6'h10, 2'd1, 5'd0 , {1{1'b0}}, `RVV_FPU_VFMVSF  }; // vfmv.s.f
        302: g = {3'b101, 6'h17, 2'd2, 5'd2 , {1{1'b0}}, `RVV_FPU_VFMERGE }; // vfmerge.vfm
        303: g = {3'b101, 6'h17, 2'd1, 5'd0 , {1{1'b0}}, `RVV_FPU_VFMV    }; // vfmv.v.f
        304: g = {3'b101, 6'h18, 2'd0, 5'd2 , `RVV_FPU_FEQ                }; // vmfeq.vv
        305: g = {3'b101, 6'h19, 2'd0, 5'd2 , `RVV_FPU_FLE                }; // vmfle.vv
        306: g = {3'b101, 6'h1b, 2'd0, 5'd2 , `RVV_FPU_FLT                }; // vmflt.vv
        307: g = {3'b101, 6'h1c, 2'd0, 5'd2 , `RVV_FPU_FNE                }; // vmfne.vv
        308: g = {3'b101, 6'h1d, 2'd0, 5'd2 , `RVV_FPU_FGT                }; // vmfgt.vf
        309: g = {3'b101, 6'h1f, 2'd0, 5'd2 , `RVV_FPU_FGE                }; // vmfge.vf
        310: g = {3'b101, 6'h20, 2'd0, 5'd2 , `RVV_FPU_DIV                }; // vfdiv.vv
        311: g = {3'b101, 6'h21, 2'd0, 5'd2 , `RVV_FPU_RDIV               }; // vfrdiv.vf
        312: g = {3'b101, 6'h24, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_MUL     }; // vfmul.vv
        313: g = {3'b101, 6'h27, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_RSUB    }; // vfrsub.vf
        314: g = {3'b101, 6'h28, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_MADD    }; // vfmadd.vv
        315: g = {3'b101, 6'h29, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_NMADD   }; // vfnmadd.vv
        316: g = {3'b101, 6'h2a, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_MSUB    }; // vfmsub.vv
        317: g = {3'b101, 6'h2b, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_NMSUB   }; // vfnmsub.vv
        318: g = {3'b101, 6'h2c, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_MACC    }; // vfmacc.vv
        319: g = {3'b101, 6'h2d, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_NMACC   }; // vfnmacc.vv
        320: g = {3'b101, 6'h2e, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_MSAC    }; // vfmsac.vv
        321: g = {3'b101, 6'h2f, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_NMSAC   }; // vfnmsac.vv
        322: g = {3'b101, 6'h30, 2'd0, 5'd2 , `RVV_FPU_VFWADD             }; // vfwadd.vv
        323: g = {3'b101, 6'h32, 2'd0, 5'd2 , `RVV_FPU_VFWSUB             }; // vfwsub.vv
        324: g = {3'b101, 6'h34, 2'd0, 5'd2 , `RVV_FPU_VFWADDW            }; // vfwadd.wv
        325: g = {3'b101, 6'h36, 2'd0, 5'd2 , `RVV_FPU_VFWSUBW            }; // vfwsub.wv
        326: g = {3'b101, 6'h38, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_WMUL    }; // vfwmul.vv
        327: g = {3'b101, 6'h3c, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_WMACC   }; // vfwmacc.vv
        328: g = {3'b101, 6'h3d, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_WNMACC  }; // vfwnmacc.vv
        329: g = {3'b101, 6'h3e, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_WMSAC   }; // vfwmsac.vv
        330: g = {3'b101, 6'h3f, 2'd0, 5'd2 , {1{1'b0}}, `RVV_FPU_WNMSAC  }; // vfwnmsac.vv
        default: ;
        endcase
    end
endmodule
`endif
