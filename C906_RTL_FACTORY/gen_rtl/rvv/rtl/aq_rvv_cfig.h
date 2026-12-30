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
 * the ISA table/engine opcode is seven bits wide now (RVV_OP_CFG_W), so the
 * numbering no longer has to dodge the multiplier.  These legacy macro
 * declarations keep their original 5/6-bit widths; the generator pads them to
 * seven bits in the decode table and the RTL widens them at the compare.  Each
 * of the four clamps with the adder's own element carry or overflow and raises
 * vxsat. */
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
 * A3 adds the mixed-width operations.  The uop field has grown to eight bits
 * (RVV_OP_CFG_W): codes 0..53 keep their original numeric values, A3/A5 and
 * the Beat-Engine batch occupy 54..124, and 128.. are the wider cross-element
 * operations.  All legacy macros below retain their original declared widths;
 * gen_rvv_isa.py pads them to RVV_OP_CFG_W.  vsmul is a single-width result
 * formed from the shared MDU product halves; vnclip/vnclipu narrow in the
 * same stream as vnsrl/vnsra.
 */
`define RVV_OP_CFG_W  8

/* Widening add/subtract, 2*SEW = SEW +/- SEW (.vv/.vx). */
`define RVV_ALU_WADDU   7'd64
`define RVV_ALU_WADD    7'd65
`define RVV_ALU_WSUBU   7'd66
`define RVV_ALU_WSUB    7'd67

/* Widening add/subtract, 2*SEW = 2*SEW +/- SEW (.wv/.wx). */
`define RVV_ALU_WADDUW  7'd68
`define RVV_ALU_WADDW   7'd69
`define RVV_ALU_WSUBUW  7'd70
`define RVV_ALU_WSUBW   7'd71

/* Fractional multiply, widening shift and extension. */
`define RVV_ALU_VSMUL   7'd72
`define RVV_ALU_VWSLL   7'd73
`define RVV_ALU_VZEXT   7'd74
`define RVV_ALU_VSEXT   7'd75

/* Narrowing shifts and fixed-point clips. */
`define RVV_ALU_VNSRL   7'd76
`define RVV_ALU_VNSRA   7'd77
`define RVV_ALU_VNCLIPU 7'd78
`define RVV_ALU_VNCLIP  7'd79

/* Widening integer multiply / multiply-add.  The low four bits on the MDU
 * request side select one of the raw widening product sign combinations. */
`define RVV_MDU_WMULU   7'd80
`define RVV_MDU_WMUL    7'd81
`define RVV_MDU_WMULSU  7'd82
`define RVV_MDU_WMACCU  7'd83
`define RVV_MDU_WMACC   7'd84
`define RVV_MDU_WMACCUS 7'd85
`define RVV_MDU_WMACCSU 7'd86

// Vector FP FMUL/FMA family (A5).  7-bit uops; attributes decoded in the
// engine: acc = *acc destructive form (else *add), neg = funct6[0],
// sub = funct6[1], wide = widening variant.
`define RVV_FPU_MUL     7'd90
`define RVV_FPU_MADD    7'd91
`define RVV_FPU_NMADD   7'd92
`define RVV_FPU_MSUB    7'd93
`define RVV_FPU_NMSUB   7'd94
`define RVV_FPU_MACC    7'd95
`define RVV_FPU_NMACC   7'd96
`define RVV_FPU_MSAC    7'd97
`define RVV_FPU_NMSAC   7'd98
`define RVV_FPU_WMUL    7'd99
`define RVV_FPU_WMACC   7'd100
`define RVV_FPU_WNMACC  7'd101
`define RVV_FPU_WMSAC   7'd102
`define RVV_FPU_WNMSAC  7'd103

// Vector FP scalar move / merge (OPFVF funct6 0x17): vfmv.v.f is the vm=1
// vs2=0 move encoding (broadcast fs1 to active elements), vfmerge.vfm the
// vm=0 masked merge (v0 bit selects fs1 else vs2).  They reuse the engine's
// move/merge paths; the scalar broadcast applies the SEW-width NaN-box check.
`define RVV_FPU_VFMV    7'd112
`define RVV_FPU_VFMERGE 7'd113

