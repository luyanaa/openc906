//======================================================================
// aq_rvv_op_desc.vh -- Unified Math operand / writeback record layouts
//
// A0 (2e8): every collector request, queued beat and writeback carries the
// same named per-operand descriptor instead of loose reg/beat/fp/use bits.
// The layout is shared by aq_rvv_op_collector and aq_rvv_math_engine:
//
//   PER-OPERAND DESCRIPTOR (RVV_OP_W bits):
//     [4:0]   reg       architectural register id (VRF/FPR index)
//     [5]     is_fp     0 = VRF, 1 = FPR (shared Math RF rows)
//     [7:6]   beat      64-bit beat within the register
//     [10:8]  emul      EMUL in ISA vlmul encoding:
//                         000=m1 001=m2 010=m4 011=m8
//                         101=mf8 110=mf4 111=mf2 (100 reserved)
//                       The decoder fills this per operand from the
//                       instruction family; it is a signed log2 EMUL.
//     [13:11] eew       EEW in ISA width encoding:
//                         000=8b 001=16b 010=32b 011=64b (bit 2 reserved 0)
//                       EEW/EMUL are absolute operand widths, not overrides:
//                       a destination may be 2*SEW while its sources are SEW.
//     [14]    use       operation consumes this operand; a clear operand is
//                       complete on entry with zero data and costs no RF read
//
//   REQUEST RECORD:
//     req_tag[TAG_W-1:0] + req_desc_a/b/c + req_scalar_en + req_scalar[63:0]
//
//   COLLECTED RESULT RECORD:
//     op_tag + op_desc_a/b/c + op_a/b/c[63:0] + op_scalar_en + op_scalar[63:0]
//
//   TAGGED WRITEBACK RECORD:
//     wb_valid + wb_tag[TAG_W-1:0] + wb_desc[RVV_OP_W-1:0] + wb_data[63:0]
//
// The writeback record reuses the per-operand layout for the destination;
// its use bit is forced to 1 (the write enable), and its eew/emul describe
// the destination value width/group for A1/A3.  Forwarding matches the
// physical RF coordinates (is_fp/reg/beat), ignores eew/emul metadata, and
// ignores a writeback carrying the same tag as the consuming request: that
// is the consumer's own result (e.g. vd==vs2 overlap), which must not feed
// back onto its source operands.
//
// A0 carried zero eew/emul in engine requests; A1 fills them from the decoder
// per role (destination, vs2, vs1).  e8/m1 encodes as eew=0/emul=0, so the A0
// writeback expectation for an e8/m1 beat is unchanged.  The descriptor
// round-trip bench also carries non-zero values through the collector to keep
// the encoding contract locked.
//======================================================================
`ifndef RVV_OP_DESC_VH
`define RVV_OP_DESC_VH
`define RVV_OP_W          15
`define RVV_OP_REG_LSB    0
`define RVV_OP_FP_BIT     5
`define RVV_OP_BEAT_LSB   6
`define RVV_OP_EMUL_LSB   8
`define RVV_OP_EEW_LSB    11
`define RVV_OP_USE_BIT    14
`define RVV_OP_DESC(use,fp,reg,beat,eew,emul) \
    {use, eew, emul, beat, fp, reg}
`define RVV_WB_DESC(fp,reg,beat,eew,emul) \
    `RVV_OP_DESC(1'b1, fp, reg, beat, eew, emul)
`endif
