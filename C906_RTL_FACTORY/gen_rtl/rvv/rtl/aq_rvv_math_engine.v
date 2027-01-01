//======================================================================
// aq_rvv_math_engine.v -- P2g integer math-engine slice (2-beat queue)
//
// P2g-2b adds a two-entry beat descriptor queue.  The beat sequencer is
// acknowledged when a descriptor is queued, not when its writeback
// completes, so the next beat can be collected while the previous beat is
// executing/writing back.  Normal ALU beats prefetch up to two entries.
// Compare-mask beats serialize through one entry because they read-modify-
// write the same mask word.
//
// The integration still owns one instruction at a time; dispatch/IDU,
// precise traps, FP/LSU and the resource reservation table are separate.
//
// A3 (2e11) integrates the mixed-width stream: A3 uops (7-bit codes 64..86)
// serialize through one beat entry, format narrow operands through
// aq_rvv_beat_conv WIDEN (up to vf8 phases), narrow wide sources through
// lane steps + aq_rvv_beat_conv NARROW, run vsmul from two integer MDU
// product responses, and use the shared product kernel's widening raw modes
// for vwmul/vwmacc.  Legacy same-width ops keep the 2-entry prefetch path.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif
`ifndef RVV_OP_DESC_VH
`include "aq_rvv_op_desc.vh"
`endif
module aq_rvv_math_engine #(
    parameter VLEN   = 128,
    parameter NBEATS = VLEN / 64,
    parameter ROW_W  = 6,
    parameter TAG_W  = 8,
    parameter EXTERNAL_MDU = 0
)(
    input                rvv_clk,
    input                cpurst_b,
    input                flush,
    input                start,
    input      [7:0]     op,
    input      [2:0]     sew,
    input      [7:0]     vl,
    input      [6:0]     vstart,
    input      [2:0]     vlmul,
    input      [1:0]     vxrm,
    input      [2:0]     frm,
    input                vm,
    input      [4:0]     vd,
    input      [4:0]     vs2,
    input      [4:0]     vs1,
    // per-operand absolute EEW/EMUL metadata (ISA width / vlmul encodings)
    input      [2:0]     vd_eew,
    input      [2:0]     vd_emul,
    input      [2:0]     vs2_eew,
    input      [2:0]     vs2_emul,
    input      [2:0]     vs1_eew,
    input      [2:0]     vs1_emul,
    input                scalar_en,
    input      [63:0]    scalar,
    output               mdu_req_valid,
    input                mdu_req_ready,
    output     [3:0]     mdu_req_op,
    output     [2:0]     mdu_req_sew,
    output     [63:0]    mdu_req_a,
    output     [63:0]    mdu_req_b,
    output     [63:0]    mdu_req_c,
    input                mdu_resp_valid,
    output               mdu_resp_ready,
    input      [63:0]    mdu_resp_data,
    // vector FP raw significand product client (kernel c2)
    output               vf_req_valid,
    input                vf_req_ready,
    output     [2:0]     vf_req_mode,
    output     [63:0]    vf_req_a,
    output     [63:0]    vf_req_b,
    input                vf_resp_valid,
    output               vf_resp_ready,
    input      [127:0]   vf_resp_prod,
    // A6 unified RF vector port (storage lives at core level)
    output     [3:0]     rf_rd_en,
    output     [4*ROW_W-1:0] rf_rd_row,
    input      [255:0]   rf_rd_data,
    output     [3:0]     rf_we,
    output     [4*ROW_W-1:0] rf_wr_row,
    output     [255:0]   rf_wr_data,
    output               start_ready,
    output               busy,
    output               done,
    // any element of this instruction saturated; sticky at the architectural
    // level, so it is reported once, with done, and never per beat
    output               vxsat_set,
    // Vector-FP fflags: sticky OR of all per-element flags over the whole
    // instruction, valid once at completion alongside done (aligned like
    // vxsat_set).  Flushed instructions contribute nothing.
    output               fflags_set,
    output     [4:0]     fflags_data,
    output               exc,
    output     [1:0]     exc_code,
    // tagged unified writeback record (also forwarded into the collector)
    output               wb_valid,
    output     [TAG_W-1:0] wb_tag,
    output     [`RVV_OP_W-1:0] wb_desc,
    output     [63:0]    wb_data,
    // Scalar-destination vector moves (vmv.x.s/vfmv.f.s) produce a value
    // for the integer/FP scalar file instead of a VRF write.  Valid stays
    // set from the pop that produces the value until the next instruction
    // starts, so the dispatch shell and core can hold / arbitrate it.
    output               scalar_wb_vld,
    output               scalar_wb_fp,
    output     [4:0]     scalar_wb_reg,
    output     [63:0]    scalar_wb_data,
    // external RF load/inspect (temporary P4 VLSU stand-in)
    input      [3:0]     ext_we,
    input      [4*ROW_W-1:0] ext_wr_row,
    input      [255:0]   ext_wr_data,
    input      [3:0]     ext_rd_en,
    input      [4*ROW_W-1:0] ext_rd_row,
    output     [255:0]   ext_rd_data,
    // external v0 shadow load
    input                ext_v0_we,
    input      [1:0]     ext_v0_beat,
    input      [63:0]    ext_v0_data
);
    localparam [6:0] OP_ALU_ADD         = {2'b0, `RVV_ALU_ADD};
    localparam [6:0] OP_ALU_MERGE       = {2'b0, `RVV_ALU_MERGE};
    localparam [6:0] OP_ALU_MV          = {2'b0, `RVV_ALU_MV};
    localparam [6:0] OP_ALU_BSRL        = {2'b0, `RVV_ALU_BSRL};
    localparam [6:0] OP_ALU_RSUB        = {2'b0, `RVV_ALU_RSUB};
    localparam [6:0] OP_ALU_SADDU       = {1'b0, `RVV_ALU_SADDU};
    localparam [6:0] OP_ALU_SEQ         = {2'b0, `RVV_ALU_SEQ};
    localparam [6:0] OP_ALU_SGTU        = {2'b0, `RVV_ALU_SGTU};
    localparam [6:0] OP_ALU_SLT         = {2'b0, `RVV_ALU_SLT};
    localparam [6:0] OP_ALU_SLTU        = {2'b0, `RVV_ALU_SLTU};
    localparam [6:0] OP_ALU_SSRL        = {1'b0, `RVV_ALU_SSRL};
    localparam [6:0] OP_ALU_SSUB        = {1'b0, `RVV_ALU_SSUB};
    localparam [6:0] OP_ALU_VASUB       = {1'b0, `RVV_ALU_VASUB};
    localparam [6:0] OP_ALU_VNCLIP      = `RVV_ALU_VNCLIP;
    localparam [6:0] OP_ALU_VNSRL       = `RVV_ALU_VNSRL;
    localparam [6:0] OP_ALU_VSEXT       = `RVV_ALU_VSEXT;
    localparam [6:0] OP_ALU_VSMUL       = `RVV_ALU_VSMUL;
    localparam [6:0] OP_ALU_VWSLL       = `RVV_ALU_VWSLL;
    localparam [6:0] OP_ALU_VZEXT       = `RVV_ALU_VZEXT;
    localparam [6:0] OP_ALU_WADD        = `RVV_ALU_WADD;
    localparam [6:0] OP_ALU_WADDU       = `RVV_ALU_WADDU;
    localparam [6:0] OP_ALU_WADDW       = `RVV_ALU_WADDW;
    localparam [6:0] OP_ALU_WSUB        = `RVV_ALU_WSUB;
    localparam [6:0] OP_ALU_WSUBW       = `RVV_ALU_WSUBW;
    localparam [6:0] OP_MDU_MUL         = {1'b0, `RVV_MDU_MUL};
    localparam [6:0] OP_MDU_REM         = {1'b0, `RVV_MDU_REM};
    localparam [6:0] OP_MDU_WMACC       = `RVV_MDU_WMACC;
    localparam [6:0] OP_MDU_WMACCSU     = `RVV_MDU_WMACCSU;
    localparam [6:0] OP_MDU_WMACCU      = `RVV_MDU_WMACCU;
    localparam [6:0] OP_MDU_WMACCUS     = `RVV_MDU_WMACCUS;
    localparam [6:0] OP_MDU_WMUL        = `RVV_MDU_WMUL;
    localparam [6:0] OP_MDU_WMULSU      = `RVV_MDU_WMULSU;
    localparam [6:0] OP_MDU_WMULU       = `RVV_MDU_WMULU;
    localparam [6:0] OP_ALU_VADC        = `RVV_ALU_VADC;
    localparam [6:0] OP_ALU_VSBC        = `RVV_ALU_VSBC;
    localparam [6:0] OP_ALU_VMADC       = `RVV_ALU_VMADC;
    localparam [6:0] OP_ALU_VMSBC       = `RVV_ALU_VMSBC;
    localparam [6:0] OP_ALU_VMV1R       = `RVV_ALU_VMV1R;
    localparam [6:0] OP_ALU_VMV2R       = `RVV_ALU_VMV2R;
    localparam [6:0] OP_ALU_VMV4R       = `RVV_ALU_VMV4R;
    localparam [6:0] OP_ALU_VMV8R       = `RVV_ALU_VMV8R;
    localparam [6:0] OP_ALU_VMVXS       = `RVV_ALU_VMVXS;
    localparam [6:0] OP_ALU_VMVSX       = `RVV_ALU_VMVSX;
    localparam [6:0] OP_FPU_VFMVFS      = `RVV_FPU_VFMVFS;
    localparam [6:0] OP_FPU_VFMVSF      = `RVV_FPU_VFMVSF;
    localparam [6:0] OP_FPU_ADD         = `RVV_FPU_ADD;
    localparam [6:0] OP_FPU_SUB         = `RVV_FPU_SUB;
    localparam [6:0] OP_FPU_RSUB        = `RVV_FPU_RSUB;
    localparam [6:0] OP_ALU_VCPOPM      = `RVV_ALU_VCPOPM;
    localparam [6:0] OP_ALU_VFIRSTM     = `RVV_ALU_VFIRSTM;

    localparam integer BEAT_W = (NBEATS > 1) ? $clog2(NBEATS) : 1;
    localparam DESC_W = `RVV_OP_W;
    // descriptor queue entry layout:
    //   {m64[63:0], beat_idx[7:0], mshift[5:0], body[7:0], active[7:0],
    //    v0[7:0], wdesc[DESC_W-1:0], desc_c[DESC_W-1:0],
    //    desc_b[DESC_W-1:0], desc_a[DESC_W-1:0], tag[TAG_W-1:0]}
    // active/body are the per-element 8-bit masks; v0 is the raw mask beat
    // for carry-in instructions, which use v0 as data rather than as a
    // predicate; m64 holds the whole 64-bit mask beat for the mask-logical
    // group, whose bit positions are independent of SEW.
    localparam integer Q_TAG_LSB     = 0;
    localparam integer Q_DESC_A_LSB  = TAG_W;
    localparam integer Q_DESC_B_LSB  = TAG_W + DESC_W;
    localparam integer Q_DESC_C_LSB  = TAG_W + 2*DESC_W;
    localparam integer Q_WDESC_LSB   = TAG_W + 3*DESC_W;
    localparam integer Q_V0_LSB      = TAG_W + 4*DESC_W;
    localparam integer Q_ACTIVE_LSB  = TAG_W + 4*DESC_W + 8;
    localparam integer Q_BODY_LSB    = TAG_W + 4*DESC_W + 16;
    localparam integer Q_MSHIFT_LSB  = TAG_W + 4*DESC_W + 24;
    localparam integer Q_BEAT_LSB    = TAG_W + 4*DESC_W + 30;
    localparam integer Q_M64_LSB     = TAG_W + 4*DESC_W + 38;
    localparam integer QW            = TAG_W + 4*DESC_W + 102;

    reg        state;
    reg  [1:0] q_count;
    reg  [QW-1:0] q0, q1;
    reg        q0_issued, q1_issued;
    reg        all_issued, done_r;
    reg        exc_r; reg [1:0] exc_code_r;
    reg  [7:0] op8_r;
    // High-page uops (>=128) have low seven bits that collide with old
    // 7-bit opcodes.  Map them to the unused code 31 for the legacy 7-bit
    // classifiers so no old range can alias a high-page operation.
    wire [6:0] op_r = op8_r[7] ? 7'd31 : op8_r[6:0];
    // Legacy 7-bit decode must not see high-page (bit 7) uops: their low
    // seven bits can collide with legacy start_* classes (e.g. conversion
    // 184 aliases VSBC 56 and would enable carry mode, ignoring v0).
    wire [6:0] op7_in = op[7] ? 7'd0 : op[6:0];
    // Equality form avoids a constant-range lint warning: all three 7-bit
    // codes are in the top three slots of the 7-bit space (125..127).
    wire       op_is_fpadd_in = (op7_in == OP_FPU_ADD) ||
                                (op7_in == OP_FPU_SUB) ||
                                (op7_in == OP_FPU_RSUB);
    wire       op_is_fpred_in = (op >= `RVV_FPU_REDUSUM) && (op <= `RVV_FPU_WREDOSUM);
    wire       op_is_newfp_in = (op >= `RVV_FPU_MIN) && (op <= `RVV_FPU_VFWSUBW);
    wire       is_walker_r = (op8_r >= `RVV_ALU_VRGATHER) &&
                             (op8_r <= `RVV_ALU_VCOMPRESS);
    wire       is_stateful_r = (op8_r >= `RVV_ALU_VREDSUM) &&
                               (op8_r <= `RVV_FPU_WREDOSUM);
    wire       is_special_r = is_walker_r || is_stateful_r;
    reg  [2:0] sew_r;
    reg  [2:0] vd_eew_r, vd_emul_r;
    reg  [2:0] vs2_eew_r, vs2_emul_r;
    reg  [2:0] vs1_eew_r, vs1_emul_r;
    reg        is_cmp_r;
    reg        scalar_en_r;
    reg [63:0] scalar_r;
    reg        vm_r;
    reg [4:0]  vd_r;
    reg        scalar_wb_vld_r, scalar_wb_fp_r;
    reg [4:0]  scalar_wb_reg_r;
    reg [63:0] scalar_wb_data_r;
    reg [7:0]  maskcnt_r;
    reg        first_found_r;
    reg [6:0]  first_idx_r;
    reg        mdu_pending;
    reg  [1:0] vxrm_r;
    reg  [2:0]  frm_r;
    reg  [TAG_W-1:0] tag_r;
    // A3 mixed-width stream state
    reg         npref_done, pref_sent;
    reg  [63:0] narrow_b_r;
    reg  [3:0]  ca_cnt, cb_cnt;
    reg  [2:0]  ca_phase, cb_phase;
    localparam [2:0] NF_IDLE = 3'd0, NF_STEPB = 3'd1, NF_WAIT = 3'd2;
    reg  [2:0]  nf_state;
    reg         nsat_a_r, nsat_b_r;
    localparam [2:0] SM_IDLE = 3'd0, SM_LOW_WAIT = 3'd1, SM_HIGH_REQ = 3'd2,
                     SM_HIGH_WAIT = 3'd3, SM_DONE = 3'd4;
    reg  [2:0]  sm_state;
    reg  [63:0] sm_low_r, sm_high_r;
    // Operation classes.  The legacy MDU block and ALU codes are unchanged;
    // A3 adds ALU codes 64..79 and widening MDU codes 80..86.
    wire       is_old_mdu_r = (op_r >= OP_MDU_MUL) && (op_r <= OP_MDU_REM);
    wire       is_wmul_r    = (op_r >= OP_MDU_WMULU) && (op_r <= OP_MDU_WMULSU);
    wire       is_wmacc_r   = (op_r >= OP_MDU_WMACCU) && (op_r <= OP_MDU_WMACCSU);
    wire       is_wmdu_r    = is_wmul_r || is_wmacc_r;
    wire       is_mdu_1r_r  = is_old_mdu_r || is_wmdu_r;
    wire       is_vsmul_r   = (op_r == OP_ALU_VSMUL);
    wire       is_narrow_r  = (op_r >= OP_ALU_VNSRL) && (op_r <= OP_ALU_VNCLIP);
    wire       is_unary_r   = (op_r == OP_ALU_VZEXT) || (op_r == OP_ALU_VSEXT);
    wire       is_waddsub_r = (op_r >= OP_ALU_WADDU) && (op_r <= OP_ALU_WSUBW);
    wire       is_widen_alu_r = is_waddsub_r || (op_r == OP_ALU_VWSLL) || is_unary_r;
    wire       is_a3_r      = (op_r >= OP_ALU_WADDU) && (op_r <= OP_MDU_WMACCSU);
    // Integer mask-logical group (bitwise on whole mask words) and integer
    // merge / move (funct6 0x17, vm=0/1).
    wire       is_masklog_r = (op_r >= `RVV_ALU_VMAND) &&
                              (op_r <= `RVV_ALU_VMXNOR);
    // Same test on the incoming op, used only at the start edge: the beat
    // sequencer latches its mask-logical mode when it accepts start, which
    // is the same cycle the engine captures op_r.
    wire       start_masklog = (op7_in >= `RVV_ALU_VMAND) &&
                               (op7_in <= `RVV_ALU_VMXNOR);
    wire       is_fpmv_r    = (op_r == `RVV_FPU_VFMV);
    wire       is_fpmerge_r = (op_r == `RVV_FPU_VFMERGE);
    wire       is_merge_r   = (op_r == OP_ALU_MERGE) || is_fpmerge_r;
    // Vector-destination moves whose second source is not vs1 / vs2:
    // vmv.v.* and vfmv.v.f do not read vs2; vmv.s.x / vfmv.s.f take their
    // scalar from rs1 / fs1.
    wire       is_vmvsx_r   = (op_r == OP_ALU_VMVSX);
    wire       is_fpmvsf_r  = (op_r == OP_FPU_VFMVSF);
    wire       is_vmvxs_r   = (op_r == OP_ALU_VMVXS);
    wire       is_fpmvfs_r  = (op_r == OP_FPU_VFMVFS);
    wire       is_s2v_r     = is_vmvsx_r || is_fpmvsf_r;
    wire       is_v2s_r     = is_vmvxs_r || is_fpmvfs_r;
    wire       is_move_r    = (op_r == OP_ALU_MV) || is_fpmv_r ||
                              is_s2v_r;
    wire       is_vmvnr_r   = (op_r == OP_ALU_VMV1R) || (op_r == OP_ALU_VMV2R) ||
                              (op_r == OP_ALU_VMV4R) || (op_r == OP_ALU_VMV8R);
    wire       is_vcpopm_r  = (op_r == OP_ALU_VCPOPM);
    wire       is_vfirstm_r = (op_r == OP_ALU_VFIRSTM);
    wire       is_maskcnt_r = is_vcpopm_r || is_vfirstm_r;
    wire       is_scalar_dst_r = is_v2s_r || is_maskcnt_r;
    wire       is_vadc_r    = (op_r == OP_ALU_VADC);
    wire       is_vsbc_r    = (op_r == OP_ALU_VSBC);
    wire       is_vmadc_r   = (op_r == OP_ALU_VMADC);
    wire       is_vmsbc_r   = (op_r == OP_ALU_VMSBC);
    wire       is_carry_r   = is_vadc_r || is_vsbc_r || is_vmadc_r || is_vmsbc_r;
    wire       is_zvbb_unary_r = (op_r == `RVV_ALU_VBREV8) ||
                                 (op_r == `RVV_ALU_VREV8) ||
                                 (op_r == `RVV_ALU_VBREV) ||
                                 (op_r == `RVV_ALU_VCLZ) ||
                                 (op_r == `RVV_ALU_VCTZ) ||
                                 (op_r == `RVV_ALU_VCPOPV);
    // Incoming-op classification used only at the start edge, where the
    // beat sequencer latches its mode and metadata.
    wire       start_vmvxs  = (op7_in == OP_ALU_VMVXS) || (op7_in == OP_FPU_VFMVFS);
    wire       start_vmvsx  = (op7_in == OP_ALU_VMVSX) || (op7_in == OP_FPU_VFMVSF);
    wire       start_smv    = start_vmvxs || start_vmvsx;
    wire       start_vmvnr  = (op7_in == OP_ALU_VMV1R) || (op7_in == OP_ALU_VMV2R) ||
                              (op7_in == OP_ALU_VMV4R) || (op7_in == OP_ALU_VMV8R);
    wire [3:0] start_vmvnr_n = (op7_in == OP_ALU_VMV1R) ? 4'd1 :
                               (op7_in == OP_ALU_VMV2R) ? 4'd2 :
                               (op7_in == OP_ALU_VMV4R) ? 4'd4 : 4'd8;
    wire [2:0] start_vmvnr_e = (op7_in == OP_ALU_VMV1R) ? 3'd0 :
                               (op7_in == OP_ALU_VMV2R) ? 3'd1 :
                               (op7_in == OP_ALU_VMV4R) ? 3'd2 : 3'd3;
    wire       start_carry  = (op7_in == OP_ALU_VADC) || (op7_in == OP_ALU_VSBC) ||
                              (op7_in == OP_ALU_VMADC) || (op7_in == OP_ALU_VMSBC);
    wire       start_maskcnt = (op7_in == OP_ALU_VCPOPM) || (op7_in == OP_ALU_VFIRSTM);
    wire       start_walker  = (op >= `RVV_ALU_VRGATHER) &&
                               (op <= `RVV_ALU_VCOMPRESS);
    wire       start_compress = (op == `RVV_ALU_VCOMPRESS);
    wire       start_stateful = (op >= `RVV_ALU_VREDSUM) &&
                                (op <= `RVV_FPU_WREDOSUM);
    wire       start_reduce   = ((op >= `RVV_ALU_VREDSUM) &&
                                 (op <= `RVV_ALU_VWREDSUM)) ||
                                op_is_fpred_in;
    wire       start_maskunary = (op >= `RVV_ALU_VMSBF) &&
                                 (op <= `RVV_ALU_VMSOF);
    wire       start_maskmode = start_masklog || start_maskcnt || start_maskunary;
    // Vector FP FMUL/FMA family (A5).  The funct6 attributes are folded
    // into the uop: acc forms overwrite vd as the accumulator, add forms
    // multiply vd-old by vs1 and add vs2.  neg flips the product sign,
    // neg^sub flips the addend sign (qemu-verified scalar/vector rule).
    // The scalar move/merge uops share the lane move/merge path instead of
    // the FMA FSM, so is_fpu_r stays bounded to the multiply family.
    wire       is_fpaddsub_r = (op_r == OP_FPU_ADD) || (op_r == OP_FPU_SUB) ||
                               (op_r == OP_FPU_RSUB);
    // 2e30 widening FP add/sub: 8-bit high-page uops 195..198.
    wire       is_fpwadd_r   = (op8_r == `RVV_FPU_VFWADD) ||
                               (op8_r == `RVV_FPU_VFWADDW);
    wire       is_fpwsub_r   = (op8_r == `RVV_FPU_VFWSUB) ||
                               (op8_r == `RVV_FPU_VFWSUBW);
    wire       is_fpwaddsub_r = is_fpwadd_r || is_fpwsub_r;
    wire       is_fpwaddsub_w_r = (op8_r == `RVV_FPU_VFWADDW) ||
                                  (op8_r == `RVV_FPU_VFWSUBW);
    wire       is_fpwaddsub_narrow_r = is_fpwaddsub_r && !is_fpwaddsub_w_r;
    wire       is_fpaddsub_any_r = is_fpaddsub_r || is_fpwaddsub_r;
    wire       is_fp_fma_r   = ((op_r >= `RVV_FPU_MUL) && (op_r <= `RVV_FPU_WNMSAC)) ||
                               is_fpaddsub_r || is_fpwaddsub_r;
    // 2e27 high-page FP operations.  op_r is 7 bits, so the new 8-bit
    // uops must be classified from op8_r (or the raw incoming op).
    wire       is_fp_red_r   = (op8_r >= `RVV_FPU_REDUSUM) &&
                               (op8_r <= `RVV_FPU_WREDOSUM);
    wire       is_fp_minmax_r= (op8_r >= `RVV_FPU_MIN) &&
                               (op8_r <= `RVV_FPU_MAX);
    wire       is_fpcmp_r    = (op8_r >= `RVV_FPU_FEQ) &&
                               (op8_r <= `RVV_FPU_FGE);
    wire       is_fprec_r    = (op8_r == `RVV_FPU_REC7) ||
                               (op8_r == `RVV_FPU_RSQRT7);
    wire       is_fpclass_r  = (op8_r == `RVV_FPU_CLASS);
    wire       is_fpsgnj_r   = (op8_r >= `RVV_FPU_SGNJ) &&
                               (op8_r <= `RVV_FPU_SGNJX);
    wire       is_fpcvt_r    = (op8_r >= `RVV_FPU_VFCVTXUFV) &&
                               (op8_r <= `RVV_FPU_VFNCVTRTZXFW);
    wire       is_fpcvt_same_r   = (op8_r >= `RVV_FPU_VFCVTXUFV) &&
                                   (op8_r <= `RVV_FPU_VFCVTRTZXFV);
    wire       is_fpcvt_widen_r  = (op8_r >= `RVV_FPU_VFWCVTXUFV) &&
                                   (op8_r <= `RVV_FPU_VFWCVTRTZXFV);
    wire       is_fpcvt_narrow_r = (op8_r >= `RVV_FPU_VFNCVTXUFW) &&
                                   (op8_r <= `RVV_FPU_VFNCVTRTZXFW);
    wire       is_fpcomb_r   = is_fp_minmax_r || is_fpcmp_r ||
                               is_fprec_r || is_fpclass_r || is_fpsgnj_r;
    wire       is_fpdivsqrt_r= (op8_r >= `RVV_FPU_DIV) &&
                               (op8_r <= `RVV_FPU_SQRT);
    wire       is_newfp_r    = (op8_r >= `RVV_FPU_MIN) &&
                               (op8_r <= `RVV_FPU_VFWSUBW);
    wire       is_fpu_r     = is_fp_fma_r || is_newfp_r;
    wire       is_fpwide_r  = ((op_r >= `RVV_FPU_WMUL) && (op_r <= `RVV_FPU_WNMSAC)) ||
                              is_fpwaddsub_r;
    wire       fp_fused_r   = is_fp_fma_r && (op_r != `RVV_FPU_MUL) && (op_r != `RVV_FPU_WMUL);
    wire       fp_acc_r     = (op_r >= `RVV_FPU_MACC) && (op_r <= `RVV_FPU_NMSAC) ||
                              (op_r == `RVV_FPU_WMACC) || (op_r == `RVV_FPU_WNMACC) ||
                              (op_r == `RVV_FPU_WMSAC) || (op_r == `RVV_FPU_WNMSAC);
    // funct6[0] (odd uop numbering pairs MADD/NMADD etc.) -> product neg
    wire       fp_neg_r;
    wire       fp_sub_r;
    assign fp_neg_r = (op_r == `RVV_FPU_NMADD) || (op_r == `RVV_FPU_NMSUB) ||
                      (op_r == `RVV_FPU_NMACC) || (op_r == `RVV_FPU_NMSAC) ||
                      (op_r == `RVV_FPU_WNMACC) || (op_r == `RVV_FPU_WNMSAC);
    // funct6[1]: MSUB/NMSUB/MSAC/NMSAC subtract the product from the
    // addend — implemented as an additional addend sign flip.
    assign fp_sub_r = (op_r == `RVV_FPU_MSUB) || (op_r == `RVV_FPU_NMSUB) ||
                      (op_r == `RVV_FPU_MSAC) || (op_r == `RVV_FPU_NMSAC) ||
                      (op_r == `RVV_FPU_WMSAC) || (op_r == `RVV_FPU_WNMSAC);
    // ADD/SUB reuse the FMA core with product vs1/scalar * 1.0 and addend
    // vs2.  vfsub negates the product; vfrsub reverses the operands and
    // negates the addend.  FMA forms keep the existing product/addend flips.
    wire fp_neg_a = is_fpwaddsub_r ? is_fpwsub_r :
                    is_fpaddsub_r ? (op_r == OP_FPU_SUB) : fp_neg_r;
    wire fp_neg_c = is_fpwaddsub_r ? 1'b0 :
                    is_fpaddsub_r ? (op_r == OP_FPU_RSUB) : (fp_neg_r ^ fp_sub_r);
    wire       busy_i = (state == 1'b1) || bs_busy;

    // beat_ack is driven below (assign beat_ack = push) and consumed by
    // the beat sequencer instance above; declare it explicitly rather
    // than relying on an implicit wire.
    wire       beat_ack;

    // Executable ALU uops are RVV_ALU_ADD..RVV_ALU_BSRL; MDU uops are
    // RVV_MDU_MUL..RVV_MDU_REM.  RVV_ALU_SLIDE1UP/SLIDE1DOWN live inside the
    // rejected range on purpose: the lane can shift a neighbour in, but the
    // engine drives slide_src to zero and the element sequencer never
    // crosses a beat boundary, so slide1 must stay unsupported until it
    // does.
    // Executable range, stated positively so a new ALU code is supported the
    // moment it is added to the enumeration.  SLIDE1UP/DOWN stay out on
    // purpose: the lane can shift a neighbour in, but the engine drives
    // slide_src to zero and the element sequencer never crosses a beat
    // boundary, so slide1 must trap until it does.
    wire op_in_old_range = !op[7] &&
                       ((op7_in <= OP_ALU_BSRL) || (op7_in == OP_ALU_RSUB) ||
                       op_is_fpadd_in ||
                       (op7_in >= OP_ALU_SEQ && op7_in <= OP_ALU_SGTU) ||
                       (op7_in >= OP_ALU_SADDU && op7_in <= OP_ALU_SSUB) ||
                       (op7_in >= OP_ALU_SSRL && op7_in <= OP_ALU_VASUB) ||
                       (op7_in >= OP_MDU_MUL && op7_in <= OP_MDU_REM) ||
                       (op7_in >= OP_ALU_WADDU && op7_in <= OP_ALU_VNCLIP) ||
                       (op7_in >= OP_MDU_WMULU && op7_in <= OP_MDU_WMACCSU) ||
                       (op7_in >= `RVV_FPU_MUL && op7_in <= `RVV_FPU_WNMSAC) ||
                       (op7_in >= `RVV_FPU_VFMV && op7_in <= `RVV_FPU_VFMERGE) ||
                       (op7_in >= `RVV_ALU_VMAND && op7_in <= `RVV_ALU_VMXNOR) ||
                       (op7_in >= `RVV_ALU_ANDN && op7_in <= `RVV_ALU_VCTZ) ||
                       (op7_in >= `RVV_ALU_VCPOPV && op7_in <= `RVV_ALU_VFIRSTM));
    wire op_in_new_range = (op >= `RVV_ALU_VRGATHER) &&
                           (op <= `RVV_FPU_VFWSUBW);
    wire op_in_range = op_in_old_range || op_in_new_range;
    wire op_unsupported = !op_in_range;
    // every mask-destination compare (and the carry/borrow mask results)
    // writes only vd's LSBs, so each selects the mask write port instead of
    // the full-width one.
    wire is_cmp = (!op[7] &&
                  ((op7_in == OP_ALU_SLT) || (op7_in == OP_ALU_SLTU) ||
                   (op7_in >= OP_ALU_SEQ && op7_in <= OP_ALU_SGTU) ||
                   (op7_in == OP_ALU_VMADC) || (op7_in == OP_ALU_VMSBC))) ||
                  ((op >= `RVV_FPU_FEQ) && (op <= `RVV_FPU_FGE));

    // ---------------------------------------------------------------
    // beat sequencer and masks
    // ---------------------------------------------------------------
    wire        bs_start_ready, bs_busy, bs_done, bs_beat_vld;
    wire [7:0]  bs_beat_idx, bs_elem_base, bs_body, bs_v0, bs_active;
    wire [63:0] bs_body64, bs_active64;
    wire [4:0]  bs_vd_reg, bs_vs2_reg, bs_vs1_reg;
    wire [1:0]  bs_vd_bank, bs_vs2_bank, bs_vs1_bank;
    wire [1:0]  bs_vd_beat, bs_vs2_beat, bs_vs1_beat;
    wire [4:0]  bs_mask_dst_reg;
    wire [1:0]  bs_mask_dst_bank;
    wire [5:0]  bs_mask_dst_shift;
    wire [1:0]  bs_v0_rbank;
    wire        bs_last_beat;
    wire [63:0] v0_rdata;

    // P2v fixed-latency resource interlock.  Integer ALU operations use
    // the adder/shifter + writeback profile; the table gates start_ready.
    wire [3:0]  res_class = ((op7_in == 7'd5) || (op7_in == 7'd6) ||
                             (op7_in == 7'd7) || (op7_in == 7'd16) ||
                             (op7_in == 7'd17) || (op7_in == 7'd18) ||
                             (op7_in == 7'd19)) ? 4'd1 : 4'd0;
    wire [47:0] res_need;
    wire        res_issue_ok;
    wire        res_issue = start && (state == 1'b0) && !op_unsupported && bs_start_ready;
    wire        start_ok  = start && (state == 1'b0) && !op_unsupported && res_issue_ok;
    aq_rvv_res_profile #(.STAGES(6), .RES(8)) rprof(
        .op_class(res_class), .need(res_need));
    aq_rvv_res_table #(.STAGES(6), .RES(8)) rtab(
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
        .issue_valid(res_issue), .block(busy_i), .need(res_need),
        .issue_ok(res_issue_ok));

    // Effective beat geometry for the three special families:
    //  - whole-register copy: 16*nregs bytes, vl ignored.  vstart advances in
    //    SEW-sized elements (qemu-verified: byte offset = vstart << vsew);
    //    bytes below that offset stay undisturbed, and an offset at or past
    //    the group is a no-op.  EWE=e8 beats make every copied/kept byte
    //    explicit in the body mask.
    //  - scalar-to-vector move: one element in beat 0 when vl > vstart,
    //    otherwise the defined no-op (vl=0);
    //  - vector-to-scalar move: always reads element 0, ignoring vl/vstart.
    wire [9:0] vmv_start_bytes = {3'b0, vstart} << sew;
    wire [9:0] vmv_group_bytes = {2'b0, start_vmvnr_n, 4'b0000};
    wire       vmv_start_oob   = (vmv_start_bytes >= vmv_group_bytes);
    wire [7:0] bs_vl_in = start_vmvnr ? (vmv_start_oob ? 8'd0 : vmv_group_bytes[7:0]) :
                          start_vmvxs ? 8'd1 :
                          start_vmvsx ? ((vl > {1'b0, vstart}) ? 8'd1 : 8'd0) :
                          vl;
    wire [6:0] bs_vstart_in = start_vmvnr ? vmv_start_bytes[6:0] :
                              start_smv ? 7'd0 : vstart;
    wire       bs_vm_in = (start_vmvnr || start_smv) ? 1'b1 : vm;
    wire [2:0] bs_vd_eew_in = start_vmvnr ? 3'd0 : vd_eew;
    wire [2:0] bs_vd_emul_in = start_vmvnr ? start_vmvnr_e : vd_emul;
    wire [2:0] bs_vs2_eew_in = start_vmvnr ? 3'd0 : vs2_eew;
    wire [2:0] bs_vs2_emul_in = start_vmvnr ? start_vmvnr_e : vs2_emul;
    wire [2:0] bs_vs1_eew_in = start_vmvnr ? 3'd0 : vs1_eew;
    wire [2:0] bs_vs1_emul_in = start_vmvnr ? start_vmvnr_e : vs1_emul;
    // Reduction source walk uses the source SEW geometry; the reducer's
    // destination metadata stays in vd_eew_r/vd_emul_r for the final beat-0
    // writeback descriptor.
    wire [2:0] bs_iter_eew_in = start_reduce ? sew : bs_vd_eew_in;
    wire [2:0] bs_iter_emul_in = start_reduce ? 3'd0 : bs_vd_emul_in;

    aq_rvv_beat_seq #(.VLEN(VLEN), .DLEN(64), .VREG_W(5), .BANK_SEL_W(2)) bs(
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
        .start(start_ok && !start_compress), .beat_ack(beat_ack),
        .vl(bs_vl_in), .vstart(bs_vstart_in), .vsew(sew), .vlmul(vlmul),
        .vm(bs_vm_in),
        .vd(vd), .vs2(vs2), .vs1(vs1),
        .vd_eew(bs_iter_eew_in), .vd_emul(bs_iter_emul_in),
        .vs2_eew(bs_vs2_eew_in), .vs2_emul(bs_vs2_emul_in),
        .vs1_eew(bs_vs1_eew_in), .vs1_emul(bs_vs1_emul_in),
        .mask_mode(start_maskmode), .carry_mode(start_carry),
        .mask_data_mode(start_maskcnt || start_maskunary),
        .v0_rdata(v0_rdata), .v0_rbank(bs_v0_rbank),
        .start_ready(bs_start_ready), .busy(bs_busy), .done(bs_done),
        .beat_vld(bs_beat_vld), .beat_idx(bs_beat_idx), .elem_base(bs_elem_base),
        .body_mask(bs_body), .v0_mask(bs_v0), .active_mask(bs_active),
        .body_mask64(bs_body64), .active_mask64(bs_active64),
        .vd_reg(bs_vd_reg), .vs2_reg(bs_vs2_reg), .vs1_reg(bs_vs1_reg),
        .vd_bank(bs_vd_bank), .vs2_bank(bs_vs2_bank), .vs1_bank(bs_vs1_bank),
        .vd_beat(bs_vd_beat), .vs2_beat(bs_vs2_beat), .vs1_beat(bs_vs1_beat),
        .mask_dst_reg(bs_mask_dst_reg), .mask_dst_bank(bs_mask_dst_bank),
        .mask_dst_shift(bs_mask_dst_shift), .last_beat(bs_last_beat));

    // ---------------------------------------------------------------
    // v0 shadow
    // ---------------------------------------------------------------
    wire [63:0] v0_rd;
    wire        v0_we;
    wire [BEAT_W-1:0] v0_wr_beat;
    wire [63:0] v0_wr_data;
    aq_rvv_v0_shadow #(.NBEATS(NBEATS), .DW(64), .BEAT_W(BEAT_W)) v0sh(
        .rvv_clk(rvv_clk), .we(v0_we), .wr_beat(v0_wr_beat),
        .wr_data(v0_wr_data), .rd_beat(bs_v0_rbank[BEAT_W-1:0]), .rd_data(v0_rd));
    assign v0_rdata = v0_rd;

    // ---------------------------------------------------------------
    // Cross-element engines (2e24/2e25): the Element Walker issues multi-
    // cycle indexed VRF reads for gather/slide/compress; the Stateful Engine
    // carries cross-beat accumulator/prefix/first-hit state for reductions,
    // mask-prefix, iota and vid.  Both share the direct RF read port, the
    // shared writeback record and the catalog completion path.
    // ---------------------------------------------------------------
    wire        ew_rd_valid;
    wire [4:0]  ew_rd_reg;
    wire [1:0]  ew_rd_beat;
    wire        ew_wr_valid;
    wire [4:0]  ew_wr_reg;
    wire [1:0]  ew_wr_beat;
    wire [63:0] ew_wr_data;
    wire        ew_beat_ack;
    wire        ew_done;
    wire        st_rd_valid;
    wire [4:0]  st_rd_reg;
    wire [1:0]  st_rd_beat;
    wire        st_wr_valid;
    wire [4:0]  st_wr_reg;
    wire [1:0]  st_wr_beat;
    wire [63:0] st_wr_data;
    wire        st_beat_ack;
    wire        st_done;
    wire        st_fp_req_valid;
    wire [2:0]  st_fp_req_op;
    wire [2:0]  st_fp_req_eew;
    wire        st_fp_req_wide;
    wire [63:0] st_fp_req_a;
    wire [63:0] st_fp_req_b;
    wire [63:0] st_fp_req_result;
    wire [4:0]  st_fp_req_flags;
    wire [4:0]  st_fp_red_flags;
    wire        st_int_req_valid;
    wire [6:0]  st_int_req_op;
    wire [2:0]  st_int_req_sew;
    wire [63:0] st_int_req_a;
    wire [63:0] st_int_req_b;
    wire [63:0] alu_result;

    wire        sp_rd_valid = is_walker_r ? ew_rd_valid : st_rd_valid;
    wire [4:0]  sp_rd_reg   = is_walker_r ? ew_rd_reg   : st_rd_reg;
    wire [1:0]  sp_rd_beat  = is_walker_r ? ew_rd_beat  : st_rd_beat;
    wire        sp_wr_valid = is_walker_r ? ew_wr_valid : st_wr_valid;
    wire [4:0]  sp_wr_reg   = is_walker_r ? ew_wr_reg   : st_wr_reg;
    wire [1:0]  sp_wr_beat  = is_walker_r ? ew_wr_beat  : st_wr_beat;
    wire [63:0] sp_wr_data  = is_walker_r ? ew_wr_data  : st_wr_data;
    wire        sp_beat_ack = is_walker_r ? ew_beat_ack : st_beat_ack;
    wire        sp_done     = is_walker_r ? ew_done     : st_done;
    wire [63:0] sp_rd_data;

    aq_rvv_element_walker #(.VLEN(VLEN)) ew(
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
        .start(start_ok && start_walker),
        .op(op), .sew(sew), .vl(vl), .vstart(vstart), .vlmul(vlmul),
        .vd(vd), .vs2(vs2), .vs1(vs1),
        .vd_emul(vd_emul), .vs2_eew(vs2_eew), .vs2_emul(vs2_emul),
        .vs1_eew(vs1_eew), .vs1_emul(vs1_emul),
        .scalar_en(scalar_en), .scalar(scalar),
        .beat_vld(bs_beat_vld), .elem_base(bs_elem_base),
        .active_mask(bs_active), .bs_vd_reg(bs_vd_reg),
        .bs_vd_beat(bs_vd_beat), .last_beat(bs_last_beat),
        .beat_ack(ew_beat_ack),
        .rd_valid(ew_rd_valid), .rd_reg(ew_rd_reg), .rd_beat(ew_rd_beat),
        .rd_data(sp_rd_data),
        .wr_valid(ew_wr_valid), .wr_reg(ew_wr_reg), .wr_beat(ew_wr_beat),
        .wr_data(ew_wr_data), .done(ew_done));

    aq_rvv_stateful_engine #(.VLEN(VLEN)) ste(
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
        .start(start_ok && start_stateful),
        .op(op), .sew(sew), .vl(vl), .vstart(vstart),
        .vd(vd), .vs2(vs2), .vs1(vs1), .vd_eew(vd_eew),
        .beat_vld(bs_beat_vld), .elem_base(bs_elem_base),
        .active_mask(bs_active), .active_mask64(bs_active64),
        .bs_vd_reg(bs_vd_reg), .bs_vd_beat(bs_vd_beat),
        .bs_vs2_reg(bs_vs2_reg), .bs_vs2_beat(bs_vs2_beat),
        .last_beat(bs_last_beat), .beat_ack(st_beat_ack),
        .rd_valid(st_rd_valid), .rd_reg(st_rd_reg), .rd_beat(st_rd_beat),
        .rd_data(sp_rd_data),
        .wr_valid(st_wr_valid), .wr_reg(st_wr_reg), .wr_beat(st_wr_beat),
        .wr_data(st_wr_data), .done(st_done),
        .fp_req_valid(st_fp_req_valid), .fp_req_op(st_fp_req_op),
        .fp_req_eew(st_fp_req_eew), .fp_req_wide(st_fp_req_wide),
        .fp_req_a(st_fp_req_a), .fp_req_b(st_fp_req_b),
        .fp_req_result(st_fp_req_result), .fp_req_flags(st_fp_req_flags),
        .fp_red_flags(st_fp_red_flags),
        .int_req_valid(st_int_req_valid), .int_req_op(st_int_req_op),
        .int_req_sew(st_int_req_sew), .int_req_a(st_int_req_a),
        .int_req_b(st_int_req_b), .int_req_result(alu_result));

    wire [1:0] sp_rd_bank;
    wire [ROW_W-1:0] sp_rd_row;
    aq_rvv_math_rf_map #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W)) sp_rmap(
        .is_fp(1'b0), .reg_id(sp_rd_reg), .beat(sp_rd_beat),
        .bank(sp_rd_bank), .row(sp_rd_row));
    wire [3:0] sp_rd_en = sp_rd_valid ? (4'b0001 << sp_rd_bank) : 4'b0000;
    wire [4*ROW_W-1:0] sp_rd_rows =
        ({{(4*ROW_W-ROW_W){1'b0}}, sp_rd_row} << (sp_rd_bank*ROW_W));
    assign sp_rd_data = rf_rd_data[sp_rd_bank*64 +: 64];

    wire [1:0] sp_wr_bank;
    wire [ROW_W-1:0] sp_wr_row;
    aq_rvv_math_rf_map #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W)) sp_wmap(
        .is_fp(1'b0), .reg_id(sp_wr_reg), .beat(sp_wr_beat),
        .bank(sp_wr_bank), .row(sp_wr_row));
    wire [3:0] sp_wr_en = sp_wr_valid ? (4'b0001 << sp_wr_bank) : 4'b0000;
    wire [4*ROW_W-1:0] sp_wr_rows =
        ({{(4*ROW_W-ROW_W){1'b0}}, sp_wr_row} << (sp_wr_bank*ROW_W));
    wire [255:0] sp_wr_data_bus = ({192'b0, sp_wr_data} << (sp_wr_bank*64));

    // new descriptors from the current beat: per-operand EEW/EMUL and
    // operand-local beat positions come from the mixed-EEW beat sequencer
    wire        mac_needs_c = (is_old_mdu_r && (op_r[3:0] >= 4'd4) &&
                               (op_r[3:0] <= 4'd7)) || is_wmacc_r || is_fpu_r;
    // Mask destination (compare results and mask-logical words) selects the
    // dedicated mask write port; move/merge read old vd as the undisturbed
    // tail merge source, and merge additionally needs vs2 (desc_a) as its
    // merge value.  Move has no vs2 operand at all.
    wire        maskdst_r   = is_cmp_r || is_masklog_r;
    wire        is_fp_unary_r = is_fprec_r || is_fpclass_r ||
                                (op8_r == `RVV_FPU_SQRT) || is_fpcvt_r;
    wire        b_unused_r  = is_unary_r || is_zvbb_unary_r || is_vmvnr_r ||
                              is_v2s_r || is_maskcnt_r || is_fp_unary_r;
    wire [4:0]  new_c_reg   = maskdst_r ? bs_mask_dst_reg : bs_vd_reg;
    wire [1:0]  new_c_beat  = maskdst_r ? bs_mask_dst_bank : bs_vd_beat;
    wire [4:0]  new_wreg    = maskdst_r ? bs_mask_dst_reg : bs_vd_reg;
    wire [1:0]  new_wbeat   = maskdst_r ? bs_mask_dst_bank : bs_vd_beat;
    // Descriptor field layout is aq_rvv_op_desc.vh: {use, eew, emul,
    // beat, fp, reg}.  Written out explicitly here: Icarus Verilog 12's
    // precompiled-define handoff drops the first character of the first
    // argument when the first use of a function-like macro in a library
    // file is expanded from -P defines (which would turn !is_move_r into
    // is_move_r and corrupt the use bit).
    wire [DESC_W-1:0] new_desc_a =
        {(!is_move_r), vs2_eew_r, vs2_emul_r, bs_vs2_beat, 1'b0, bs_vs2_reg};
    wire [DESC_W-1:0] new_desc_b =
        {(!scalar_en_r && !b_unused_r), vs1_eew_r, vs1_emul_r, bs_vs1_beat,
         1'b0, bs_vs1_reg};
    wire        c_use_needed = is_cmp_r | is_masklog_r | is_merge_r |
                               mac_needs_c | !(&bs_active);
    wire [DESC_W-1:0] new_desc_c =
        {(is_scalar_dst_r ? 1'b0 : c_use_needed),
         vd_eew_r, vd_emul_r, new_c_beat, 1'b0, new_c_reg};
    wire [DESC_W-1:0] new_wdesc =
        {1'b1, vd_eew_r, vd_emul_r, new_wbeat, 1'b0, new_wreg};
    wire [TAG_W-1:0] new_tag = tag_r;
    wire [QW-1:0] new_q = {bs_active64, bs_beat_idx, bs_mask_dst_shift,
                           bs_body, bs_active, bs_v0, new_wdesc,
                           new_desc_c, new_desc_b, new_desc_a, new_tag};

    // queue head fields
    wire [TAG_W-1:0]  q0_tag    = q0[Q_TAG_LSB +: TAG_W];
    wire [TAG_W-1:0]  q1_tag    = q1[Q_TAG_LSB +: TAG_W];
    wire [DESC_W-1:0] q0_desc_a = q0[Q_DESC_A_LSB +: DESC_W];
    wire [DESC_W-1:0] q1_desc_a = q1[Q_DESC_A_LSB +: DESC_W];
    wire [DESC_W-1:0] q0_desc_b = q0[Q_DESC_B_LSB +: DESC_W];
    wire [DESC_W-1:0] q1_desc_b = q1[Q_DESC_B_LSB +: DESC_W];
    wire [DESC_W-1:0] q0_desc_c = q0[Q_DESC_C_LSB +: DESC_W];
    wire [DESC_W-1:0] q1_desc_c = q1[Q_DESC_C_LSB +: DESC_W];
    wire [DESC_W-1:0] q0_wdesc  = q0[Q_WDESC_LSB +: DESC_W];
    wire [4:0]  q0_wreg  = q0_wdesc[4:0];
    wire [1:0]  q0_wbeat = q0_wdesc[7:6];
    wire        q0_wfp   = q0_wdesc[5];
    wire [7:0]  q0_v0    = q0[Q_V0_LSB +: 8];
    wire [7:0]  q1_v0    = q1[Q_V0_LSB +: 8];
    wire [7:0]  q0_active= q0[Q_ACTIVE_LSB +: 8];
    wire [7:0]  q1_active= q1[Q_ACTIVE_LSB +: 8];
    wire [5:0]  q0_mshift= q0[Q_MSHIFT_LSB +: 6];
    wire [5:0]  q1_mshift= q1[Q_MSHIFT_LSB +: 6];
    wire [7:0]  q0_body  = q0[Q_BODY_LSB +: 8];
    wire [7:0]  q1_body  = q1[Q_BODY_LSB +: 8];
    wire [7:0]  q0_bidx  = q0[Q_BEAT_LSB +: 8];
    wire [7:0]  q1_bidx  = q1[Q_BEAT_LSB +: 8];
    wire [63:0] q0_m64   = q0[Q_M64_LSB +: 64];
    wire [63:0] q1_m64   = q1[Q_M64_LSB +: 64];

    // ---------------------------------------------------------------
    // operand collector / Math RF
    // ---------------------------------------------------------------
    wire        pop;             // assigned after the lane/conv/MDU gates
    wire        col_req_ready, col_op_valid;
    wire [TAG_W-1:0] col_op_tag;
    wire [DESC_W-1:0] col_op_desc_a, col_op_desc_b, col_op_desc_c;
    wire [63:0] op_a, op_b, op_c;
    wire        op_scalar_en;
    wire [63:0] op_scalar;
    wire        col_busy;
    wire [3:0]  col_rd_en;
    wire [4*ROW_W-1:0] col_rd_row;
    wire        col_req_valid;
    wire        col_req_is_pref;

    // Narrow second-source prefetch.  A narrowing destination beat consumes
    // two 2*SEW source beats; the beat sequencer supplies the first beat's
    // descriptor and the second is the same register's other 64-bit beat.
    // One extra collector request fetches it before the main A/B/C request,
    // and its response is held in narrow_b_r until the beat pops.
    wire is_narrow_run = (state == 1'b1) && (q_count != 2'd0) &&
                         (is_narrow_r || is_fpcvt_narrow_r);
    wire narrow_pref_phase = is_narrow_run && !npref_done;
    wire pref_req_valid = narrow_pref_phase && !pref_sent && !flush;
    wire pref_grab = is_narrow_run && !npref_done && pref_sent &&
                     col_op_valid && !flush;
    wire [DESC_W-1:0] pref_desc_a =
        {q0_desc_a[DESC_W-1:8], 2'b01, q0_desc_a[5:0]};
    wire [DESC_W-1:0] pref_desc_z = {DESC_W{1'b0}};

    wire main_req_valid = (state == 1'b1) && !pop &&
                          !is_special_r && !narrow_pref_phase &&
                          ((q_count != 2'd0 && !q0_issued) ||
                           (q_count == 2'd2 && q0_issued && !q1_issued));
    assign col_req_valid = pref_req_valid || main_req_valid;
    assign col_req_is_pref = pref_req_valid;
    wire req_sel0 = main_req_valid && (q_count != 0) && !q0_issued;
    wire req_sel1 = main_req_valid && !req_sel0;
    wire [TAG_W-1:0]  req_tag    = pref_req_valid ? q0_tag :
                                   (req_sel0 ? q0_tag : q1_tag);
    wire [DESC_W-1:0] req_desc_a = pref_req_valid ? pref_desc_a :
                                   (req_sel0 ? q0_desc_a : q1_desc_a);
    wire [DESC_W-1:0] req_desc_b = pref_req_valid ? pref_desc_z :
                                   (req_sel0 ? q0_desc_b : q1_desc_b);
    wire [DESC_W-1:0] req_desc_c = pref_req_valid ? pref_desc_z :
                                   (req_sel0 ? q0_desc_c : q1_desc_c);
    wire col_op_ready = pop || pref_grab;

    // Per-operand `use` bits were resolved when the beat descriptor was
    // queued: vs2 always is used; vs1 is skipped for .vx/.vi scalar forms and
    // unary vzext/vsext; the old vd is skipped only when every element of the
    // beat is written, while compare-mask and accumulating MDU families
    // always read it.  The collector also owns tagged writeback forwarding.
    aq_rvv_op_collector #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W), .TAG_W(TAG_W)) col(
        .rvv_clk(rvv_clk), .rst_b(cpurst_b), .flush(flush),
        .req_valid(col_req_valid), .req_tag(req_tag),
        .req_desc_a(req_desc_a), .req_desc_b(req_desc_b),
        .req_desc_c(req_desc_c),
        .req_scalar_en(scalar_en_r), .req_scalar(scalar_r),
        .req_ready(col_req_ready),
        .op_ready(col_op_ready), .op_valid(col_op_valid), .op_tag(col_op_tag),
        .op_desc_a(col_op_desc_a), .op_desc_b(col_op_desc_b),
        .op_desc_c(col_op_desc_c),
        .op_a(op_a), .op_b(op_b), .op_c(op_c),
        .op_scalar_en(op_scalar_en), .op_scalar(op_scalar), .busy(col_busy),
        .rf_rd_en(col_rd_en), .rf_rd_row(col_rd_row), .rf_rd_data(rf_rd_data),
        .wb_valid(wb_valid), .wb_tag(wb_tag), .wb_desc(wb_desc),
        .wb_data(wb_data));

    function [7:0] active_bytes;
        input [2:0] s;
        input [7:0] a;
        begin
            case (s)
            3'd0: active_bytes = a;
            3'd1: active_bytes = {a[3],a[3],a[2],a[2],a[1],a[1],a[0],a[0]};
            3'd2: active_bytes = {a[1],a[1],a[1],a[1],a[0],a[0],a[0],a[0]};
            default: active_bytes = {8{a[0]}};
            endcase
        end
    endfunction
    wire [7:0] active_bytes_v = active_bytes(sew_r, q0_active);

    // One broadcast for every consumer of a scalar operand: the ALU takes the
    // scalar in place of vs1 for the .vx/.vi forms, and the MDU has always
    // taken it in place of the multiplier.  The immediate forms are
    // sign-extended to 64 bits upstream, so truncating to SEW here yields the
    // SEW-wide sign extension the ISA asks for.
    function [63:0] bcast;
        input [2:0]  s;
        input [63:0] v;
        begin
            case (s)
            3'd0:    bcast = {8{v[7:0]}};
            3'd1:    bcast = {4{v[15:0]}};
            3'd2:    bcast = {2{v[31:0]}};
            default: bcast = v;
            endcase
        end
    endfunction
    // Widening scalar: low SEW bits of the x/immediate value sign- or
    // zero-extended to the destination EEW and replicated across every
    // destination element (measured against qemu for .vx and .wx).
    function [63:0] bcast_ext;
        input [2:0]  s;
        input [2:0]  d;
        input [63:0] v;
        input        sg;
        reg [63:0] e;
        begin
            case (s)
            3'd0: e = sg ? {{56{v[7]}},  v[7:0]}  : {56'b0, v[7:0]};
            3'd1: e = sg ? {{48{v[15]}}, v[15:0]} : {48'b0, v[15:0]};
            3'd2: e = sg ? {{32{v[31]}}, v[31:0]} : {32'b0, v[31:0]};
            default: e = v;
            endcase
            case (d)
            3'd1: bcast_ext = {4{e[15:0]}};
            3'd2: bcast_ext = {2{e[31:0]}};
            default: bcast_ext = e;
            endcase
        end
    endfunction
    function [63:0] narrow_shift_pack;
        input [63:0] beat;
        input [2:0]  s;
        input        ph;
        reg [7:0]  b;
        reg [15:0] h;
        reg [31:0] w;
        integer k;
        begin
            narrow_shift_pack = 64'b0;
            case (s)
            3'd0: for (k = 0; k < 4; k = k + 1) begin
                b = beat[((ph ? 4 : 0) + k)*8 +: 8];
                narrow_shift_pack[k*16 +: 16] = {8'b0, b};
            end
            3'd1: for (k = 0; k < 2; k = k + 1) begin
                h = beat[((ph ? 2 : 0) + k)*16 +: 16];
                narrow_shift_pack[k*32 +: 32] = {16'b0, h};
            end
            default: begin
                w = beat[(ph ? 1 : 0)*32 +: 32];
                narrow_shift_pack = {32'b0, w};
            end
            endcase
        end
    endfunction
    function [3:0] wmdu_op;
        input [6:0] o;
        begin
            case (o)
            OP_MDU_WMULU, OP_MDU_WMACCU:   wmdu_op = 4'd12;
            OP_MDU_WMUL,  OP_MDU_WMACC:    wmdu_op = 4'd13;
            OP_MDU_WMULSU,OP_MDU_WMACCUS:  wmdu_op = 4'd14;
            OP_MDU_WMACCSU:                  wmdu_op = 4'd15;
            default:                           wmdu_op = 4'd0;
            endcase
        end
    endfunction

    // broadcast fp scalar for .vf forms: NaN-box check at SEW width before
    // replication.  RISC-V NaN-boxing: a valid narrow scalar in the FPR
    // carries all-ones in the upper bits; anything else is misboxed and
    // the element behaves as the canonical quiet NaN (qemu-verified).
    wire        fp_box32_bad = ~&scalar_r[63:32];
    wire        fp_box16_bad = ~&scalar_r[63:16];
    wire [15:0] fp_s16 = fp_box16_bad ? 16'h7e00 : scalar_r[15:0];
    wire [31:0] fp_s32 = fp_box32_bad ? 32'h7fc00000 : scalar_r[31:0];
    // replicate at the SOURCE width: for widening forms the scalar is a
    // narrow NaN-boxed element (box check at SEW, per qemu).
    wire [63:0] scalar_fp_b = (sew_r == 3'd1) ? {4{fp_s16}} :
                              (sew_r == 3'd2) ? {2{fp_s32}} : scalar_r;

    wire [63:0] scalar_b = bcast(sew_r, op_scalar);
    // FP scalar move/merge broadcast the NaN-box-checked scalar; the other
    // scalar-operand forms keep the plain SEW truncation above.
    wire [63:0] scalar_mv_b = (is_fpmv_r || is_fpmerge_r || is_fpmvsf_r)
                              ? scalar_fp_b : scalar_b;
    wire [63:0] alu_src1 = op_scalar_en ? scalar_mv_b : op_b;
    wire widen_sign_ext = (op_r == OP_ALU_WADD) || (op_r == OP_ALU_WSUB) ||
                          (op_r == OP_ALU_WADDW) || (op_r == OP_ALU_WSUBW) ||
                          (op_r == OP_ALU_VSEXT);
    wire [63:0] scalar_widen_b = bcast_ext(sew_r, vd_eew_r, op_scalar,
                                           widen_sign_ext);

    // ---------------------------------------------------------------
    // Mixed-width operand gearboxes (A3)
    //
    // WIDEN: vs2/vs1 beats with EEW below the destination EEW are converted
    // by aq_rvv_beat_conv (2/4/8 destination beats per source beat).  The
    // engine feeds a source beat when its group is empty and consumes one
    // destination beat per destination beat; a mid-group vstart first
    // discards the earlier phases.  NARROW: the lane computes one 2*SEW
    // source beat per step and aq_rvv_beat_conv packs the two low-SEW halves
    // into the destination beat.
    // ---------------------------------------------------------------
    wire conv_clr = flush || start_ok;
    wire [2:0] ca_diff = (vd_eew_r > vs2_eew_r) ? (vd_eew_r - vs2_eew_r) : 3'd0;
    wire [2:0] cb_diff = (vd_eew_r > vs1_eew_r) ? (vd_eew_r - vs1_eew_r) : 3'd0;
    wire ca_use = is_widen_alu_r && (ca_diff != 3'd0);
    wire cb_use = is_widen_alu_r && !scalar_en_r && !is_unary_r &&
                  (cb_diff != 3'd0);
    wire [1:0] ca_wf = ca_use ? (ca_diff[1:0] - 2'd1) : 2'd0;
    wire [1:0] cb_wf = cb_use ? (cb_diff[1:0] - 2'd1) : 2'd0;
    wire [3:0] ca_factor = 4'd1 << ca_diff;
    wire [3:0] cb_factor = 4'd1 << cb_diff;
    wire [3:0] ca_mask = ca_factor - 4'd1;
    wire [3:0] cb_mask = cb_factor - 4'd1;
    wire [2:0] ca_tgt = q0_bidx[2:0] & ca_mask[2:0];
    wire [2:0] cb_tgt = q0_bidx[2:0] & cb_mask[2:0];
    wire [3:0] ca_phase_inc = {1'b0, ca_phase} + 4'd1;
    wire [3:0] cb_phase_inc = {1'b0, cb_phase} + 4'd1;
    wire [2:0] ca_phase_next = (ca_phase_inc == ca_factor) ? 3'd0 :
                               ca_phase_inc[2:0];
    wire [2:0] cb_phase_next = (cb_phase_inc == cb_factor) ? 3'd0 :
                               cb_phase_inc[2:0];

    wire beat_ctx = (state == 1'b1) && (q_count != 2'd0) && q0_issued &&
                    col_op_valid && !flush;
    wire wctx = beat_ctx && is_widen_alu_r;

    wire conv_a_src_valid, conv_a_src_ready, conv_a_dst_valid, conv_a_dst_ready;
    wire [63:0] conv_a_dst_data;
    wire [7:0]  conv_a_dst_mask;
    wire conv_b_src_valid, conv_b_src_ready, conv_b_dst_valid, conv_b_dst_ready;
    wire [63:0] conv_b_dst_data;
    wire [7:0]  conv_b_dst_mask;
    assign conv_a_src_valid = wctx && ca_use && (ca_cnt == 4'd0);
    assign conv_b_src_valid = wctx && cb_use && (cb_cnt == 4'd0);
    wire ca_feed = conv_a_src_valid && conv_a_src_ready;
    wire cb_feed = conv_b_src_valid && conv_b_src_ready;
    wire ca_discard = wctx && ca_use && conv_a_dst_valid &&
                      (ca_cnt != 4'd0) && (ca_phase != ca_tgt);
    wire cb_discard = wctx && cb_use && conv_b_dst_valid &&
                      (cb_cnt != 4'd0) && (cb_phase != cb_tgt);
    wire ca_ok = !ca_use || ((ca_cnt != 4'd0) && conv_a_dst_valid &&
                             (ca_phase == ca_tgt));
    wire cb_ok = !cb_use || ((cb_cnt != 4'd0) && conv_b_dst_valid &&
                             (cb_phase == cb_tgt));
    wire ca_dec = wctx && ca_use && (ca_discard || pop);
    wire cb_dec = wctx && cb_use && (cb_discard || pop);
    assign conv_a_dst_ready = ca_dec;
    assign conv_b_dst_ready = cb_dec;

    wire [2:0] conv_a_sew = ca_use ? vs2_eew_r : 3'd0;
    wire [2:0] conv_b_sew = cb_use ? vs1_eew_r : 3'd0;
    aq_rvv_beat_conv #(.FIFO_DEPTH(8)) conv_a (
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(conv_clr),
        .mode(2'd0), .sew(conv_a_sew), .wfactor(ca_wf),
        .sign_ext(widen_sign_ext),
        .src_valid(conv_a_src_valid), .src_data(op_a), .src_mask(8'hFF),
        .src_ready(conv_a_src_ready),
        .dst_ready(conv_a_dst_ready), .dst_valid(conv_a_dst_valid),
        .dst_data(conv_a_dst_data), .dst_mask(conv_a_dst_mask));
    aq_rvv_beat_conv #(.FIFO_DEPTH(8)) conv_b (
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(conv_clr),
        .mode(2'd0), .sew(conv_b_sew), .wfactor(cb_wf),
        .sign_ext(widen_sign_ext),
        .src_valid(conv_b_src_valid), .src_data(op_b), .src_mask(8'hFF),
        .src_ready(conv_b_src_ready),
        .dst_ready(conv_b_dst_ready), .dst_valid(conv_b_dst_valid),
        .dst_data(conv_b_dst_data), .dst_mask(conv_b_dst_mask));

    wire [3:0] narrow_half = 4'd4 >> sew_r;
    wire [7:0] narrow_half_mask = (8'h01 << narrow_half) - 8'h01;
    wire [7:0] narrow_hm_a = q0_active & narrow_half_mask;
    wire [7:0] narrow_hm_b = (q0_active >> narrow_half) & narrow_half_mask;
    wire [7:0] narrow_valid_a = active_bytes(vs2_eew_r, narrow_hm_a);
    wire [7:0] narrow_valid_b = active_bytes(vs2_eew_r, narrow_hm_b);
    wire [63:0] narrow_shift_src = op_scalar_en ? scalar_b : op_b;
    wire [63:0] narrow_shift_a = narrow_shift_pack(narrow_shift_src, sew_r, 1'b0);
    wire [63:0] narrow_shift_b = narrow_shift_pack(narrow_shift_src, sew_r, 1'b1);

    wire conv_n_src_valid, conv_n_src_ready;
    wire conv_n_dst_valid, conv_n_dst_ready;
    wire [63:0] conv_n_dst_data;
    wire [7:0]  conv_n_dst_mask;
    wire [63:0] conv_n_src_data;
    wire [7:0]  conv_n_src_mask;
    assign conv_n_src_valid = (state == 1'b1) && !flush && is_narrow_r &&
                              q0_issued && col_op_valid &&
                              ((nf_state == NF_IDLE) || (nf_state == NF_STEPB));
    assign conv_n_src_mask = (nf_state == NF_STEPB) ? narrow_hm_b : narrow_hm_a;
    wire [2:0]  conv_n_sew = is_narrow_r ? sew_r : 3'd0;
    aq_rvv_beat_conv #(.FIFO_DEPTH(4)) conv_n (
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(conv_clr),
        .mode(2'd1), .sew(conv_n_sew), .wfactor(2'd0), .sign_ext(1'b0),
        .src_valid(conv_n_src_valid), .src_data(conv_n_src_data),
        .src_mask(conv_n_src_mask), .src_ready(conv_n_src_ready),
        .dst_ready(conv_n_dst_ready), .dst_valid(conv_n_dst_valid),
        .dst_data(conv_n_dst_data), .dst_mask(conv_n_dst_mask));

    // ---------------------------------------------------------------
    // Lane input mux: legacy same-width path plus A3 formatting
    // ---------------------------------------------------------------
    wire [2:0] lane_sew = st_int_req_valid ? st_int_req_sew :
                          is_narrow_r ? vs2_eew_r :
                          (is_widen_alu_r || is_wmacc_r) ? vd_eew_r : sew_r;
    wire [6:0] lane_op = st_int_req_valid ? st_int_req_op :
                         is_wmacc_r ? OP_ALU_ADD :
                         (is_fpmv_r || is_s2v_r || is_v2s_r) ? OP_ALU_MV :
                         is_fpmerge_r ? OP_ALU_MERGE : op_r[6:0];
    wire [63:0] lane_src0 = st_int_req_valid ? st_int_req_a :
                            is_narrow_r ?
                              ((nf_state == NF_STEPB) ? narrow_b_r : op_a) :
                            is_vsmul_r ? sm_low_r :
                            is_wmacc_r ? op_c :
                            is_widen_alu_r ? (ca_use ? conv_a_dst_data : op_a) :
                            op_a;
    wire [63:0] lane_src1 = st_int_req_valid ? st_int_req_b :
                            is_narrow_r ?
                              ((nf_state == NF_STEPB) ? narrow_shift_b :
                                                          narrow_shift_a) :
                            is_vsmul_r ? sm_high_r :
                            is_wmacc_r ? exec_data :
                            is_widen_alu_r ? (scalar_en_r ? scalar_widen_b :
                                              (cb_use ? conv_b_dst_data : op_b)) :
                            alu_src1;
    // Merge's architectural merge value (when v0 is 0) is vs2, which the
    // engine collector presents on op_a; move and the rest use old vd.
    wire [63:0] lane_src2 = st_int_req_valid ? 64'd0 :
                            (is_merge_r ? op_a : op_c);
    // Mask-logical operations act on whole 64-bit words independent of SEW:
    // every byte participates, so all validity/byte enables are asserted.
    wire [7:0] lane_valid =
        st_int_req_valid ? 8'hFF :
        is_masklog_r ? 8'hFF :
        is_narrow_r ? ((nf_state == NF_STEPB) ? narrow_valid_b : narrow_valid_a) :
        (is_widen_alu_r || is_wmacc_r) ? active_bytes(vd_eew_r, q0_active) :
        active_bytes_v;
    wire [7:0]  alu_cmp_mask;
    wire [7:0]  alu_carry, alu_ovf, alu_sat_v;
    wire        alu_sat;
    assign conv_n_src_data = alu_result;

    wire [7:0] alu_carry_in = st_int_req_valid ? 8'h00 :
                              (is_carry_r ? (vm_r ? 8'h00 : q0_v0) : 8'h00);
    aq_rvv_alu #(.LANES(1)) alu(
        .sew(lane_sew), .op(lane_op), .src0(lane_src0), .src1(lane_src1),
        .src2(lane_src2),
        .slide_src(64'b0), .carry_in(alu_carry_in),
        .mask(st_int_req_valid ? 8'hFF : q0_active),
        .src0_vld(lane_valid), .src1_vld(lane_valid),
        .src2_vld(lane_valid), .byte_en(lane_valid),
        // vxrm is consumed by the fixed-point group; plain shifts keep
        // round_en=0, while vsmul/vnclip round internally from vxrm.
        .vxrm(vxrm_r), .round_en(1'b0),
        .result(alu_result), .cmp_mask(alu_cmp_mask),
        .carry(alu_carry), .ovf(alu_ovf), .sat_v(alu_sat_v), .sat(alu_sat));

    // ---------------------------------------------------------------
    // Vector FP FMUL/FMA execution (A5, non-widening in P2)
    //
    // One 64-bit beat carries 1/2/4 independent FP FMAs.  The shared
    // product kernel (vf client, kernel c2) produces the raw significand
    // products; combinational aq_rvv_fp_fma_top instances complete them.
    // The scalar A4 wrapper established the exactness contract: kernel
    // significands use the hidden-bit rule with NO subnormal
    // normalization, and NaN/inf products are garbage the finite path
    // never uses.  Vector semantics are canonical-NaN per the RISC-V
    // vector spec (no payload propagation layer).
    //
    // Element geometry:
    //   e64: 1 element/beat, kernel mode 1 (two passes), prod[105:0]
    //   e32: 2 elements/beat, kernel mode 5, prod[47:0] / prod[111:64]
    //   e16: 4 elements/beat, kernel mode 3, prod[32k+:32] low 22 bits;
    //        the two FP16 cores evaluate elements 0/1 then 2/3.
    //
    // Operand roles (qemu-verified): acc forms: product = vs1 x vs2,
    // addend = vd-old (op_c).  add forms: product = vd-old x vs1,
    // addend = vs2 (op_a).  desc_b (vs1) is replaced by the broadcast fp
    // scalar for .vf forms; the NaN-box check happens before broadcast.
    // ---------------------------------------------------------------
    localparam [2:0] FP_IDLE  = 3'd0, FP_REQ = 3'd1, FP_WAIT = 3'd2,
                     FP_EVAL1 = 3'd3, FP_EVAL2 = 3'd4,
                     FP_WB1   = 3'd5, FP_WB2   = 3'd6;
    reg  [2:0]   fp_state;
    reg  [127:0] fp_prod_r;      // captured kernel response
    reg  [63:0]  fp_res01_r;     // e16 first-pair results (elements 0,1)
    reg  [4:0]   fp_flags_acc;   // sticky per-instruction accumulation
    wire [2:0]   fp_sew = sew_r; // non-widening: element width = SEW
    // widening: the wide output width is SEW+1; the narrow sources use
    // SEW.  Kernel/FMA resources are shared per wide width: fp16->fp32
    // reuses the two FP32 cores, fp32->fp64 the FP64 core.
    wire         fp_e64 = is_fpwide_r ? (fp_sew == 3'd2) : (fp_sew == 3'd3);
    wire         fp_e32 = is_fpwide_r ? (fp_sew == 3'd1) : (fp_sew == 3'd2);
    wire         fp_e16 = !is_fpwide_r && (fp_sew == 3'd1);

    // ---- operand role muxing (raw element beats before sign flips) ----
    // product operands: acc -> op_b(vs1) x op_a(vs2); add -> op_c(vd-old) x op_b(vs1)
    wire [63:0] fp_op_b_v = scalar_en_r ? scalar_fp_b : op_b;
    // acc-style routing also covers the non-fused pure multiply: its
    // product is vs1 x vs2 and the addend input is irrelevant.  Only the
    // fused add forms multiply vd-old by vs1 and add vs2.
    wire        fp_addroute = fp_fused_r && !fp_acc_r && !is_fpaddsub_any_r;
    // ADD/SUB: product = vs1 (or broadcast scalar) * 1.0, addend = vs2.
    // Widening ADD/SUB follows the same roles: product operand a is the
    // SEW-wide vs1/scalar (later widened), addend is vs2 (wide directly for
    // .wv/.wf, or SEW-wide and widened for .vv/.vf).
    // FMA add forms: product = vd-old * vs1, addend = vs2.
    // FMA acc forms: product = vs1 * vs2, addend = vd-old.
    wire [63:0] fp_pa_c = is_fpaddsub_any_r ? fp_op_b_v :
                          fp_addroute ? op_c : fp_op_b_v;    // product operand a
    wire [63:0] fp_pb_c = fp_addroute ? fp_op_b_v : op_a;    // product operand b
    wire [63:0] fp_addend_c = is_fpaddsub_any_r ? op_a :
                              fp_addroute ? op_a : op_c;
    // 2e36: the routed operands are captured into registers when the FP
    // sequence leaves FP_IDLE -- the same edge at which the beat's kernel/
    // column processing starts.  op_valid already guarantees every operand
    // is captured-and-final in the collector (op_valid = op_has & op_done),
    // so a slot's operand values are invariant from that edge until pop,
    // exactly matching the previous combinational consumption.  Everything
    // downstream -- kernel significand packing, widening prep, pair/half
    // selects, reduction overlay -- then operates on the registered copy,
    // taking the operand muxing depth out of the FP_EVAL1 compute cycle.
    // Fixed latency, no valid bit: the registers are read only inside the
    // sequence they were captured for, never across instructions.
    reg [63:0] fp_pa, fp_pb, fp_addend;
    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            fp_pa <= 64'b0; fp_pb <= 64'b0; fp_addend <= 64'b0;
        end else if (is_fp_fma_r && (fp_state == FP_IDLE) && col_op_valid) begin
            fp_pa     <= fp_pa_c;
            fp_pb     <= fp_pb_c;
            fp_addend <= fp_addend_c;
        end
    end

    // ---- per-element significand extraction (hidden-bit rule) ----
    // a/b element slice helpers, width-selected.
    function [10:0] sig16_of;
        input [15:0] v;
        reg hid;
        begin
            hid = |v[14:10];
            sig16_of = {hid & ~(&v[14:10] & (|v[9:0])), v[9:0]};
        end
    endfunction
    function [23:0] sig32_of;
        input [31:0] v;
        reg hid;
        begin
            hid = |v[30:23];
            sig32_of = {hid & ~(&v[30:23] & (|v[22:0])), v[22:0]};
        end
    endfunction
    // kernel operand packing: element k's significand in its tile lane
    // hidden-bit rule exactly as the scalar wrapper: hidden = exponent
    // nonzero, suppressed for NaN inputs (their products are never used).
    wire        hida64 = (|fp_pa[62:52]) & ~((&fp_pa[62:52]) & (|fp_pa[51:0]));
    wire        hidb64 = (|fp_pb[62:52]) & ~((&fp_pb[62:52]) & (|fp_pb[51:0]));
    wire [63:0] fp_reqa64 = {11'b0, hida64, fp_pa[51:0]};
    wire [63:0] fp_reqb64 = {11'b0, hidb64, fp_pb[51:0]};

    wire hid_a0 = |fp_pa[30:23], hid_a1 = |fp_pa[62:55];
    wire hid_b0 = |fp_pb[30:23], hid_b1 = |fp_pb[62:55];
    wire nan_a0 = (&fp_pa[30:23]) & (|fp_pa[22:0]);
    wire nan_a1 = (&fp_pa[62:55]) & (|fp_pa[54:32]);
    wire nan_b0 = (&fp_pb[30:23]) & (|fp_pb[22:0]);
    wire nan_b1 = (&fp_pb[62:55]) & (|fp_pb[54:32]);
    wire [23:0] sg32_a0 = {hid_a0 & ~nan_a0, fp_pa[22:0]};
    wire [23:0] sg32_a1 = {hid_a1 & ~nan_a1, fp_pa[54:32]};
    wire [23:0] sg32_b0 = {hid_b0 & ~nan_b0, fp_pb[22:0]};
    wire [23:0] sg32_b1 = {hid_b1 & ~nan_b1, fp_pb[54:32]};

    // e16: four 11-bit significands in 16-bit lanes (low bits)
    wire [15:0] ela0 = fp_pa[15:0],  ela1 = fp_pa[31:16];
    wire [15:0] ela2 = fp_pa[47:32], ela3 = fp_pa[63:48];
    wire [15:0] elb0 = fp_pb[15:0],  elb1 = fp_pb[31:16];
    wire [15:0] elb2 = fp_pb[47:32], elb3 = fp_pb[63:48];

    // widening significand packing: fp16->fp32 uses mode 3 lanes 0/1
    // (elements selected by q0_bidx[0]); fp32->fp64 uses mode 5 lane 0.
    // two 16-bit significand lanes (5+11 each) sit at [15:0]/[31:16],
    // the single 32-bit lane (8+24) at [31:0] -- exactly the mode-3/5
    // source-lane geometry, upper bits zero.
    wire [63:0] fp_wreq_a = (fp_sew == 3'd1) ?
                                {32'b0, {5'b0, wsig32a_1}, {5'b0, wsig32a_0}} :
                                {32'b0, {8'b0, wsig64a}};
    wire [63:0] fp_wreq_b = (fp_sew == 3'd1) ?
                                {32'b0, {5'b0, wsig32b_1}, {5'b0, wsig32b_0}} :
                                {32'b0, {8'b0, wsig64b}};
    wire [63:0] fp_req_a = !is_fpwide_r ? (fp_e64 ? fp_reqa64 :
                           fp_e32 ? {{8'b0, sg32_a1}, {8'b0, sg32_a0}} :
                                    {{5'b0, sig16_of(ela3)}, {5'b0, sig16_of(ela2)},
                                     {5'b0, sig16_of(ela1)}, {5'b0, sig16_of(ela0)}}) : fp_wreq_a;
    wire [63:0] fp_req_b = !is_fpwide_r ? (fp_e64 ? fp_reqb64 :
                           fp_e32 ? {{8'b0, sg32_b1}, {8'b0, sg32_b0}} :
                                    {{5'b0, sig16_of(elb3)}, {5'b0, sig16_of(elb2)},
                                     {5'b0, sig16_of(elb1)}, {5'b0, sig16_of(elb0)}}) : fp_wreq_b;

    // ---- kernel client (c2) drive ----
    // FSM: IDLE -> REQ (assert valid until kernel accepts) -> WAIT (hold
    // resp_ready; on resp_valid capture the product) -> FP_EVAL1 (operands
    // enter the pipelined FMA column; the core registers its adder output
    // at this cycle's end) -> FP_WB1 (core stage-2 outputs valid; e64/e32
    // pop here, e16 latches pair 0/1 into fp_res01_r and advances) ->
    // FP_EVAL2 (e16 pair 2/3 enters the column) -> FP_WB2 (e16 pops).
    // 2e35: aq_rvv_fma_wide/aq_rvv_fp_fma_top carry one pipeline register
    // at the wide-adder output, so the WB states are exactly where the
    // beat result and flags are combinationally valid; flags accumulate
    // exactly once per beat in the WB states.
    wire fp_head = (state == 1'b1) && (q_count != 2'd0) && q0_issued &&
                   col_op_valid && is_fpu_r && !flush;
    assign vf_req_valid  = fp_head && (fp_state == FP_REQ);
    // kernel mode follows the narrow significand geometry: wide16 uses
    // mode 3 (16-bit lanes), wide32 mode 5 (32-bit lanes) — numerically
    // the same selection as the non-wide narrow forms at the same SEW,
    // i.e. simply the narrow width.
    assign vf_req_mode   = is_fpwide_r ? ((fp_sew == 3'd1) ? 3'd3 : 3'd5) :
                           fp_e64 ? 3'd1 : fp_e32 ? 3'd5 : 3'd3;
    assign vf_req_a      = fp_req_a;
    assign vf_req_b      = fp_req_b;
    assign vf_resp_ready = fp_head && (fp_state == FP_WAIT);

    // In the standalone configuration the local kernel's c2 is the vf
    // client endpoint; in the core the response arrives on the vf_* ports.
    wire         vf_req_ready_i;
    wire         vf_resp_valid_i;
    wire [127:0] vf_resp_prod_i;
    generate
        if (EXTERNAL_MDU) begin : g_vf_ext
            assign vf_req_ready_i  = vf_req_ready;
            assign vf_resp_valid_i = vf_resp_valid;
            assign vf_resp_prod_i  = vf_resp_prod;
        end
    endgenerate

    // ------------------------------------------------------------------
    // sign flips: product flip on operand a only; addend flip = neg^sub.
    // Flips never affect NaN handling — fp_fma_top canonicalizes anyway.
    // ------------------------------------------------------------------
    function [15:0] flip16; input [15:0] v; input f; begin flip16 = {v[15]^f, v[14:0]}; end endfunction
    function [31:0] flip32; input [31:0] v; input f; begin flip32 = {v[31]^f, v[30:0]}; end endfunction
    function [63:0] flip64; input [63:0] v; input f; begin flip64 = {v[63]^f, v[62:0]}; end endfunction

    // ------------------------------------------------------------------
    // Widening prepare (P3): narrow source elements are exactly widened
    // into wide operands; kernel significands come from the normalized
    // narrow significands and products are left-justified into the wide
    // core's prod port (contract in aq_rvv_fp_widen_prep.v).
    //
    // Source element selection: one narrow source beat spans two wide
    // destination beats, q0_bidx[0] picks the half.  fp16->fp32 uses
    // elements {0,1} or {2,3} of the narrow-packed beat; fp32->fp64 uses
    // element 0 or 1.
    // ------------------------------------------------------------------
    wire        fp_whalf = q0_bidx[0];
    // narrow slices of the product operands (source layout)
    wire [15:0] npa16_0 = fp_whalf ? fp_pa[47:32] : fp_pa[15:0];
    wire [15:0] npa16_1 = fp_whalf ? fp_pa[63:48] : fp_pa[31:16];
    // For widening add/sub .vv/.vf the wpb widen-prep instances are
    // repurposed to widen the narrow vs2 addend; for .wv/.wf vs2 is already
    // wide and wpb is unused (its input is forced to zero so no spurious
    // sNaN leaks into fflags).
    wire [63:0] fp_wpb_src = is_fpwaddsub_w_r ? 64'd0 :
                             is_fpwaddsub_r   ? fp_addend : fp_pb;
    wire [15:0] npb16_0 = fp_whalf ? fp_wpb_src[47:32] : fp_wpb_src[15:0];
    wire [15:0] npb16_1 = fp_whalf ? fp_wpb_src[63:48] : fp_wpb_src[31:16];
    wire [31:0] npa32   = fp_whalf ? fp_pa[63:32] : fp_pa[31:0];
    wire [31:0] npb32   = fp_whalf ? fp_wpb_src[63:32] : fp_wpb_src[31:0];

    wire [31:0] wa32_0, wa32_1, wb32_0, wb32_1;
    wire [10:0] wsig32a_0, wsig32a_1, wsig32b_0, wsig32b_1;
    wire [63:0] wa64, wb64;
    wire [23:0] wsig64a, wsig64b;
    // The prep canonicalizes narrow NaNs to qNaN, so the signaling-NaN
    // invalid flag must be captured from the narrow inputs directly and
    // ORed back into the per-element flags (RISC-V NV on sNaN).
    wire wpa0_snan, wpa1_snan, wpb0_snan, wpb1_snan;
    wire wpa64_snan, wpb64_snan;
    aq_rvv_fp_widen_prep #(.EXP_W(5), .FRAC_W(10), .WEXP_W(8), .WFRAC_W(23)) wpa0(
        .a_narrow(npa16_0), .a_wide(wa32_0), .sig(wsig32a_0),
        .exp_adj(), .sign(), .is_zero(), .is_sub(), .is_inf(), .is_nan(), .is_snan(wpa0_snan));
    aq_rvv_fp_widen_prep #(.EXP_W(5), .FRAC_W(10), .WEXP_W(8), .WFRAC_W(23)) wpa1(
        .a_narrow(npa16_1), .a_wide(wa32_1), .sig(wsig32a_1),
        .exp_adj(), .sign(), .is_zero(), .is_sub(), .is_inf(), .is_nan(), .is_snan(wpa1_snan));
    aq_rvv_fp_widen_prep #(.EXP_W(5), .FRAC_W(10), .WEXP_W(8), .WFRAC_W(23)) wpb0(
        .a_narrow(npb16_0), .a_wide(wb32_0), .sig(wsig32b_0),
        .exp_adj(), .sign(), .is_zero(), .is_sub(), .is_inf(), .is_nan(), .is_snan(wpb0_snan));
    aq_rvv_fp_widen_prep #(.EXP_W(5), .FRAC_W(10), .WEXP_W(8), .WFRAC_W(23)) wpb1(
        .a_narrow(npb16_1), .a_wide(wb32_1), .sig(wsig32b_1),
        .exp_adj(), .sign(), .is_zero(), .is_sub(), .is_inf(), .is_nan(), .is_snan(wpb1_snan));
    aq_rvv_fp_widen_prep #(.EXP_W(8), .FRAC_W(23), .WEXP_W(11), .WFRAC_W(52)) wpa64(
        .a_narrow(npa32), .a_wide(wa64), .sig(wsig64a),
        .exp_adj(), .sign(), .is_zero(), .is_sub(), .is_inf(), .is_nan(), .is_snan(wpa64_snan));
    aq_rvv_fp_widen_prep #(.EXP_W(8), .FRAC_W(23), .WEXP_W(11), .WFRAC_W(52)) wpb64(
        .a_narrow(npb32), .a_wide(wb64), .sig(wsig64b),
        .exp_adj(), .sign(), .is_zero(), .is_sub(), .is_inf(), .is_nan(), .is_snan(wpb64_snan));

    // ------------------------------------------------------------------
    // ---- FMA core column: 1x FP64, 2x FP32, 2x FP16 ----
    wire [63:0] res64_c; wire [4:0] fl64_c;
    wire [31:0] res32_0, res32_1; wire [4:0] fl32_0, fl32_1;
    wire [15:0] res16_0, res16_1; wire [4:0] fl16_0, fl16_1;

    // per-pair element selection for e16 (two passes through 2 cores)
    wire fp_pair2 = (fp_state == FP_EVAL2) || (fp_state == FP_WB2);   // e16 pair 2/3 apply+consume
    wire [15:0] pa16_0 = fp_pair2 ? ela2 : ela0;
    wire [15:0] pa16_1 = fp_pair2 ? ela3 : ela1;
    wire [15:0] pb16_0 = fp_pair2 ? elb2 : elb0;
    wire [15:0] pb16_1 = fp_pair2 ? elb3 : elb1;
    wire [15:0] ad16_0 = fp_pair2 ? fp_addend[47:32] : fp_addend[15:0];
    wire [15:0] ad16_1 = fp_pair2 ? fp_addend[63:48] : fp_addend[31:16];
    wire [21:0] pr16_0 = fp_pair2 ? fp_prod_r[64 +: 22] : fp_prod_r[0 +: 22];
    wire [21:0] pr16_1 = fp_pair2 ? fp_prod_r[96 +: 22] : fp_prod_r[32 +: 22];

    // FP reduction callback operands and widening prep.  The reduction
    // element op uses the same FMA cores (for sums) through muxes below and
    // dedicated min/max comparators.
    wire [31:0] st_wb32;
    wire [63:0] st_wb64;
    wire        st_w16_snan, st_w32_snan;
    aq_rvv_fp_widen_prep #(.EXP_W(5), .FRAC_W(10), .WEXP_W(8), .WFRAC_W(23))
        st_w16_to_32(
        .a_narrow(st_fp_req_b[15:0]), .a_wide(st_wb32), .sig(),
        .exp_adj(), .sign(), .is_zero(), .is_sub(), .is_inf(), .is_nan(),
        .is_snan(st_w16_snan));
    aq_rvv_fp_widen_prep #(.EXP_W(8), .FRAC_W(23), .WEXP_W(11), .WFRAC_W(52))
        st_w32_to_64(
        .a_narrow(st_fp_req_b[31:0]), .a_wide(st_wb64), .sig(),
        .exp_adj(), .sign(), .is_zero(), .is_sub(), .is_inf(), .is_nan(),
        .is_snan(st_w32_snan));
    // 2e35: the FMA column is pipelined, so the zero-latency reduction
    // callback becomes fixed-latency-1: the stateful engine drives the
    // request in cycle T (ST_RED_ELEM) and consumes result/flags in T+1
    // (ST_RED_WAIT).  The request fields are registered at T so the
    // operand muxes, the wide-prep inputs and the result selects stay
    // aligned while the stateful engine has already dropped fp_req_valid.
    reg         red_pend;
    reg  [2:0]  red_op_r, red_eew_r;
    reg         red_wide_r, red_wsnan_r;
    reg  [63:0] red_a_r, red_b_r;
    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            red_pend <= 1'b0; red_op_r <= 3'd0; red_eew_r <= 3'd0;
            red_wide_r <= 1'b0; red_wsnan_r <= 1'b0;
            red_a_r <= 64'b0; red_b_r <= 64'b0;
        end else if (flush) begin
            red_pend <= 1'b0;
        end else begin
            red_pend <= st_fp_req_valid;
            if (st_fp_req_valid) begin
                red_op_r    <= st_fp_req_op;
                red_eew_r   <= st_fp_req_eew;
                red_wide_r  <= st_fp_req_wide;
                red_wsnan_r <= (st_fp_req_eew == 3'd3) ? st_w32_snan :
                               (st_fp_req_eew == 3'd2) ? st_w16_snan : 1'b0;
                red_a_r     <= st_fp_req_a;
                red_b_r     <= st_fp_req_b;
            end
        end
    end
    wire        red_act   = st_fp_req_valid || red_pend;
    wire [2:0]  red_eew   = red_pend && !st_fp_req_valid ? red_eew_r : st_fp_req_eew;
    wire        red_wide  = red_pend && !st_fp_req_valid ? red_wide_r : st_fp_req_wide;
    wire [63:0] red_a_in  = red_pend && !st_fp_req_valid ? red_a_r : st_fp_req_a;
    wire [63:0] red_b_in  = red_pend && !st_fp_req_valid ? red_b_r : st_fp_req_b;
    wire [63:0] st_red_b64 = red_wide ? st_wb64 : red_b_in;
    wire [31:0] st_red_b32 = red_wide ? st_wb32 : red_b_in[31:0];
    wire [15:0] st_red_b16 = red_b_in[15:0];
    wire [63:0] st_red_a64 = red_a_in;
    wire [31:0] st_red_a32 = red_a_in[31:0];
    wire [15:0] st_red_a16 = red_a_in[15:0];
    wire        red_add_sel = red_act &&
                              ((st_fp_req_valid ? st_fp_req_op : red_op_r) == 3'd0);
    wire        red_add64 = red_add_sel && (red_eew == 3'd3);
    wire        red_add32 = red_add_sel && (red_eew == 3'd2);
    wire        red_add16 = red_add_sel && (red_eew == 3'd1);
    wire        red_hid64 = (|st_red_a64[62:52]) &
                            ~((&st_red_a64[62:52]) & (|st_red_a64[51:0]));
    wire [105:0] red_prod64 = {1'b0, red_hid64, st_red_a64[51:0], 52'b0};
    wire [47:0]  red_prod32 = {1'b0, sig32_of(st_red_a32), 23'b0};
    wire [21:0]  red_prod16 = {1'b0, sig16_of(st_red_a16), 10'b0};

    // wide32: operands are the exactly-widened preps, product is the
    // 24x24 narrow product left-justified by 58 (prep contract).
    wire        fp_w32 = is_fpwide_r && (fp_sew == 3'd2);
    wire        fp_w16 = is_fpwide_r && (fp_sew == 3'd1);
    wire [63:0] fp64_a_in = fp_w32 ? wa64 : fp_pa;
    wire [63:0] fp64_addend = is_fpwaddsub_r ?
                              (is_fpwaddsub_w_r ? fp_addend : wb64) : fp_addend;
    wire [63:0] fp64_b_in = is_fpaddsub_any_r ? 64'h3ff0_0000_0000_0000 :
                            (fp_w32 ? wb64 : fp_pb);
    // ADD/SUB raw product: significand(a) * significand(1.0), taken from the
    // (possibly widened) operand a so widening add/sub shares the same path.
    wire        fp_hida64_in = (|fp64_a_in[62:52]) &
                               ~((&fp64_a_in[62:52]) & (|fp64_a_in[51:0]));
    wire [105:0] fp64_prod_add = {1'b0, fp_hida64_in, fp64_a_in[51:0], 52'b0};
    wire [105:0] fp64_prod = is_fpaddsub_any_r ? fp64_prod_add :
                             (fp_w32 ? {fp_prod_r[47:0], 58'b0} : fp_prod_r[105:0]);
    wire [63:0] fp64_a_eff = red_add64 ? st_red_a64 : fp64_a_in;
    wire [63:0] fp64_b_eff = red_add64 ? 64'h3ff0_0000_0000_0000 : fp64_b_in;
    wire [63:0] fp64_c_eff = red_add64 ? st_red_b64 : fp64_addend;
    wire [105:0] fp64_prod_eff = red_add64 ? red_prod64 : fp64_prod;
    wire fp64_nla_eff = red_add64 ? 1'b0 : fp_neg_a;
    wire fp64_nlc_eff = red_add64 ? 1'b0 : fp_neg_c;
    wire fp64_fma_eff = red_add64 ? 1'b1 : fp_fused_r;
    aq_rvv_fp_fma_top #(.EXP_W(11), .FRAC_W(52), .W(162)) vfp64(
        .clk(rvv_clk),
        .a_fp(flip64(fp64_a_eff, fp64_nla_eff)), .b_fp(fp64_b_eff),
        .c_fp(flip64(fp64_c_eff, fp64_nlc_eff)),
        .prod(fp64_prod_eff), .fma(fp64_fma_eff), .rm(frm_r),
        .result(res64_c), .fflags(fl64_c));

    // wide16: operands are the exactly-widened preps; each 22-bit narrow
    // product (mode-3 32-bit field) left-justifies by 26 into prod.
    wire [31:0] fp32a_0_in = fp_w16 ? wa32_0 : fp_pa[31:0];
    wire [31:0] fp32b_0_in = is_fpaddsub_any_r ? 32'h3f80_0000 :
                             (fp_w16 ? wb32_0 : fp_pb[31:0]);
    wire [31:0] fp32a_1_in = fp_w16 ? wa32_1 : fp_pa[63:32];
    wire [31:0] fp32b_1_in = is_fpaddsub_any_r ? 32'h3f80_0000 :
                             (fp_w16 ? wb32_1 : fp_pb[63:32]);
    wire [31:0] fp32_addend0 = is_fpwaddsub_r ?
                               (is_fpwaddsub_w_r ? fp_addend[31:0] : wb32_0)
                               : fp_addend[31:0];
    wire [31:0] fp32_addend1 = is_fpwaddsub_r ?
                               (is_fpwaddsub_w_r ? fp_addend[63:32] : wb32_1)
                               : fp_addend[63:32];
    wire [47:0] fp32_prod0_add = {1'b0, sig32_of(fp32a_0_in), 23'b0};
    wire [47:0] fp32_prod1_add = {1'b0, sig32_of(fp32a_1_in), 23'b0};
    wire [47:0] fp32_prod0 = is_fpaddsub_any_r ? fp32_prod0_add :
                             (fp_w16 ? {fp_prod_r[0 +: 22], 26'b0} : fp_prod_r[47:0]);
    wire [47:0] fp32_prod1 = is_fpaddsub_any_r ? fp32_prod1_add :
                             (fp_w16 ? {fp_prod_r[32 +: 22], 26'b0} : fp_prod_r[64 +: 48]);
    wire [31:0] fp32a_0_eff = red_add32 ? st_red_a32 : fp32a_0_in;
    wire [31:0] fp32b_0_eff = red_add32 ? 32'h3f80_0000 : fp32b_0_in;
    wire [31:0] fp32c_0_eff = red_add32 ? st_red_b32 : fp32_addend0;
    wire [47:0] fp32_prod0_eff = red_add32 ? red_prod32 : fp32_prod0;
    wire fp32_nla_eff = red_add32 ? 1'b0 : fp_neg_a;
    wire fp32_nlc_eff = red_add32 ? 1'b0 : fp_neg_c;
    wire fp32_fma_eff = red_add32 ? 1'b1 : fp_fused_r;
    aq_rvv_fp_fma_top #(.EXP_W(8), .FRAC_W(23), .W(75)) vfp32_0(
        .clk(rvv_clk),
        .a_fp(flip32(fp32a_0_eff, fp32_nla_eff)), .b_fp(fp32b_0_eff),
        .c_fp(flip32(fp32c_0_eff, fp32_nlc_eff)),
        .prod(fp32_prod0_eff), .fma(fp32_fma_eff), .rm(frm_r),
        .result(res32_0), .fflags(fl32_0));
    aq_rvv_fp_fma_top #(.EXP_W(8), .FRAC_W(23), .W(75)) vfp32_1(
        .clk(rvv_clk),
        .a_fp(flip32(fp32a_1_in, fp_neg_a)), .b_fp(fp32b_1_in),
        .c_fp(flip32(fp32_addend1, fp_neg_c)),
        .prod(fp32_prod1), .fma(fp_fused_r), .rm(frm_r),
        .result(res32_1), .fflags(fl32_1));

    wire [21:0] pr16_0_add = {1'b0, sig16_of(pa16_0), 10'b0};
    wire [21:0] pr16_1_add = {1'b0, sig16_of(pa16_1), 10'b0};
    wire [15:0] pb16_0_eff = is_fpaddsub_any_r ? 16'h3c00 : pb16_0;
    wire [15:0] pb16_1_eff = is_fpaddsub_any_r ? 16'h3c00 : pb16_1;
    wire [21:0] pr16_0_eff = is_fpaddsub_any_r ? pr16_0_add : pr16_0;
    wire [21:0] pr16_1_eff = is_fpaddsub_any_r ? pr16_1_add : pr16_1;
    wire [15:0] p16a_eff = red_add16 ? st_red_a16 : pa16_0;
    wire [15:0] p16b_eff = red_add16 ? 16'h3c00 : pb16_0_eff;
    wire [15:0] p16c_eff = red_add16 ? st_red_b16 : ad16_0;
    wire [21:0] p16prod_eff = red_add16 ? red_prod16 : pr16_0_eff;
    wire p16_nla_eff = red_add16 ? 1'b0 : fp_neg_a;
    wire p16_nlc_eff = red_add16 ? 1'b0 : fp_neg_c;
    wire p16_fma_eff = red_add16 ? 1'b1 : fp_fused_r;
    aq_rvv_fp_fma_top #(.EXP_W(5), .FRAC_W(10), .W(36)) vfp16_0(
        .clk(rvv_clk),
        .a_fp(flip16(p16a_eff, p16_nla_eff)), .b_fp(p16b_eff),
        .c_fp(flip16(p16c_eff, p16_nlc_eff)),
        .prod(p16prod_eff), .fma(p16_fma_eff), .rm(frm_r),
        .result(res16_0), .fflags(fl16_0));
    aq_rvv_fp_fma_top #(.EXP_W(5), .FRAC_W(10), .W(36)) vfp16_1(
        .clk(rvv_clk),
        .a_fp(flip16(pa16_1, fp_neg_a)), .b_fp(pb16_1_eff),
        .c_fp(flip16(ad16_1, fp_neg_c)),
        .prod(pr16_1_eff), .fma(fp_fused_r), .rm(frm_r),
        .result(res16_1), .fflags(fl16_1));

    // ---- result assembly ----
    // Beat layout little-endian: e16 element k at [16k+:16], e32 element k
    // at [32k+:32].  In FP_EVAL2 pair 2/3 is combinational and pair 0/1
    // sits in fp_res01_r ({e1,e0} at [31:0]).
    wire [63:0] fp_fma_res_beat =
        fp_e64 ? res64_c :
        fp_e32 ? {res32_1, res32_0} :
                 {res16_1, res16_0, fp_res01_r[31:0]};

    // ---------------------------------------------------------------
    // FP reduction min/max callback: the shared compare/min-max
    // comparators and the reduction result mux live below, together
    // with the elementwise path that shares them.
    // Sums reuse the FMA cores through the red_add* muxes above.
    // ---------------------------------------------------------------

    // ---------------------------------------------------------------
    // Regular vector FP element operations (2e27): min/max, compares,
    // reciprocal estimates, classify and divide/sqrt.  One element is
    // processed per cycle to reuse one comparator/table/divsqrt unit per
    // width instead of duplicating per-lane datapaths.
    // ---------------------------------------------------------------
    function [63:0] fp_get_elem;
        input [63:0] beat;
        input [2:0] s;
        input [1:0] idx;
        begin
            case (s)
            3'd1: fp_get_elem = (beat >> (idx * 16)) & 64'hffff;
            3'd2: fp_get_elem = (beat >> (idx * 32)) & 64'hffff_ffff;
            default: fp_get_elem = beat;
            endcase
        end
    endfunction
    function [63:0] fp_put_elem;
        input [63:0] beat;
        input [2:0] s;
        input [1:0] idx;
        input [63:0] val;
        reg [63:0] tmp;
        begin
            tmp = beat;
            case (s)
            3'd1: tmp[idx * 16 +: 16] = val[15:0];
            3'd2: tmp[idx * 32 +: 32] = val[31:0];
            default: tmp = val;
            endcase
            fp_put_elem = tmp;
        end
    endfunction

    localparam [1:0] FPE_IDLE = 2'd0, FPE_RUN = 2'd1, FPE_DONE = 2'd2;
    reg [1:0]  fpe_state;
    reg [1:0]  fpe_elem_r;
    reg [63:0] fpe_res_r;
    reg [7:0]  fpe_cmp_r;
    wire [1:0] fpe_last = (sew_r == 3'd1) ? 2'd3 :
                          (sew_r == 3'd2) ? 2'd1 : 2'd0;
    wire [63:0] fpe_a_el = fp_get_elem(op_a, sew_r, fpe_elem_r);
    wire [63:0] fpe_b_el = fp_get_elem(fp_op_b_v, sew_r, fpe_elem_r);

    reg [2:0] fpe_mm_op;
    always @(*) begin
        case (op8_r)
        `RVV_FPU_MIN:   fpe_mm_op = 3'd6;
        `RVV_FPU_MAX:   fpe_mm_op = 3'd7;
        `RVV_FPU_FEQ:   fpe_mm_op = 3'd0;
        `RVV_FPU_FNE:   fpe_mm_op = 3'd1;
        `RVV_FPU_FLT:   fpe_mm_op = 3'd2;
        `RVV_FPU_FLE:   fpe_mm_op = 3'd3;
        `RVV_FPU_FGT:   fpe_mm_op = 3'd4;
        `RVV_FPU_FGE:   fpe_mm_op = 3'd5;
        default:        fpe_mm_op = 3'd6;
        endcase
    end
    // ---------------------------------------------------------------
    // FP compare / min-max: one comparator per width serves the
    // elementwise path and the FP reduction min/max path.  The two are
    // mutually exclusive: the engine runs one instruction at a time,
    // the stateful reduction opcodes (136..156) and the elementwise FP
    // compare/min-max opcodes (157..170) are disjoint, and the stateful
    // engine raises a reduction request only while it executes a
    // reduction instruction.  The operands and the op code are muxed and
    // both consumers read the same comparator result.
    // ---------------------------------------------------------------
    wire [2:0] red_op_cur  = st_fp_req_valid ? st_fp_req_op : red_op_r;
    wire       red_consume = red_pend && !st_fp_req_valid;
    wire rmm_sel = red_act && (red_op_cur != 3'd0);
    wire [2:0] rmm_op = (red_op_cur == 3'd1) ? 3'd6 : 3'd7;
    wire [2:0] mm_op = rmm_sel ? rmm_op : fpe_mm_op;
    wire [15:0] mm16_a = rmm_sel ? st_red_a16 : fpe_a_el[15:0];
    wire [15:0] mm16_b = rmm_sel ? st_red_b16 : fpe_b_el[15:0];
    wire [31:0] mm32_a = rmm_sel ? st_red_a32 : fpe_a_el[31:0];
    wire [31:0] mm32_b = rmm_sel ? st_red_b32 : fpe_b_el[31:0];
    wire [63:0] mm64_a = rmm_sel ? st_red_a64 : fpe_a_el;
    wire [63:0] mm64_b = rmm_sel ? st_red_b64 : fpe_b_el;
    wire [15:0] mm16_res;
    wire [31:0] mm32_res;
    wire [63:0] mm64_res;
    wire mm16_cmp, mm32_cmp, mm64_cmp;
    wire [4:0] mm16_fl, mm32_fl, mm64_fl;
    aq_rvv_fp_cmp_minmax #(.EXP_W(5), .FRAC_W(10)) u_mm16(
        .a_fp(mm16_a), .b_fp(mm16_b), .op(mm_op),
        .result(mm16_res), .cmp(mm16_cmp), .fflags(mm16_fl));
    aq_rvv_fp_cmp_minmax #(.EXP_W(8), .FRAC_W(23)) u_mm32(
        .a_fp(mm32_a), .b_fp(mm32_b), .op(mm_op),
        .result(mm32_res), .cmp(mm32_cmp), .fflags(mm32_fl));
    aq_rvv_fp_cmp_minmax #(.EXP_W(11), .FRAC_W(52)) u_mm64(
        .a_fp(mm64_a), .b_fp(mm64_b), .op(mm_op),
        .result(mm64_res), .cmp(mm64_cmp), .fflags(mm64_fl));

    wire [15:0] fpe_mm16_res = mm16_res;
    wire [31:0] fpe_mm32_res = mm32_res;
    wire [63:0] fpe_mm64_res = mm64_res;
    wire fpe_mm16_cmp = mm16_cmp;
    wire fpe_mm32_cmp = mm32_cmp;
    wire fpe_mm64_cmp = mm64_cmp;
    wire [4:0] fpe_mm16_fl = mm16_fl;
    wire [4:0] fpe_mm32_fl = mm32_fl;
    wire [4:0] fpe_mm64_fl = mm64_fl;

    // ---------------------------------------------------------------
    // FP reduction min/max callback: the shared comparators above.
    // Sums reuse the FMA cores through the red_add* muxes.
    // ---------------------------------------------------------------
    // Result/flag selects use the REGISTERED request fields: the outputs
    // are contractual only in the cycle after the request (ST_RED_WAIT),
    // when the pipelined FMA column outputs are valid.  The min/max
    // comparators are combinational but see the registered operands
    // through st_red_* in that cycle, so both paths align.
    wire [63:0] st_add_res_sel =
        (red_eew_r == 3'd3) ? res64_c :
        (red_eew_r == 3'd2) ? {32'b0, res32_0} : {48'b0, res16_0};
    wire [4:0] st_add_fl_sel =
        ((red_eew_r == 3'd3) ? fl64_c :
         (red_eew_r == 3'd2) ? fl32_0 : fl16_0) |
        (red_wide_r ? {red_wsnan_r, 4'b0} : 5'b0);
    wire [63:0] st_mm_res_sel =
        (red_eew_r == 3'd3) ? mm64_res :
        (red_eew_r == 3'd2) ? {32'b0, mm32_res} : {48'b0, mm16_res};
    wire [4:0] st_mm_fl_sel =
        (red_eew_r == 3'd3) ? mm64_fl :
        (red_eew_r == 3'd2) ? mm32_fl : mm16_fl;
    assign st_fp_req_result = (red_op_r == 3'd0) ? st_add_res_sel : st_mm_res_sel;
    assign st_fp_req_flags  = (red_op_r == 3'd0) ? st_add_fl_sel  : st_mm_fl_sel;

    wire fpe_rec_mode = (op8_r == `RVV_FPU_RSQRT7);
    wire [15:0] fpe_rec16_res;
    wire [31:0] fpe_rec32_res;
    wire [63:0] fpe_rec64_res;
    wire [4:0] fpe_rec16_fl, fpe_rec32_fl, fpe_rec64_fl;
    aq_rvv_fp_recip7 #(.EXP_W(5), .FRAC_W(10)) u_frec16(
        .a_fp(fpe_a_el[15:0]), .rm(frm_r), .mode(fpe_rec_mode),
        .result(fpe_rec16_res), .fflags(fpe_rec16_fl));
    aq_rvv_fp_recip7 #(.EXP_W(8), .FRAC_W(23)) u_frec32(
        .a_fp(fpe_a_el[31:0]), .rm(frm_r), .mode(fpe_rec_mode),
        .result(fpe_rec32_res), .fflags(fpe_rec32_fl));
    aq_rvv_fp_recip7 #(.EXP_W(11), .FRAC_W(52)) u_frec64(
        .a_fp(fpe_a_el), .rm(frm_r), .mode(fpe_rec_mode),
        .result(fpe_rec64_res), .fflags(fpe_rec64_fl));

    wire [9:0] fpe_cls16, fpe_cls32, fpe_cls64;
    aq_rvv_fp_class #(.EXP_W(5), .FRAC_W(10)) u_fcls16(
        .a_fp(fpe_a_el[15:0]), .cls(fpe_cls16));
    aq_rvv_fp_class #(.EXP_W(8), .FRAC_W(23)) u_fcls32(
        .a_fp(fpe_a_el[31:0]), .cls(fpe_cls32));
    aq_rvv_fp_class #(.EXP_W(11), .FRAC_W(52)) u_fcls64(
        .a_fp(fpe_a_el), .cls(fpe_cls64));

    // Sign injection: op 0/j, 1/jn, 2/jx; never raises flags.
    wire [1:0] fpe_sgnj_op = (op8_r == `RVV_FPU_SGNJ)  ? 2'd0 :
                             (op8_r == `RVV_FPU_SGNJN) ? 2'd1 : 2'd2;
    wire [15:0] fpe_sgnj16_res;
    wire [31:0] fpe_sgnj32_res;
    wire [63:0] fpe_sgnj64_res;
    aq_rvv_fp_sgnj #(.W(16)) u_fsgnj16(
        .a_fp(fpe_a_el[15:0]), .b_fp(fpe_b_el[15:0]),
        .op(fpe_sgnj_op), .result(fpe_sgnj16_res));
    aq_rvv_fp_sgnj #(.W(32)) u_fsgnj32(
        .a_fp(fpe_a_el[31:0]), .b_fp(fpe_b_el[31:0]),
        .op(fpe_sgnj_op), .result(fpe_sgnj32_res));
    aq_rvv_fp_sgnj #(.W(64)) u_fsgnj64(
        .a_fp(fpe_a_el), .b_fp(fpe_b_el),
        .op(fpe_sgnj_op), .result(fpe_sgnj64_res));

    wire [63:0] fpe_mm_res_sel =
        (sew_r == 3'd1) ? {48'b0, fpe_mm16_res} :
        (sew_r == 3'd2) ? {32'b0, fpe_mm32_res} : fpe_mm64_res;
    wire fpe_mm_cmp_sel =
        (sew_r == 3'd1) ? fpe_mm16_cmp :
        (sew_r == 3'd2) ? fpe_mm32_cmp : fpe_mm64_cmp;
    wire [4:0] fpe_mm_fl_sel =
        (sew_r == 3'd1) ? fpe_mm16_fl :
        (sew_r == 3'd2) ? fpe_mm32_fl : fpe_mm64_fl;
    wire [63:0] fpe_rec_res_sel =
        (sew_r == 3'd1) ? {48'b0, fpe_rec16_res} :
        (sew_r == 3'd2) ? {32'b0, fpe_rec32_res} : fpe_rec64_res;
    wire [4:0] fpe_rec_fl_sel =
        (sew_r == 3'd1) ? fpe_rec16_fl :
        (sew_r == 3'd2) ? fpe_rec32_fl : fpe_rec64_fl;
    wire [63:0] fpe_cls_res_sel =
        (sew_r == 3'd1) ? {54'b0, fpe_cls16} :
        (sew_r == 3'd2) ? {54'b0, fpe_cls32} : {54'b0, fpe_cls64};
    wire [63:0] fpe_sgnj_res_sel =
        (sew_r == 3'd1) ? {48'b0, fpe_sgnj16_res} :
        (sew_r == 3'd2) ? {32'b0, fpe_sgnj32_res} : fpe_sgnj64_res;
    wire [63:0] fpe_proc_res =
        is_fp_minmax_r ? fpe_mm_res_sel :
        is_fprec_r    ? fpe_rec_res_sel :
        is_fpclass_r  ? fpe_cls_res_sel :
        is_fpsgnj_r   ? fpe_sgnj_res_sel : 64'd0;
    wire [4:0] fpe_proc_fl =
        (is_fp_minmax_r || is_fpcmp_r) ? fpe_mm_fl_sel :
        is_fprec_r                      ? fpe_rec_fl_sel : 5'd0;

    localparam [1:0] FPD_IDLE = 2'd0, FPD_START = 2'd1,
                     FPD_WAIT = 2'd2, FPD_DONE = 2'd3;
    reg [1:0]  fpd_state;
    reg [1:0]  fpd_elem_r;
    reg [63:0] fpd_res_r;
    wire [1:0] fpd_last = (sew_r == 3'd1) ? 2'd3 :
                          (sew_r == 3'd2) ? 2'd1 : 2'd0;
    wire [63:0] fpd_a_el = fp_get_elem(op_a, sew_r, fpd_elem_r);
    wire [63:0] fpd_b_el = fp_get_elem(fp_op_b_v, sew_r, fpd_elem_r);
    wire fpd_is_sqrt = (op8_r == `RVV_FPU_SQRT);
    wire fpd_is_rdiv = (op8_r == `RVV_FPU_RDIV);
    wire [63:0] fpd_num_el = fpd_is_rdiv ? fpd_b_el : fpd_a_el;
    wire [63:0] fpd_den_el = fpd_is_rdiv ? fpd_a_el : fpd_b_el;
    wire [63:0] fpd_lane_a = fpd_is_sqrt ? fpd_a_el : fpd_num_el;
    wire [63:0] fpd_lane_b = fpd_is_sqrt ? 64'd0 : fpd_den_el;
    wire fpd_start = (fpd_state == FPD_START);
    wire fpd_start16 = fpd_start && (sew_r == 3'd1);
    wire fpd_start32 = fpd_start && (sew_r == 3'd2);
    wire fpd_start64 = fpd_start && (sew_r == 3'd3);
    wire [15:0] dv16_result;
    wire [31:0] dv32_result;
    wire [63:0] dv64_result;
    wire [4:0] dv16_flags, dv32_flags, dv64_flags;
    wire dv16_valid, dv32_valid, dv64_valid;
    wire dv16_busy, dv32_busy, dv64_busy;
    wire dv16_ready, dv32_ready, dv64_ready;
    aq_rvv_fp_divsqrt_lane #(.EXP_W(5), .FRAC_W(10)) u_dv16(
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
        .start(fpd_start16), .mode(fpd_is_sqrt), .rm(frm_r),
        .a_fp(fpd_lane_a[15:0]), .b_fp(fpd_lane_b[15:0]),
        .result(dv16_result), .fflags(dv16_flags), .valid(dv16_valid),
        .busy(dv16_busy), .start_ready(dv16_ready));
    aq_rvv_fp_divsqrt_lane #(.EXP_W(8), .FRAC_W(23)) u_dv32(
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
        .start(fpd_start32), .mode(fpd_is_sqrt), .rm(frm_r),
        .a_fp(fpd_lane_a[31:0]), .b_fp(fpd_lane_b[31:0]),
        .result(dv32_result), .fflags(dv32_flags), .valid(dv32_valid),
        .busy(dv32_busy), .start_ready(dv32_ready));
    aq_rvv_fp_divsqrt_lane #(.EXP_W(11), .FRAC_W(52)) u_dv64(
        .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
        .start(fpd_start64), .mode(fpd_is_sqrt), .rm(frm_r),
        .a_fp(fpd_lane_a), .b_fp(fpd_lane_b),
        .result(dv64_result), .fflags(dv64_flags), .valid(dv64_valid),
        .busy(dv64_busy), .start_ready(dv64_ready));
    wire fpd_lane_ready = (sew_r == 3'd1) ? dv16_ready :
                          (sew_r == 3'd2) ? dv32_ready : dv64_ready;
    wire fpd_lane_valid = (sew_r == 3'd1) ? dv16_valid :
                          (sew_r == 3'd2) ? dv32_valid : dv64_valid;
    wire [4:0] fpd_lane_fl = (sew_r == 3'd1) ? dv16_flags :
                             (sew_r == 3'd2) ? dv32_flags : dv64_flags;
    wire [63:0] fpd_proc_res =
        (sew_r == 3'd1) ? {48'b0, dv16_result} :
        (sew_r == 3'd2) ? {32'b0, dv32_result} : dv64_result;
    // ---------------------------------------------------------------
    // Vector FP conversion (2e28): vfcvt (same width), vfwcvt (widen),
    // vfncvt (narrow).  One destination element is converted per cycle
    // through a fixed set of width-pair converter instances, matching the
    // sequential fpe/fpd style.  Widening sources select the low/high half
    // of the SEW beat with q0_bidx[0]; narrowing sources combine the
    // prefetched upper source beat (narrow_b_r) with op_a.
    // ---------------------------------------------------------------
    localparam [1:0] FPF_IDLE = 2'd0, FPF_RUN = 2'd1, FPF_DONE = 2'd2;
    reg  [1:0]  fpf_state;
    reg  [1:0]  fpf_elem_r;
    reg  [63:0] fpf_res_r;

    wire [1:0] fpf_last = is_fpcvt_narrow_r ? ((sew_r == 3'd1) ? 2'd3 : 2'd1) :
                          is_fpcvt_widen_r  ? ((sew_r == 3'd1) ? 2'd1 : 2'd0) :
                                              ((sew_r == 3'd1) ? 2'd3 :
                                               (sew_r == 3'd2) ? 2'd1 : 2'd0);
    wire [2:0] fcvt_dst_eew = is_fpcvt_widen_r ? (sew_r + 3'd1) : sew_r;
    wire [2:0] fcvt_src_eew = is_fpcvt_narrow_r ? (sew_r + 3'd1) : sew_r;

    function [63:0] fp_get_elem128;
        input [127:0] beat;
        input [2:0]   s;
        input [1:0]   idx;
        begin
            case (s)
            3'd2: case (idx)
                  2'd0: fp_get_elem128 = {32'b0, beat[31:0]};
                  2'd1: fp_get_elem128 = {32'b0, beat[63:32]};
                  2'd2: fp_get_elem128 = {32'b0, beat[95:64]};
                  default: fp_get_elem128 = {32'b0, beat[127:96]};
                  endcase
            default: fp_get_elem128 = idx[0] ? beat[127:64] : beat[63:0];
            endcase
        end
    endfunction

    wire [1:0] fcvt_wbase = q0_bidx[0] ?
                            ((sew_r == 3'd1) ? 2'd2 : 2'd1) : 2'd0;
    wire [63:0] fcvt_src_same = fp_get_elem(op_a, sew_r, fpf_elem_r);
    wire [63:0] fcvt_src_widen = fp_get_elem(op_a, sew_r,
                                             fcvt_wbase + fpf_elem_r);
    wire [63:0] fcvt_src_narrow = fp_get_elem128({narrow_b_r, op_a},
                                                 fcvt_src_eew, fpf_elem_r);
    wire [63:0] fpf_src = is_fpcvt_narrow_r ? fcvt_src_narrow :
                          is_fpcvt_widen_r  ? fcvt_src_widen : fcvt_src_same;

    wire fcvt_fp2int_r = (op8_r == `RVV_FPU_VFCVTXUFV) ||
                         (op8_r == `RVV_FPU_VFCVTXFV) ||
                         (op8_r == `RVV_FPU_VFCVTRTZXUFV) ||
                         (op8_r == `RVV_FPU_VFCVTRTZXFV) ||
                         (op8_r == `RVV_FPU_VFWCVTXUFV) ||
                         (op8_r == `RVV_FPU_VFWCVTXFV) ||
                         (op8_r == `RVV_FPU_VFWCVTRTZXUFV) ||
                         (op8_r == `RVV_FPU_VFWCVTRTZXFV) ||
                         (op8_r == `RVV_FPU_VFNCVTXUFW) ||
                         (op8_r == `RVV_FPU_VFNCVTXFW) ||
                         (op8_r == `RVV_FPU_VFNCVTRTZXUFW) ||
                         (op8_r == `RVV_FPU_VFNCVTRTZXFW);
    wire fcvt_int2fp_r = (op8_r == `RVV_FPU_VFCVTFXUV) ||
                         (op8_r == `RVV_FPU_VFCVTFXV) ||
                         (op8_r == `RVV_FPU_VFWCVTFXUV) ||
                         (op8_r == `RVV_FPU_VFWCVTFXV) ||
                         (op8_r == `RVV_FPU_VFNCVTFXUW) ||
                         (op8_r == `RVV_FPU_VFNCVTFXW);
    wire fcvt_fp2fp_r  = (op8_r == `RVV_FPU_VFWCVTFFV) ||
                         (op8_r == `RVV_FPU_VFNCVTFFW) ||
                         (op8_r == `RVV_FPU_VFNCVTRODFFW);
    wire fcvt_rtz_r    = (op8_r == `RVV_FPU_VFCVTRTZXUFV) ||
                         (op8_r == `RVV_FPU_VFCVTRTZXFV) ||
                         (op8_r == `RVV_FPU_VFWCVTRTZXUFV) ||
                         (op8_r == `RVV_FPU_VFWCVTRTZXFV) ||
                         (op8_r == `RVV_FPU_VFNCVTRTZXUFW) ||
                         (op8_r == `RVV_FPU_VFNCVTRTZXFW);
    wire fcvt_rod_r    = (op8_r == `RVV_FPU_VFNCVTRODFFW);
    wire fcvt_fp2int_s = (op8_r == `RVV_FPU_VFCVTXFV) ||
                         (op8_r == `RVV_FPU_VFCVTRTZXFV) ||
                         (op8_r == `RVV_FPU_VFWCVTXFV) ||
                         (op8_r == `RVV_FPU_VFWCVTRTZXFV) ||
                         (op8_r == `RVV_FPU_VFNCVTXFW) ||
                         (op8_r == `RVV_FPU_VFNCVTRTZXFW);
    wire fcvt_int2fp_s = (op8_r == `RVV_FPU_VFCVTFXV) ||
                         (op8_r == `RVV_FPU_VFWCVTFXV) ||
                         (op8_r == `RVV_FPU_VFNCVTFXW);
    wire [2:0] fcvt_rm = fcvt_rtz_r ? 3'b001 : frm_r;

    // ---------------------------------------------------------------
    // FP -> integer and integer -> FP conversions (2e28) share one
    // converter each.  The seven instruction shapes of the
    // vfcvt/vfwcvt/vfncvt family map onto a (source, destination) pair:
    //
    //   shape    sew=16           sew=32           sew=64
    //   same     FP16 -> INT16    FP32 -> INT32    FP64 -> INT64
    //   widen    FP16 -> INT32    FP32 -> INT64    -
    //   narrow   FP32 -> INT16    FP64 -> INT32    -
    //
    // The source index is the source element format (FP16/FP32/FP64 for
    // FP->INT, SW16/SW32/SW64 for INT->FP) and the destination index is
    // the destination element width (INT16/INT32/INT64 for FP->INT,
    // FP16/FP32/FP64 for INT->FP).  Both tables are the same, so one
    // pair of indices drives both converters.
    // ---------------------------------------------------------------
    wire [1:0] fcvt_src_idx =
        is_fpcvt_same_r   ? (sew_r == 3'd1 ? 2'd0 :
                             (sew_r == 3'd2 ? 2'd1 : 2'd2)) :
        is_fpcvt_widen_r  ? (sew_r == 3'd1 ? 2'd0 : 2'd1) :
                            (sew_r == 3'd1 ? 2'd1 : 2'd2);   // narrow
    wire [1:0] fcvt_dst_idx =
        is_fpcvt_same_r   ? (sew_r == 3'd1 ? 2'd0 :
                             (sew_r == 3'd2 ? 2'd1 : 2'd2)) :
        is_fpcvt_widen_r  ? (sew_r == 3'd1 ? 2'd1 : 2'd2) :
                            (sew_r == 3'd1 ? 2'd0 : 2'd1);   // narrow

    // FP -> integer: one shared core (format-independent) plus the
    // three destination-width clips.
    wire [63:0] f2i_res;
    wire [4:0]  f2i_fl;
    aq_rvv_fp_fp2int_shared u_f2i(
        .src(fpf_src), .is_signed(fcvt_fp2int_s), .rm(fcvt_rm),
        .src_sel(fcvt_src_idx), .dst_sel(fcvt_dst_idx),
        .result(f2i_res), .fflags(f2i_fl));

    // integer -> FP: one shared normalizer (widest precision) plus the
    // three destination-format packs.
    wire [63:0] i2f_res;
    wire [4:0]  i2f_fl;
    aq_rvv_fp_int2fp_shared u_i2f(
        .src(fpf_src), .is_signed(fcvt_int2fp_s), .rm(fcvt_rm),
        .src_sel(fcvt_src_idx), .dst_sel(fcvt_dst_idx),
        .result(i2f_res), .fflags(i2f_fl));

    // FP -> FP widening (exact) and narrowing (rounded / round-to-odd).
    wire [31:0] fpf_w16_32;
    wire [63:0] fpf_w32_64;
    wire fpf_w16_snan, fpf_w32_snan;
    aq_rvv_fp_widen_prep #(.EXP_W(5), .FRAC_W(10),
                          .WEXP_W(8), .WFRAC_W(23)) u_fpf_w16_32(
        .a_narrow(fpf_src[15:0]), .a_wide(fpf_w16_32), .sig(),
        .exp_adj(), .sign(), .is_zero(), .is_sub(), .is_inf(), .is_nan(),
        .is_snan(fpf_w16_snan));
    aq_rvv_fp_widen_prep #(.EXP_W(8), .FRAC_W(23),
                          .WEXP_W(11), .WFRAC_W(52)) u_fpf_w32_64(
        .a_narrow(fpf_src[31:0]), .a_wide(fpf_w32_64), .sig(),
        .exp_adj(), .sign(), .is_zero(), .is_sub(), .is_inf(), .is_nan(),
        .is_snan(fpf_w32_snan));
    wire [15:0] fpf_n32_16;
    wire [31:0] fpf_n64_32;
    wire [4:0] fpf_n32_16_fl, fpf_n64_32_fl;
    aq_rvv_fp_narrow #(.EW_S(8), .FR_S(23), .EW_D(5), .FR_D(10)) u_fpf_n32_16(
        .a_fp(fpf_src[31:0]), .rm(frm_r), .rod(fcvt_rod_r),
        .result(fpf_n32_16), .fflags(fpf_n32_16_fl));
    aq_rvv_fp_narrow #(.EW_S(11), .FR_S(52), .EW_D(8), .FR_D(23)) u_fpf_n64_32(
        .a_fp(fpf_src[63:0]), .rm(frm_r), .rod(fcvt_rod_r),
        .result(fpf_n64_32), .fflags(fpf_n64_32_fl));

    reg [63:0] fpf_cvt_res;
    reg [4:0]  fpf_cvt_fl;
    always @(*) begin
        fpf_cvt_res = 64'd0;
        fpf_cvt_fl  = 5'd0;
        if (fcvt_fp2int_r) begin
            fpf_cvt_res = f2i_res; fpf_cvt_fl = f2i_fl;
        end else if (fcvt_int2fp_r) begin
            fpf_cvt_res = i2f_res; fpf_cvt_fl = i2f_fl;
        end else if (fcvt_fp2fp_r) begin
            if (is_fpcvt_widen_r) begin
                if (sew_r == 3'd1) begin
                    fpf_cvt_res = {32'b0, fpf_w16_32};
                    fpf_cvt_fl  = {fpf_w16_snan, 4'b0};
                end else begin
                    fpf_cvt_res = fpf_w32_64;
                    fpf_cvt_fl  = {fpf_w32_snan, 4'b0};
                end
            end else begin
                if (sew_r == 3'd1) begin
                    fpf_cvt_res = {48'b0, fpf_n32_16};
                    fpf_cvt_fl  = fpf_n32_16_fl;
                end else begin
                    fpf_cvt_res = {32'b0, fpf_n64_32};
                    fpf_cvt_fl  = fpf_n64_32_fl;
                end
            end
        end
    end

    wire [63:0] fp_res_beat = is_fpcomb_r ? fpe_res_r :
                              is_fpdivsqrt_r ? fpd_res_r :
                              is_fpcvt_r ? fpf_res_r : fp_fma_res_beat;

    // ---------------------------------------------------------------
    // MDU request/response path
    // ---------------------------------------------------------------
    // Keep the collector's oldest operands and descriptor until MDU
    // writeback.  Request acceptance alone never advances the beat.
    wire exec_req = (state == 1'b1) && (q_count != 2'd0) && q0_issued &&
                    col_op_valid && is_mdu_1r_r && !mdu_pending && !flush;
    wire vsmul_head = (state == 1'b1) && (q_count != 2'd0) && q0_issued &&
                      col_op_valid && is_vsmul_r && !flush;
    wire sm_req_valid = vsmul_head &&
                        ((sm_state == SM_IDLE) || (sm_state == SM_HIGH_REQ));
    wire exec_ready, exec_valid;
    wire [63:0] exec_data;
    wire sm_accept = sm_req_valid && exec_ready;
    wire [63:0] mdu_b = alu_src1;
    wire [3:0] mdu_ip_op = is_vsmul_r ?
                              ((sm_state == SM_HIGH_REQ) ? 4'd2 : 4'd0) :
                           is_wmdu_r ? wmdu_op(op_r[6:0]) : op_r[3:0];
    wire [2:0] mdu_ip_sew = is_wmdu_r ? {q0_bidx[0], sew_r[1:0]} : sew_r;
    wire [63:0] mdu_ip_a = op_a;
    wire [63:0] mdu_ip_b = mdu_b;
    wire [63:0] mdu_ip_c = op_c;
    wire mdu_ip_valid = exec_req || sm_req_valid;
    wire mdu_resp_ready_i = is_vsmul_r ?
        (vsmul_head && ((sm_state == SM_LOW_WAIT) ||
                        (sm_state == SM_HIGH_WAIT))) :
        ((state == 1'b1) && mdu_pending && !flush);

    assign mdu_req_valid = EXTERNAL_MDU ? mdu_ip_valid : 1'b0;
    assign mdu_req_op    = mdu_ip_op;
    assign mdu_req_sew   = mdu_ip_sew;
    assign mdu_req_a     = mdu_ip_a;
    assign mdu_req_b     = mdu_ip_b;
    assign mdu_req_c     = mdu_ip_c;
    assign mdu_resp_ready = EXTERNAL_MDU ? mdu_resp_ready_i : 1'b0;
    generate
        if (EXTERNAL_MDU) begin : g_shared_mdu
            assign exec_ready = mdu_req_ready;
            assign exec_valid = mdu_resp_valid;
            assign exec_data  = mdu_resp_data;
        end else begin : g_local_mdu
            // Standalone/local vector MDU path: the shared raw product
            // kernel sits beside int_mdu exactly as in aq_rvv_shared_mdu.
            wire         lp_req_valid, lp_req_ready;
            wire [2:0]   lp_req_mode;
            wire         lp_req_signed_a, lp_req_signed_b;
            wire [63:0]  lp_req_a, lp_req_b;
            wire         lp_resp_valid, lp_resp_ready;
            wire [127:0] lp_resp_prod;
            wire         lp_c2_req_ready, lp_c2_resp_valid;
            assign vf_req_ready_i  = lp_c2_req_ready;
            assign vf_resp_valid_i = lp_c2_resp_valid;
            assign vf_resp_prod_i  = lp_resp_prod;
            aq_rvv_prod_kernel #(.TAG_W(4)) u_prod(
                .rvv_clk            (rvv_clk),
                .cpurst_b           (cpurst_b),
                .flush              (flush),
                .c0_req_valid       (lp_req_valid),
                .c0_req_ready       (lp_req_ready),
                .c0_req_mode        (lp_req_mode),
                .c0_req_signed_a    (lp_req_signed_a),
                .c0_req_signed_b    (lp_req_signed_b),
                .c0_req_a           (lp_req_a),
                .c0_req_b           (lp_req_b),
                .c0_req_tag         (4'd0),
                .c0_req_flushable   (1'b1),
                .c0_resp_valid      (lp_resp_valid),
                .c0_resp_ready      (lp_resp_ready),
                .c1_req_valid       (1'b0),
                .c1_req_ready       (),
                .c1_req_mode        (3'd0),
                .c1_req_signed_a    (1'b0),
                .c1_req_signed_b    (1'b0),
                .c1_req_a           (64'd0),
                .c1_req_b           (64'd0),
                .c1_req_tag         (4'd0),
                .c1_req_flushable   (1'b0),
                .c1_resp_valid      (),
                .c1_resp_ready      (1'b0),
                .c2_req_valid       (vf_req_valid),
                .c2_req_ready       (lp_c2_req_ready),
                .c2_req_mode        (vf_req_mode),
                .c2_req_signed_a    (1'b0),
                .c2_req_signed_b    (1'b0),
                .c2_req_a           (vf_req_a),
                .c2_req_b           (vf_req_b),
                .c2_req_tag         (4'd0),
                .c2_req_flushable   (1'b1),
                .c2_resp_valid      (lp_c2_resp_valid),
                .c2_resp_ready      (vf_resp_ready),
                .resp_prod          (lp_resp_prod),
                .resp_mode          (),
                .resp_tag           ()
            );
            aq_rvv_int_mdu mdu(
                .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
                .req_valid(mdu_ip_valid), .req_ready(exec_ready),
                .req_op(mdu_ip_op), .req_sew(mdu_ip_sew),
                .req_a(mdu_ip_a), .req_b(mdu_ip_b), .req_c(mdu_ip_c),
                .prod_req_valid(lp_req_valid),
                .prod_req_ready(lp_req_ready),
                .prod_req_mode(lp_req_mode),
                .prod_req_signed_a(lp_req_signed_a),
                .prod_req_signed_b(lp_req_signed_b),
                .prod_req_a(lp_req_a),
                .prod_req_b(lp_req_b),
                .prod_resp_valid(lp_resp_valid),
                .prod_resp_ready(lp_resp_ready),
                .prod_resp_prod(lp_resp_prod),
                .resp_valid(exec_valid), .resp_ready(mdu_resp_ready_i),
                .resp_data(exec_data));
        end
    endgenerate

    function [63:0] merge_beat;
        input [2:0] s; input [7:0] act; input [63:0] nv, ov;
        integer i;
        begin
            merge_beat = ov;
            case (s)
            3'd0: for (i=0;i<8;i=i+1) if (act[i]) merge_beat[i*8 +:8]  = nv[i*8 +:8];
            3'd1: for (i=0;i<4;i=i+1) if (act[i]) merge_beat[i*16 +:16] = nv[i*16 +:16];
            3'd2: for (i=0;i<2;i=i+1) if (act[i]) merge_beat[i*32 +:32] = nv[i*32 +:32];
            default: if (act[0]) merge_beat = nv;
            endcase
        end
    endfunction
    function [63:0] merge_mask;
        input [63:0] old; input [7:0] cm; input [5:0] sh; input [7:0] act;
        integer i;
        begin
            merge_mask = old;
            for (i=0;i<8;i=i+1)
                if (((sh+i) < 64) && act[i]) merge_mask[sh+i] = cm[i];
        end
    endfunction
    // Result selection: legacy MDU and pure widening multiply read the
    // MDU response directly; narrowing reads the beat converter's packed
    // destination beat; everything else comes from the lane.
    wire [63:0] res_data = is_fpu_r ? fp_res_beat :
                           is_wmul_r ? exec_data :
                           is_narrow_r ? conv_n_dst_data :
                           is_old_mdu_r ? exec_data : alu_result;
    wire [2:0] merge_eew = (is_a3_r || is_fpu_r || is_fpmv_r || is_fpmerge_r ||
                            is_vmvnr_r || is_s2v_r)
                           ? vd_eew_r : sew_r;

    // Scalar-destination element extraction (vmv.x.s / vfmv.f.s).  The
    // source is element 0 of op_a at the instruction SEW; vmv.x.s sign
    // extends to XLEN, vfmv.f.s copies the raw bits and NaN-boxes to FLEN
    // for SEW<64 (qemu-verified, same box rule as scalar FP).
    function [63:0] sext_elem0;
        input [63:0] v;
        input [2:0] s;
        begin
            case (s)
            3'd0: sext_elem0 = {{56{v[7]}},  v[7:0]};
            3'd1: sext_elem0 = {{48{v[15]}}, v[15:0]};
            3'd2: sext_elem0 = {{32{v[31]}}, v[31:0]};
            default: sext_elem0 = v;
            endcase
        end
    endfunction
    function [63:0] box_fp_elem0;
        input [63:0] v;
        input [2:0] s;
        begin
            case (s)
            3'd1: box_fp_elem0 = {48'hffff_ffff_ffff, v[15:0]};
            3'd2: box_fp_elem0 = {32'hffff_ffff, v[31:0]};
            default: box_fp_elem0 = v;
            endcase
        end
    endfunction
    wire [63:0] scalar_src_data = is_fpmvfs_r ? box_fp_elem0(op_a, sew_r)
                                              : sext_elem0(op_a, sew_r);
    // Merge writes every body element (v0=1 selects vs1, v0=0 selects vs2),
    // so its write mask is body, not active; move uses active (== body for
    // its vm=1 encoding).  Mask-logical writes a full 64-bit word with tail
    // and vstart bits preserved from old vd.
    wire [63:0] merged = is_merge_r
                         ? merge_beat(sew_r, q0_body, res_data, op_c)
                         : merge_beat(merge_eew, q0_active, res_data, op_c);
    wire [7:0] cmp_mask_eff = is_fpcmp_r ? fpe_cmp_r : alu_cmp_mask;
    wire [63:0] merged_mask = merge_mask(op_c, cmp_mask_eff, q0_mshift, q0_active);
    wire [63:0] merged_masklog = (op_c & ~q0_m64) | (res_data & q0_m64);
    wire [63:0] write_data  = is_cmp_r ? merged_mask :
                              is_masklog_r ? merged_masklog : merged;

    wire [1:0] wbank;
    wire [ROW_W-1:0] wrow;
    aq_rvv_math_rf_map #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W)) wmap(
        .is_fp(q0_wfp), .reg_id(q0_wreg), .beat(q0_wbeat),
        .bank(wbank), .row(wrow));

    wire        vrf_we_en = pop && !flush && !is_scalar_dst_r;
    wire [3:0] eng_we = vrf_we_en ? (4'b0001 << wbank) : 4'b0000;
    wire [4*ROW_W-1:0] eng_wr_row = ({{(4*ROW_W-ROW_W){1'b0}}, wrow} << (wbank*ROW_W));
    assign rf_wr_data = (state == 1'b1)
        ? (is_special_r ? sp_wr_data_bus
                        : ({192'b0, write_data} << (wbank*64))) : ext_wr_data;
    assign rf_we = (state == 1'b1)
        ? (is_special_r ? sp_wr_en : eng_we) : ext_we;
    assign rf_wr_row = (state == 1'b1)
        ? (is_special_r ? sp_wr_rows : eng_wr_row) : ext_wr_row;
    assign rf_rd_en = (state == 1'b1)
        ? (is_special_r ? sp_rd_en : col_rd_en) : ext_rd_en;
    assign rf_rd_row = (state == 1'b1)
        ? (is_special_r ? sp_rd_rows : col_rd_row) : ext_rd_row;
    assign ext_rd_data = rf_rd_data;

    wire sp_wr_use = is_special_r && sp_wr_valid && !flush;
    assign v0_we = (state == 1'b1)
        ? (is_special_r ? (sp_wr_valid && (sp_wr_reg == 5'd0))
                        : (vrf_we_en && !q0_wfp && (q0_wreg == 5'd0)))
        : ext_v0_we;
    assign v0_wr_beat = (state == 1'b1)
        ? (is_special_r ? sp_wr_beat[BEAT_W-1:0] : q0_wbeat[BEAT_W-1:0])
        : ext_v0_beat[BEAT_W-1:0];
    assign v0_wr_data = (state == 1'b1)
        ? (is_special_r ? sp_wr_data : write_data) : ext_v0_data;

    // ---------------------------------------------------------------
    // queue pop/push and next state
    // ---------------------------------------------------------------
    wire base_pop_ok = (state == 1'b1) && !is_special_r &&
                       (q_count != 2'd0) && q0_issued &&
                       col_op_valid && !flush;
    wire fma_pop_ok = !is_fp_fma_r ||
                      (fp_e16 ? (fp_state == FP_WB2) : (fp_state == FP_WB1));
    wire fpc_pop_ok = !is_fpcomb_r || (fpe_state == FPE_DONE);
    wire fpd_pop_ok = !is_fpdivsqrt_r || (fpd_state == FPD_DONE);
    wire fpf_pop_ok = !is_fpcvt_r || (fpf_state == FPF_DONE);
    wire fp_pop_ok  = fma_pop_ok && fpc_pop_ok && fpd_pop_ok && fpf_pop_ok;
    wire mdu_pop_ok = is_vsmul_r ? (sm_state == SM_DONE) :
                      is_mdu_1r_r ? (mdu_pending && exec_valid) : 1'b1;
    wire narrow_pop_ok = is_narrow_r ?
                         ((nf_state == NF_WAIT) && conv_n_dst_valid) : 1'b1;
    wire conv_pop_ok = (!is_widen_alu_r) || (ca_ok && cb_ok);
    assign pop = base_pop_ok && mdu_pop_ok && narrow_pop_ok && conv_pop_ok && fp_pop_ok;
    assign conv_n_dst_ready = pop && is_narrow_r;

    // Unified tagged writeback record: the destination descriptor and beat
    // tag travel together with the result.  The collector receives the same
    // record and forwards it into any operand that has not read this row yet.
    assign wb_valid = sp_wr_use || (pop && !flush && !is_scalar_dst_r);
    assign wb_tag   = is_special_r ? tag_r : col_op_tag;
    assign wb_desc  = is_special_r
                      ? `RVV_WB_DESC(1'b0, sp_wr_reg, sp_wr_beat, vd_eew_r, vd_emul_r)
                      : q0_wdesc;
    assign wb_data  = is_special_r ? sp_wr_data : write_data;
    wire [1:0] free_after_pop = q_count - pop;
    // A3 beats serialize through one entry: the conversion stream, narrow
    // prefetch and multi-response MDU controls all own one head beat at a
    // time.  Legacy same-width ops keep the two-entry prefetch path.
    wire push_ok = (state == 1'b1) && !is_special_r && bs_beat_vld &&
                   !all_issued && !done_r &&
                   ((is_a3_r || is_fpu_r) ? ((q_count == 2'd0) && !pop) :
                    ((free_after_pop < 2'd2) &&
                     (!(is_cmp_r || is_masklog_r) || (free_after_pop == 2'd0))));
    wire push = push_ok;
    assign beat_ack = is_special_r ? sp_beat_ack : push;

    reg [QW-1:0] n0, n1;
    reg n0i, n1i;
    reg [1:0] ncount;
    integer qi;
    always @(*) begin
        n0 = q0; n1 = q1; n0i = q0_issued; n1i = q1_issued;
        ncount = q_count;
        if (pop) begin
            if (q_count == 2'd2) begin
                n0 = q1; n0i = q1_issued;
                if (push) begin n1 = new_q; n1i = 1'b0; end
                else begin n1 = {QW{1'b0}}; n1i = 1'b0; end
            end else begin
                if (push) begin n0 = new_q; n0i = 1'b0; end
                else begin n0 = {QW{1'b0}}; n0i = 1'b0; end
                n1 = {QW{1'b0}}; n1i = 1'b0;
            end
        end else begin
            n0 = q0; n0i = q0_issued;
            if (q_count == 2'd2) begin n1 = q1; n1i = q1_issued; end
            else if (q_count == 2'd1) begin
                if (push) begin n1 = new_q; n1i = 1'b0; end
                else begin n1 = {QW{1'b0}}; n1i = 1'b0; end
            end else if (push) begin
                n0 = new_q; n0i = 1'b0;
                n1 = {QW{1'b0}}; n1i = 1'b0;
            end else begin
                n0 = {QW{1'b0}}; n0i = 1'b0;
                n1 = {QW{1'b0}}; n1i = 1'b0;
            end
        end
        ncount = q_count - pop + push;
        // collector request acceptance in a no-pop cycle
        if (!pop && col_req_valid && col_req_ready && !col_req_is_pref) begin
            if (req_sel0) n0i = 1'b1;
            else if (req_sel1) n1i = 1'b1;
        end
    end

    wire normal_finish = (state == 1'b1) && all_issued &&
                         ((q_count - pop) == 2'd0) && !push;
    wire finish = is_special_r ? sp_done : normal_finish;

    // vcpop.m / vfirst.m reduce the whole mask register as two 64-bit mask
    // words.  q0_m64 is the beat's active 64-bit mask (body bits [0,vl) and,
    // when vm=0, the v0 mask word); op_a is the raw vs2 mask word.
    wire [63:0] mask_bits = op_a & q0_m64;
    wire [63:0] mask_net_pinc, mask_net_pprev;
    wire [7:0]  mask_pop;
    wire [6:0]  mask_ctz;
    wire        mask_ctz_valid;
    aq_rvv_mask64 u_masknet (
        .x(mask_bits), .prefix_inc(mask_net_pinc),
        .prefix_prev(mask_net_pprev), .pop(mask_pop),
        .ctz(mask_ctz), .ctz_valid(mask_ctz_valid));
    wire        first_hit_now = pop && is_vfirstm_r && !first_found_r &&
                                (|mask_bits);
    wire [7:0]  maskcnt_final = maskcnt_r +
                                ((pop && is_vcpopm_r) ? mask_pop : 8'd0);
    wire        first_final_found = first_found_r || first_hit_now;
    wire [6:0]  first_final_idx = first_found_r ? first_idx_r :
                                  {q0_bidx[0], mask_ctz[5:0]};

    // vxsat is a sticky architectural bit: the instruction contributes one
    // event, not one per saturating element and not one per beat.  The
    // accumulator is cleared when the instruction starts and reported with
    // done, so a flushed instruction updates nothing.
    reg  sat_seen;
    wire sat_commit = is_narrow_r ? (nsat_a_r | nsat_b_r) : alu_sat;
    assign vxsat_set = done_r && sat_seen;

    // fflags mirror the vxsat contract: one sticky 5-bit accumulation per
    // FP instruction, reported once with done.  fp_inst_r remembers the
    // instruction carried FP work so integer ops report nothing.
    reg        fp_inst_r;
    assign fflags_set  = done_r && fp_inst_r;
    assign fflags_data = fp_flags_acc;

    // per-element flag gating: masked-off/tail lanes raise no flags.
    // element-indexed q0_active: e16 elem k -> bit k, e32 elem k -> bit k.
    // Widen-prep canonicalizes narrow NaNs, so restore the narrow sNaN NV
    // into the element flag word before gating.
    // .wv/.wf add/sub takes vs2 already wide, so wpb prep is not a real
    // operand there and must not leak sNaN into the flag OR.
    wire wpb_snan_used = !is_fpwaddsub_w_r;
    wire [4:0] fl32_0_eff = fl32_0 | (fp_w16 ? {wpa0_snan | (wpb_snan_used & wpb0_snan), 4'b0} : 5'b0);
    wire [4:0] fl32_1_eff = fl32_1 | (fp_w16 ? {wpa1_snan | (wpb_snan_used & wpb1_snan), 4'b0} : 5'b0);
    wire [4:0] fl64_eff   = fl64_c | (fp_w32 ? {wpa64_snan | (wpb_snan_used & wpb64_snan), 4'b0} : 5'b0);
    wire       fp_act0e16 = q0_active[fp_pair2 ? 2 : 0];
    wire       fp_act1e16 = q0_active[fp_pair2 ? 3 : 1];
    wire [4:0] fp_fl16_pair = ({5{fp_act0e16}} & fl16_0) | ({5{fp_act1e16}} & fl16_1);
    wire [4:0] fp_fl32_pair = ({5{q0_active[0]}} & fl32_0_eff) | ({5{q0_active[1]}} & fl32_1_eff);
    wire [4:0] fp_fl64_one  = {5{q0_active[0]}} & fl64_eff;
    wire [4:0] fp_fl_gated  = fp_e64 ? fp_fl64_one :
                              fp_e32 ? fp_fl32_pair : fp_fl16_pair;
    assign start_ready = (state == 1'b0) && bs_start_ready && res_issue_ok;
    assign busy = (state == 1'b1) || bs_busy;
    assign done = done_r;
    assign scalar_wb_vld  = scalar_wb_vld_r;
    assign scalar_wb_fp   = scalar_wb_fp_r;
    assign scalar_wb_reg  = scalar_wb_reg_r;
    assign scalar_wb_data = scalar_wb_data_r;
    assign exc = exc_r;
    assign exc_code = exc_code_r;

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            state <= 1'b0; q_count <= 2'd0; q0 <= {QW{1'b0}}; q1 <= {QW{1'b0}};
            q0_issued <= 1'b0; q1_issued <= 1'b0; all_issued <= 1'b0;
            done_r <= 1'b0; exc_r <= 1'b0; exc_code_r <= 2'd0;
            sat_seen <= 1'b0;
            op8_r <= 8'd0; sew_r <= 3'd0; is_cmp_r <= 1'b0; vxrm_r <= 2'd0;
            vd_eew_r <= 3'd0; vd_emul_r <= 3'd0;
            vs2_eew_r <= 3'd0; vs2_emul_r <= 3'd0;
            vs1_eew_r <= 3'd0; vs1_emul_r <= 3'd0;
            scalar_en_r <= 1'b0; scalar_r <= 64'b0; vm_r <= 1'b1; vd_r <= 5'd0;
            scalar_wb_vld_r <= 1'b0; scalar_wb_fp_r <= 1'b0;
            scalar_wb_reg_r <= 5'd0; scalar_wb_data_r <= 64'b0;
            maskcnt_r <= 8'd0; first_found_r <= 1'b0; first_idx_r <= 7'd0;
            mdu_pending <= 1'b0;
            tag_r <= {TAG_W{1'b0}};
            npref_done <= 1'b0; pref_sent <= 1'b0; narrow_b_r <= 64'b0;
            ca_cnt <= 4'd0; cb_cnt <= 4'd0; ca_phase <= 3'd0; cb_phase <= 3'd0;
            nf_state <= NF_IDLE; nsat_a_r <= 1'b0; nsat_b_r <= 1'b0;
            sm_state <= SM_IDLE; sm_low_r <= 64'b0; sm_high_r <= 64'b0;
            fp_state <= FP_IDLE; fp_prod_r <= 128'b0; fp_res01_r <= 64'b0;
            fp_flags_acc <= 5'b0; fp_inst_r <= 1'b0;
            fpe_state <= FPE_IDLE; fpe_elem_r <= 2'd0;
            fpe_res_r <= 64'd0; fpe_cmp_r <= 8'd0;
            fpd_state <= FPD_IDLE; fpd_elem_r <= 2'd0; fpd_res_r <= 64'd0;
            fpf_state <= FPF_IDLE; fpf_elem_r <= 2'd0; fpf_res_r <= 64'd0;
            frm_r <= 3'd0;
        end else if (flush) begin
            state <= 1'b0; q_count <= 2'd0; q0 <= {QW{1'b0}}; q1 <= {QW{1'b0}};
            q0_issued <= 1'b0; q1_issued <= 1'b0; all_issued <= 1'b0;
            done_r <= 1'b0; exc_r <= 1'b0; exc_code_r <= 2'd0;
            sat_seen <= 1'b0;
            mdu_pending <= 1'b0;
            maskcnt_r <= 8'd0; first_found_r <= 1'b0; first_idx_r <= 7'd0;
            tag_r <= {TAG_W{1'b0}};
            npref_done <= 1'b0; pref_sent <= 1'b0; narrow_b_r <= 64'b0;
            ca_cnt <= 4'd0; cb_cnt <= 4'd0; ca_phase <= 3'd0; cb_phase <= 3'd0;
            nf_state <= NF_IDLE; nsat_a_r <= 1'b0; nsat_b_r <= 1'b0;
            sm_state <= SM_IDLE; sm_low_r <= 64'b0; sm_high_r <= 64'b0;
            fp_state <= FP_IDLE; fp_prod_r <= 128'b0; fp_res01_r <= 64'b0;
            fp_flags_acc <= 5'b0; fp_inst_r <= 1'b0;
            fpe_state <= FPE_IDLE; fpe_elem_r <= 2'd0;
            fpe_res_r <= 64'd0; fpe_cmp_r <= 8'd0;
            fpd_state <= FPD_IDLE; fpd_elem_r <= 2'd0; fpd_res_r <= 64'd0;
            fpf_state <= FPF_IDLE; fpf_elem_r <= 2'd0; fpf_res_r <= 64'd0;
        end else begin
            exc_r <= 1'b0; exc_code_r <= 2'd0;
            done_r <= 1'b0;
            if (exec_req && exec_ready) mdu_pending <= 1'b1;
            else if (pop) mdu_pending <= 1'b0;
            if (push || sp_wr_use)
                tag_r <= tag_r + {{(TAG_W-1){1'b0}}, 1'b1};
            if (state == 1'b0) begin
                if (start) begin
                    if (op_unsupported) begin
                        exc_r <= 1'b1; exc_code_r <= 2'd1;
                    end else if (res_issue_ok) begin
                        state <= 1'b1;
                        op8_r <= op;
                        sew_r <= start_vmvnr ? 3'd0 : sew;
                        is_cmp_r <= is_cmp;
                        vm_r <= bs_vm_in;
                        vd_r <= vd;
                        vxrm_r <= vxrm;
                        vd_eew_r <= bs_vd_eew_in; vd_emul_r <= bs_vd_emul_in;
                        vs2_eew_r <= bs_vs2_eew_in; vs2_emul_r <= bs_vs2_emul_in;
                        vs1_eew_r <= bs_vs1_eew_in; vs1_emul_r <= bs_vs1_emul_in;
                        scalar_en_r <= scalar_en; scalar_r <= scalar;
                        scalar_wb_vld_r <= 1'b0;
                        maskcnt_r <= 8'd0; first_found_r <= 1'b0;
                        first_idx_r <= 7'd0;
                        frm_r <= frm;
                        fp_state <= FP_IDLE; fp_prod_r <= 128'b0;
                        fp_res01_r <= 64'b0;
                        fp_flags_acc <= 5'b0;
                        fpe_state <= FPE_IDLE; fpe_elem_r <= 2'd0;
                        fpe_res_r <= 64'd0; fpe_cmp_r <= 8'd0;
                        fpd_state <= FPD_IDLE; fpd_elem_r <= 2'd0;
                        fpd_res_r <= 64'd0;
                        fpf_state <= FPF_IDLE; fpf_elem_r <= 2'd0;
                        fpf_res_r <= 64'd0;
                        fp_inst_r <= ((op7_in >= `RVV_FPU_MUL) && (op7_in <= `RVV_FPU_WNMSAC)) ||
                                     op_is_fpadd_in || op_is_newfp_in || op_is_fpred_in ||
                                     (op7_in == `RVV_FPU_VFMV) || (op7_in == `RVV_FPU_VFMERGE) ||
                                     (op7_in == OP_FPU_VFMVFS) || (op7_in == OP_FPU_VFMVSF) ||
                                     (op == `RVV_FPU_VFSLIDE1UP) ||
                                     (op == `RVV_FPU_VFSLIDE1DOWN);
                        q_count <= 2'd0; q0 <= {QW{1'b0}}; q1 <= {QW{1'b0}};
                        q0_issued <= 1'b0; q1_issued <= 1'b0;
                        all_issued <= 1'b0;
                        sat_seen <= 1'b0;
                        npref_done <= 1'b0; pref_sent <= 1'b0; narrow_b_r <= 64'b0;
                        ca_cnt <= 4'd0; cb_cnt <= 4'd0; ca_phase <= 3'd0;
                        cb_phase <= 3'd0;
                        nf_state <= NF_IDLE; nsat_a_r <= 1'b0; nsat_b_r <= 1'b0;
                        sm_state <= SM_IDLE; sm_low_r <= 64'b0; sm_high_r <= 64'b0;
                    end else begin
                        exc_r <= 1'b1; exc_code_r <= 2'd3;
                    end
                end
            end else begin
                if (start) begin exc_r <= 1'b1; exc_code_r <= 2'd2; end
                if (bs_done && !is_special_r) all_issued <= 1'b1;
                if (pop && !flush && sat_commit) sat_seen <= 1'b1;
                if (pop && !flush && is_v2s_r) begin
                    scalar_wb_vld_r  <= 1'b1;
                    scalar_wb_fp_r   <= is_fpmvfs_r;
                    scalar_wb_reg_r  <= vd_r;
                    scalar_wb_data_r <= scalar_src_data;
                end
                if (pop && !flush && is_maskcnt_r) begin
                    if (is_vcpopm_r) maskcnt_r <= maskcnt_r + mask_pop;
                    if (first_hit_now) begin
                        first_found_r <= 1'b1;
                        first_idx_r   <= {q0_bidx[0], mask_ctz[5:0]};
                    end
                end
                if (finish && !flush && is_maskcnt_r) begin
                    scalar_wb_vld_r  <= 1'b1;
                    scalar_wb_fp_r   <= 1'b0;
                    scalar_wb_reg_r  <= vd_r;
                    scalar_wb_data_r <= is_vcpopm_r ? {56'b0, maskcnt_final} :
                        (first_final_found ? {57'b0, first_final_idx} :
                                             64'hffff_ffff_ffff_ffff);
                end
                q0 <= n0; q1 <= n1; q0_issued <= n0i; q1_issued <= n1i;
                q_count <= ncount;

                // vector FP kernel/FMA sequence
                if (is_fp_fma_r) begin
                    case (fp_state)
                    FP_IDLE: if (col_op_valid)
                                 fp_state <= is_fpaddsub_any_r ? FP_EVAL1 : FP_REQ;
                    FP_REQ:  if (vf_req_valid && vf_req_ready_i) fp_state <= FP_WAIT;
                    FP_WAIT: if (vf_resp_valid_i && vf_resp_ready) begin
                        fp_prod_r <= vf_resp_prod_i;
                        fp_state  <= FP_EVAL1;
                    end
                    FP_EVAL1: begin
                        // operands enter the pipelined column this cycle;
                        // the wide-adder output registers at the end of it.
                        fp_state <= FP_WB1;
                    end
                    FP_WB1: begin
                        // core stage-2 outputs valid: gated pair-0/1 (or
                        // whole-beat) flags accumulate exactly once here.
                        fp_flags_acc <= fp_flags_acc | fp_fl_gated;
                        if (fp_e16) begin
                            fp_res01_r <= {32'b0, res16_1, res16_0};
                            fp_state   <= FP_EVAL2;
                        end else if (pop) begin
                            fp_state <= FP_IDLE;
                        end
                    end
                    FP_EVAL2: begin
                        // e16 pair 2/3 enters the column (fp_pair2=1).
                        fp_state <= FP_WB2;
                    end
                    FP_WB2: begin
                        fp_flags_acc <= fp_flags_acc | fp_fl_gated;
                        if (pop) fp_state <= FP_IDLE;
                    end
                    default: fp_state <= FP_IDLE;
                    endcase
                end else begin
                    fp_state <= FP_IDLE;
                end

                // element-wise FP min/max/compare/rec7/rsqrt7/class
                if (is_fpcomb_r) begin
                    case (fpe_state)
                    FPE_IDLE: if (fp_head) begin
                        fpe_res_r <= op_c;
                        fpe_cmp_r <= 8'd0;
                        fpe_elem_r <= 2'd0;
                        fpe_state <= FPE_RUN;
                    end
                    FPE_RUN: begin
                        if (q0_active[fpe_elem_r]) begin
                            if (is_fpcmp_r)
                                fpe_cmp_r[fpe_elem_r] <= fpe_mm_cmp_sel;
                            else
                                fpe_res_r <= fp_put_elem(fpe_res_r, sew_r,
                                                         fpe_elem_r, fpe_proc_res);
                            fp_flags_acc <= fp_flags_acc | fpe_proc_fl;
                        end
                        if (fpe_elem_r == fpe_last)
                            fpe_state <= FPE_DONE;
                        else
                            fpe_elem_r <= fpe_elem_r + 2'd1;
                    end
                    FPE_DONE: if (pop) fpe_state <= FPE_IDLE;
                    default: fpe_state <= FPE_IDLE;
                    endcase
                end else begin
                    fpe_state <= FPE_IDLE;
                end

                // element-wise FP divide / sqrt (iterative shared cores)
                if (is_fpdivsqrt_r) begin
                    case (fpd_state)
                    FPD_IDLE: if (fp_head) begin
                        fpd_res_r <= op_c;
                        fpd_elem_r <= 2'd0;
                        fpd_state <= FPD_START;
                    end
                    FPD_START: if (fpd_lane_ready) begin
                        fpd_state <= FPD_WAIT;
                    end
                    FPD_WAIT: if (fpd_lane_valid) begin
                        if (q0_active[fpd_elem_r]) begin
                            fpd_res_r <= fp_put_elem(fpd_res_r, sew_r,
                                                     fpd_elem_r, fpd_proc_res);
                            fp_flags_acc <= fp_flags_acc | fpd_lane_fl;
                        end
                        if (fpd_elem_r == fpd_last)
                            fpd_state <= FPD_DONE;
                        else begin
                            fpd_elem_r <= fpd_elem_r + 2'd1;
                            fpd_state <= FPD_START;
                        end
                    end
                    FPD_DONE: if (pop) fpd_state <= FPD_IDLE;
                    default: fpd_state <= FPD_IDLE;
                    endcase
                end else begin
                    fpd_state <= FPD_IDLE;
                end

                // element-wise FP conversion
                if (is_fpcvt_r) begin
                    case (fpf_state)
                    FPF_IDLE: if (fp_head) begin
                        fpf_res_r <= op_c;
                        fpf_elem_r <= 2'd0;
                        fpf_state <= FPF_RUN;
                    end
                    FPF_RUN: begin
                        if (q0_active[fpf_elem_r]) begin
                            fpf_res_r <= fp_put_elem(fpf_res_r, fcvt_dst_eew,
                                                     fpf_elem_r, fpf_cvt_res);
                            fp_flags_acc <= fp_flags_acc | fpf_cvt_fl;
                        end
                        if (fpf_elem_r == fpf_last)
                            fpf_state <= FPF_DONE;
                        else
                            fpf_elem_r <= fpf_elem_r + 2'd1;
                    end
                    FPF_DONE: if (pop) fpf_state <= FPF_IDLE;
                    default: fpf_state <= FPF_IDLE;
                    endcase
                end else begin
                    fpf_state <= FPF_IDLE;
                end

                if (finish && !flush && is_fp_red_r)
                    fp_flags_acc <= fp_flags_acc | st_fp_red_flags;

                // widening operand gearbox state
                if (is_widen_alu_r) begin
                    if (ca_use) begin
                        if (ca_feed) ca_cnt <= ca_factor;
                        else if (ca_dec) ca_cnt <= ca_cnt - 4'd1;
                        if (ca_dec) ca_phase <= ca_phase_next;
                    end
                    if (cb_use) begin
                        if (cb_feed) cb_cnt <= cb_factor;
                        else if (cb_dec) cb_cnt <= cb_cnt - 4'd1;
                        if (cb_dec) cb_phase <= cb_phase_next;
                    end
                end

                // narrow prefetch and two-step lane/gearbox sequence
                if (is_narrow_r) begin
                    if (pref_req_valid && col_req_ready) pref_sent <= 1'b1;
                    if (pref_grab) begin
                        pref_sent <= 1'b0;
                        npref_done <= 1'b1;
                        narrow_b_r <= op_a;
                    end
                    if (nf_state == NF_IDLE && conv_n_src_valid &&
                        conv_n_src_ready) begin
                        nf_state <= NF_STEPB;
                        nsat_a_r <= alu_sat;
                    end else if (nf_state == NF_STEPB && conv_n_src_valid &&
                                 conv_n_src_ready) begin
                        nf_state <= NF_WAIT;
                        nsat_b_r <= alu_sat;
                    end
                    if (pop) begin
                        nf_state <= NF_IDLE;
                        npref_done <= 1'b0;
                        pref_sent <= 1'b0;
                    end
                end else if (is_fpcvt_narrow_r) begin
                    if (pref_req_valid && col_req_ready) pref_sent <= 1'b1;
                    if (pref_grab) begin
                        pref_sent <= 1'b0;
                        npref_done <= 1'b1;
                        narrow_b_r <= op_a;
                    end
                    if (pop) begin
                        npref_done <= 1'b0;
                        pref_sent <= 1'b0;
                    end
                end

                // vsmul uses two ordinary integer MDU requests (low/high
                // product halves) before the lane rounds and saturates
                if (is_vsmul_r) begin
                    case (sm_state)
                    SM_IDLE: if (sm_accept) sm_state <= SM_LOW_WAIT;
                    SM_LOW_WAIT: if (exec_valid) begin
                        sm_low_r <= exec_data;
                        sm_state <= SM_HIGH_REQ;
                    end
                    SM_HIGH_REQ: if (sm_accept) sm_state <= SM_HIGH_WAIT;
                    SM_HIGH_WAIT: if (exec_valid) begin
                        sm_high_r <= exec_data;
                        sm_state <= SM_DONE;
                    end
                    SM_DONE: if (pop) sm_state <= SM_IDLE;
                    default: sm_state <= SM_IDLE;
                    endcase
                end

                if (finish) begin
                    state <= 1'b0; done_r <= 1'b1;
                end
            end
        end
    end

    // ------------------------------------------------------------------
    // Structural assertion (2e34): the loop-free collector contract relies
    // on the writeback tag of a normal pop being the consuming slot's own
    // tag, and on special (walker/stateful) writebacks never coinciding
    // with a collector consumption.  Both hold by construction today
    // (special ops own no collector entries and pop is gated by
    // !is_special_r); this tripwire keeps the proof honest if the
    // scheduling ever changes.
    // ------------------------------------------------------------------
    // synopsys translate_off
`ifndef SYNTHESIS
    always @(posedge rvv_clk) begin
        if (cpurst_b && !flush) begin
            if (is_special_r && col_op_ready)
                $fatal(1, "ERROR: aq_rvv_math_engine: special-op writeback coincides with collector consumption");
            // 2e35 FP pipelining tripwires:
            //  * an FMA beat may only pop in its commit state (WB1 for
            //    e32/e64, WB2 for e16); e16 must never pop in WB1.
            if (is_fp_fma_r && pop &&
                !(fp_e16 ? (fp_state == FP_WB2) : (fp_state == FP_WB1)))
                $fatal(1, "ERROR: aq_rvv_math_engine: FMA pop outside commit state");
            if (is_fp_fma_r && fp_e16 && fp_state == FP_WB1 && pop)
                $fatal(1, "ERROR: aq_rvv_math_engine: e16 pop in WB1");
            //  * the FMA FSM and the reduction callback are mutually
            //    exclusive by opcode decoding; a collision would corrupt
            //    both paths.
            if (st_fp_req_valid && (fp_state != FP_IDLE))
                $fatal(1, "ERROR: aq_rvv_math_engine: reduction request during FMA sequence");
            //  * reduction requests are single-cycle pulses separated by
            //    the consume cycle; a back-to-back request would corrupt
            //    the registered-field muxing.
            if (st_fp_req_valid && red_pend)
                $fatal(1, "ERROR: aq_rvv_math_engine: back-to-back reduction request without consume cycle");
            //  * operands must stay stable while the pipelined beat is in
            //    the WB states (the collector holds the slot until pop).
            if (is_fp_fma_r && ((fp_state == FP_WB1) || (fp_state == FP_WB2)) &&
                !(state && (q_count != 2'd0) && q0_issued && col_op_valid))
                $fatal(1, "ERROR: aq_rvv_math_engine: collector slot lost during FP writeback state");
        end
    end
`endif
    // synopsys translate_on
endmodule
