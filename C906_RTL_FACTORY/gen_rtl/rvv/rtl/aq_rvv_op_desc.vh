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
//     [10:8]  emul      per-operand EMUL override (0 = instruction LMUL;
//                       reserved for A1 mixed-EEW gearbox)
//     [13:11] eew       per-operand EEW override (0 = instruction SEW;
//                       reserved for A1)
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
// The reserved emul/eew fields are zero in A0 engine requests; the
// descriptor round-trip bench carries non-zero values through the collector
// to lock the contract before A1 starts filling them from the decoder.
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