// Beat-engine expansion (2e23): 7-bit uops in the free 54..63 and 114..125
// holes.  Carry-in instructions use the segmented adder's per-element seed;
// the mask-destination forms report the adder carry/borrow through cmp_mask.
// Whole-register copies keep their four legal register counts as distinct
// uops so the decode table's selector guard captures the assembler encoding.
`define RVV_ALU_ANDN    7'd54
`define RVV_ALU_VADC    7'd55
`define RVV_ALU_VSBC    7'd56
`define RVV_ALU_VMADC   7'd57
`define RVV_ALU_VMSBC   7'd58
`define RVV_ALU_VBREV8  7'd59
`define RVV_ALU_VREV8   7'd60
`define RVV_ALU_VBREV   7'd61
`define RVV_ALU_VCLZ    7'd62
`define RVV_ALU_VCTZ    7'd63
`define RVV_ALU_VCPOPV  7'd114
`define RVV_ALU_VMV1R   7'd115
`define RVV_ALU_VMV2R   7'd116
`define RVV_ALU_VMV4R   7'd117
`define RVV_ALU_VMV8R   7'd118
`define RVV_ALU_VMVXS   7'd119
`define RVV_ALU_VMVSX   7'd120
`define RVV_FPU_VFMVFS  7'd121
`define RVV_FPU_VFMVSF  7'd122
`define RVV_ALU_VCPOPM  7'd123
`define RVV_ALU_VFIRSTM 7'd124

// Vector FP ADD/SUB (2e26): the three 7-bit holes after VFIRSTM.  These reuse
// the existing unified FP FMA top by feeding a exact product with 1.0; they
// do not issue a multiplier-kernel request.  vfrsub.vf reverses the operands.
`define RVV_FPU_ADD     7'd125
`define RVV_FPU_SUB     7'd126
`define RVV_FPU_RSUB    7'd127

// Integer mask-logical group (vmand/vmnand/vmandn/vmxor/vmor/vmnor/vmorn/
// vmxnor .mm).  These operate bitwise on full 64-bit beats independently of
// SEW/LMUL, so they are separate lane ops rather than element-wise ALU codes.
`define RVV_ALU_VMAND   7'd104
`define RVV_ALU_VMNAND  7'd105
`define RVV_ALU_VMANDN  7'd106
`define RVV_ALU_VMXOR   7'd107
`define RVV_ALU_VMOR    7'd108
`define RVV_ALU_VMNOR   7'd109
`define RVV_ALU_VMORN   7'd110
`define RVV_ALU_VMXNOR  7'd111

`define RVV_ALU_SSRL   6'd48
`define RVV_ALU_SSRA   6'd49
`define RVV_ALU_VAADDU 6'd50
`define RVV_ALU_VAADD  6'd51
`define RVV_ALU_VASUBU 6'd52
`define RVV_ALU_VASUB  6'd53

