`ifndef AQ_RVV_CFIG_H
`define AQ_RVV_CFIG_H

/**********************************************************
 * RVV 1.0 configuration for the 64-bit datapath variant of
 * the C906-class core.
 *
 *   VLEN = 128  : one architectural vector register, vlenb = 16
 *   ELEN = 64   : maximum element width (SEW <= 64)
 *   DLEN = 64   : physical execute/load path width
 *
 * Every 128-bit vector register is handled as two 64-bit beats,
 * so an LMUL=1 op costs 2 beats and an LMUL=8 op costs 16 beats.
 * LMUL 1/8..8 are all supported (delivery is wide enough that the
 * narrower LMUL encodings only change vlmax and the register-group
 * addressing, not the datapath).
 **********************************************************/

`define RVV_VLEN        128
`define RVV_VLENB       16
`define RVV_ELEN        64
`define RVV_DLEN        64

/* VLMAX = VLEN/SEW * LMUL, max = 128 (e8, m8) */
`define RVV_VLMAX_MAX   128
`define RVV_VL_W        8       /* vl  holds 0..128                    */
`define RVV_VSTART_W    7       /* vstart holds 0..127 (< VLMAX)       */
`define RVV_LMUL_W      3
`define RVV_SEW_W       3

/* beats per architectural register (VLEN/DLEN) and per LMUL=8 group */
`define RVV_BEATS_PER_REG 2
`define RVV_BEATS_MAX     16

/* Physical vector register file.
 * LANES is the number of 64-bit integer lanes instantiated in parallel.
 * LANES=1 is the minimal P0 datapath (DLEN=64, two 64-bit banks per
 * register); LANES=2 is the future 2x-throughput variant (DLEN=128,
 * one 128-bit bank).  The VRF and lane interfaces are parameterized so
 * the width is a compile-time choice, not a rewrite.
 */
`define RVV_LANES        1
`define RVV_DATA_W       (`RVV_DLEN * `RVV_LANES)   /* 64 */
`define RVV_NBANK        (`RVV_VLEN / `RVV_DATA_W)  /* 2  */
`define RVV_VREG_NUM     32
`define RVV_VREG_W       5
`define RVV_BANK_SEL_W   2      /* supports up to 4 banks */

/* 64-bit integer lane operations (P1 baseline).
 * The lane is replicated LANES times; a future 2x build only changes
 * LANES/the VRF width, not the operation encoding. */
`define RVV_ALU_ADD    5'd0
`define RVV_ALU_SUB    5'd1
`define RVV_ALU_AND    5'd2
`define RVV_ALU_OR     5'd3
`define RVV_ALU_XOR    5'd4
`define RVV_ALU_SLL    5'd5
`define RVV_ALU_SRL    5'd6
`define RVV_ALU_SRA    5'd7
`define RVV_ALU_SLT    5'd8
`define RVV_ALU_SLTU   5'd9
`define RVV_ALU_MIN    5'd10
`define RVV_ALU_MAX    5'd11
`define RVV_ALU_MINU   5'd12
`define RVV_ALU_MAXU   5'd13
`define RVV_ALU_MERGE  5'd14
`define RVV_ALU_MV     5'd15
`define RVV_ALU_ROL    5'd16
`define RVV_ALU_ROR    5'd17
`define RVV_ALU_BSLL   5'd18
`define RVV_ALU_BSRL   5'd19
`define RVV_ALU_SLIDE1UP   5'd20
`define RVV_ALU_SLIDE1DOWN 5'd21
/* Reverse subtract: the scalar/immediate form subtracts the vector from the
 * scalar (vrsub.vx/vi vd, vs2, x[rs1] = x[rs1] - vs2), so the lane swaps its
 * adder operands.  Kept next to the slide ops rather than reusing SUB with a
 * swap flag, because the swap is a property of the operation, not of wiring. */
`define RVV_ALU_RSUB   5'd22

/* The rest of the mask-writing compares.  vmslt/vmsltu were the only two, so
 * vmseq, vmsne, vmsle, vmsleu and the greater-than pair had no encoding here
 * and trapped as unsupported.  They are separate opcodes rather than a
 * predicate field on one compare because the lane already has the two
 * primitives they are built from -- the adder's element sum (equality) and its
 * signed/unsigned less-than -- and which of the two a code uses is the whole
 * difference between them. */
`define RVV_ALU_SEQ    5'd23
`define RVV_ALU_SNE    5'd24
`define RVV_ALU_SLE    5'd25
`define RVV_ALU_SLEU   5'd26
`define RVV_ALU_SGT    5'd27
`define RVV_ALU_SGTU   5'd28

/* Fixed-point saturating add/sub (RVV 1.0 vsaddu/vsadd/vssubu/vssub).  They sit
 * above the MDU block because the ALU discipline had only five bits to spare;
 * the opcode is six bits wide everywhere now, as it is in the ISA table, so the
 * numbering no longer has to dodge the multiplier.  Each of the four clamps with
 * the adder's own element carry or overflow and raises vxsat. */
`define RVV_ALU_SADDU  6'd44
`define RVV_ALU_SADD   6'd45
`define RVV_ALU_SSUBU  6'd46
`define RVV_ALU_SSUB   6'd47

/* The rest of the fixed-point group.  All of them are the R1 rounding
 * machinery pointed at one more operation, not new arithmetic:
 *
 *   vssrl/vssra  the existing right shifts with the rounding increment on.
 *                The shifter already reports guard and sticky, so the only
 *                new piece is the saturation report -- the increment can
 *                carry out of the element and the architecture wraps there
 *                and sets vxsat rather than clamping (measured on spike).
 *   vaaddu/vaadd/vasubu/vasub
 *                (a +/- b) >> 1.  The exact sum needs SEW+1 bits, and the
 *                adder's carry already has that bit; for the signed forms
 *                the sign of the exact result comes from the same test the
 *                compares use.  Rounding is the guard bit alone.
 *
 * vsmul, vnclip and vnclipu are deliberately not here yet: vsmul needs the
 * product halves from the shared MDU, and the clip pair narrows, which is the
 * P2 gearbox rather than a lane operation.
 */
`define RVV_ALU_SSRL   6'd48
`define RVV_ALU_SSRA   6'd49
`define RVV_ALU_VAADDU 6'd50
`define RVV_ALU_VAADD  6'd51
`define RVV_ALU_VASUBU 6'd52
`define RVV_ALU_VASUB  6'd53

/* Integer MDU uops; low four bits match aq_rvv_int_mdu operations. */
`define RVV_MDU_MUL     6'd32
`define RVV_MDU_MULHU   6'd33
`define RVV_MDU_MULH    6'd34
`define RVV_MDU_MULHSU  6'd35
`define RVV_MDU_MAC     6'd36
`define RVV_MDU_NMSAC   6'd37
`define RVV_MDU_MADD    6'd38
`define RVV_MDU_NMSUB   6'd39
`define RVV_MDU_DIVU    6'd40
`define RVV_MDU_DIV     6'd41
`define RVV_MDU_REMU    6'd42
`define RVV_MDU_REM     6'd43

/* vtype CSR layout (RVV 1.0), bit positions inside the 64-bit CSR */
`define RVV_VTYPE_VILL_BIT  63
`define RVV_VTYPE_VMA_BIT   7
`define RVV_VTYPE_VTA_BIT   6
`define RVV_VTYPE_VSEW_LSB  3
`define RVV_VTYPE_VLMUL_LSB 0

`endif
