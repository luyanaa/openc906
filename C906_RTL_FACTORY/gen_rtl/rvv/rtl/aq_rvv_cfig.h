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

/* vtype CSR layout (RVV 1.0), bit positions inside the 64-bit CSR */
`define RVV_VTYPE_VILL_BIT  63
`define RVV_VTYPE_VMA_BIT   7
`define RVV_VTYPE_VTA_BIT   6
`define RVV_VTYPE_VSEW_LSB  3
`define RVV_VTYPE_VLMUL_LSB 0

`endif