// Cross-element mechanics (2e24).  The 7-bit range above is full; these
// 8-bit uops use the high page (bit 7 set) for the Element Walker and the
// Stateful Engine.  The Element Walker covers gather/slide/compress through
// multi-cycle indexed VRF reads; the FP slide1 variants sit in the FPU group
// so the vector-FP enable gate and fflags sideband cover them too.
`define RVV_ALU_VRGATHER      8'd128
`define RVV_ALU_VSLIDEUP      8'd129
`define RVV_ALU_VSLIDEDOWN    8'd130
`define RVV_ALU_VSLIDE1UP     8'd131
`define RVV_ALU_VSLIDE1DOWN   8'd132
`define RVV_FPU_VFSLIDE1UP    8'd133
`define RVV_FPU_VFSLIDE1DOWN  8'd134
`define RVV_ALU_VCOMPRESS     8'd135
`define RVV_ALU_VREDSUM       8'd136
`define RVV_ALU_VREDAND       8'd137
`define RVV_ALU_VREDOR        8'd138
`define RVV_ALU_VREDXOR       8'd139
`define RVV_ALU_VREDMINU      8'd140
`define RVV_ALU_VREDMIN       8'd141
`define RVV_ALU_VREDMAXU      8'd142
`define RVV_ALU_VREDMAX       8'd143
`define RVV_ALU_VWREDSUMU     8'd144
`define RVV_ALU_VWREDSUM      8'd145
`define RVV_ALU_VMSBF         8'd146
`define RVV_ALU_VMSIF         8'd147
`define RVV_ALU_VMSOF         8'd148
`define RVV_ALU_VIOTA         8'd149
`define RVV_ALU_VID           8'd150

// Vector FP reductions (stateful engine) and scalar/element FP operations
// (math engine).  The FP reduction codes sit immediately after VID so the
// stateful range stays contiguous; the element ops follow.  All use the
// high 8-bit uop page.
`define RVV_FPU_REDUSUM       8'd151
`define RVV_FPU_REDOSUM       8'd152
`define RVV_FPU_REDMAX        8'd153
`define RVV_FPU_REDMIN        8'd154
`define RVV_FPU_WREDUSUM      8'd155
`define RVV_FPU_WREDOSUM      8'd156
`define RVV_FPU_MIN           8'd157
`define RVV_FPU_MAX           8'd158
`define RVV_FPU_FEQ           8'd159
`define RVV_FPU_FNE           8'd160
`define RVV_FPU_FLT           8'd161
`define RVV_FPU_FLE           8'd162
`define RVV_FPU_FGT           8'd163
`define RVV_FPU_FGE           8'd164
`define RVV_FPU_DIV           8'd165
`define RVV_FPU_RDIV          8'd166
`define RVV_FPU_SQRT          8'd167
`define RVV_FPU_REC7          8'd168
`define RVV_FPU_RSQRT7        8'd169
`define RVV_FPU_CLASS         8'd170

// Vector FP sign-injection (2e28) and conversion instructions.
`define RVV_FPU_SGNJ          8'd171
`define RVV_FPU_SGNJN         8'd172
`define RVV_FPU_SGNJX         8'd173
`define RVV_FPU_VFCVTXUFV     8'd174
`define RVV_FPU_VFCVTXFV      8'd175
`define RVV_FPU_VFCVTFXUV     8'd176
`define RVV_FPU_VFCVTFXV      8'd177
`define RVV_FPU_VFCVTRTZXUFV 8'd178
`define RVV_FPU_VFCVTRTZXFV  8'd179
`define RVV_FPU_VFWCVTXUFV    8'd180
`define RVV_FPU_VFWCVTXFV     8'd181
`define RVV_FPU_VFWCVTFXUV    8'd182
`define RVV_FPU_VFWCVTFXV     8'd183
`define RVV_FPU_VFWCVTFFV     8'd184
`define RVV_FPU_VFWCVTRTZXUFV 8'd185
`define RVV_FPU_VFWCVTRTZXFV 8'd186
`define RVV_FPU_VFNCVTXUFW    8'd187
`define RVV_FPU_VFNCVTXFW     8'd188
`define RVV_FPU_VFNCVTFXUW    8'd189
`define RVV_FPU_VFNCVTFXW     8'd190
`define RVV_FPU_VFNCVTFFW     8'd191
`define RVV_FPU_VFNCVTRODFFW 8'd192
`define RVV_FPU_VFNCVTRTZXUFW 8'd193
`define RVV_FPU_VFNCVTRTZXFW 8'd194

// Widening FP add/subtract (2e30): vfwadd/vfwsub .vv/.vf and .wv/.wf.
// Reuse the existing FMA/FP-add datapath with wide destination operands.
`define RVV_FPU_VFWADD         8'd195
`define RVV_FPU_VFWSUB         8'd196
`define RVV_FPU_VFWADDW        8'd197
`define RVV_FPU_VFWSUBW        8'd198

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
