//======================================================================
// aq_rvv_decd.v -- RVV 1.0 instruction decode (riscv-v-spec 1.0)
//
// The block is a pure decoder: it classifies the instruction, extracts
// every architectural field, derives the operand read/write set, selects
// an execution-unit class, and applies the RVV 1.0 reserved-encoding
// rules (including register-group alignment, source/destination overlap,
// SEW/LMUL support, FP state/rounding and vstart restrictions).
//
// Encoding source: riscv-v-spec 1.0
//   ch. 6.4  vtype encoding / vseti{vl}i
//   ch. 7    vector load/store encoding, width/lumop/sumop/nf, whole
//            register and mask load/store
//   ch. 11.2 arithmetic instruction format (funct3 operand form, vm)
//   ch. 11.3 widening / 11.4 narrowing constraints
//   ch. 5.2  vector operands / register-group alignment / overlap
//
// The output micro-op is deliberately spec-shaped instead of the old
// 0.7.1 FUNC_V* space:
//
//   arithmetic : {form[2:0], funct6[5:0], vm, subop[4:0], 5'b0}
//                subop = vs1 for the UNARY0/VFUNARY* encoding spaces
//                        (vcpop/vfirst/vzext/vfcvt/...), else zero
//   memory     : {vm, nf[2:0], 1'b0, ff, mop[1:0],
//                 width[2:0], mew, 7'b0, is_store}
//   vset*      : vec_func unused, vec_vset/vec_vsetvl/vec_vset_imm select
//                the CP0 operation (CP0 owns the vtype/vl CSRs)
//
// vec_eu uses the existing C906 execution-unit encodings so the IDU can
// route the micro-op without another table.
//
// State: vill and the full 3-bit vtype come from aq_rvv_csr.  vill makes
// every vtype-dependent vector op illegal; vset*, whole-register memory
// and vmv<nr>r are independent of vtype.  vl=0 is a defined no-op, not an
// illegal encoding; the execute path suppresses destination updates.
//======================================================================
module aq_rvv_decd (
    input  [31:0] inst,
    input         rvv_vill,
    input  [2:0]  rvv_vsew,
    input  [2:0]  rvv_vlmul,
    input  [6:0]  rvv_vstart,
    input  [2:0]  cp0_frm,
    input  [1:0]  cp0_fs,

    output        vec_vld,
    output        vec_illegal,
    output        vec_op_legal,      // encoding-table legality alone
    output [3:0]  vec_grp,
    output [2:0]  vec_form,
    output [9:0]  vec_eu,
    output [19:0] vec_func,
    output        vec_vset,
    output        vec_vsetvl,
    output        vec_vset_imm,
    output        vec_imm_zero,
    output [1:0]  vec_imm_kind,
    output        vec_vm,
    output [4:0]  vec_vd,
    output [4:0]  vec_vs1,
    output [4:0]  vec_vs2,
    output [2:0]  vec_width,
    output [2:0]  vec_nf,
    output [1:0]  vec_mop,
    output        vec_mew,
    output        vec_ff,
    output [4:0]  vec_lumop,
    output        vec_dstv_vld,
    output        vec_dstv_late_vld,
    output        vec_dste_vld,
    output        vec_dst0_vld,
    output        vec_dstf_vld,
    output        vec_srcv0_vld,
    output        vec_srcv1_vld,
    output        vec_srcv2_vld,
    output        vec_srcvm_vld,
    output [4:0]  vec_srcv0_reg,
    output [4:0]  vec_srcv1_reg,
    output [4:0]  vec_srcv2_reg,
    output        vec_src0_vld,
    output        vec_src1_vld,
    output        vec_src1_imm_vld,
    output        vec_srcf1_vld,
    output        vec_lsu_load,
    output        vec_lsu_store,
    // Per-operand absolute EEW/EMUL metadata (ISA width / vlmul encodings).
    // dest -> vd, s0 -> vs2, s1 -> vs1 (store data uses vs3 in the s1 slot).
    // EEW 000/001/010/011 = 8/16/32/64b (bit2 reserved 0);
    // EMUL 000/001/010/011 = m1/m2/m4/m8, 101/110/111 = mf8/mf4/mf2.
    output [2:0]  vec_dst_eew,
    output [2:0]  vec_dst_emul,
    output [2:0]  vec_s0_eew,
    output [2:0]  vec_s0_emul,
    output [2:0]  vec_s1_eew,
    output [2:0]  vec_s1_emul
);

//------------------------------------------------------------------------------
// operand forms (funct3 of OP-V)
//------------------------------------------------------------------------------
localparam [2:0] F_OPIVV = 3'b000,
                 F_OPFVV = 3'b001,
                 F_OPMVV = 3'b010,
                 F_OPIVI = 3'b011,
                 F_OPIVX = 3'b100,
                 F_OPFVF = 3'b101,
                 F_OPMVX = 3'b110,
                 F_OCFG  = 3'b111;

//------------------------------------------------------------------------------
// execution-unit classes (same encodings as aq_idu_cfig.h)
//------------------------------------------------------------------------------
localparam [9:0] EU_CP0   = 10'b0000010000,
                 EU_VFMAU = 10'b1000000001,
                 EU_VMULU = 10'b1000000010,
                 EU_VFALU = 10'b1001000001,
                 EU_VALU  = 10'b1001000010,
                 EU_VREDU = 10'b1001000100,
                 EU_VFCVT = 10'b1010000001,
                 EU_VFSPU = 10'b1010000010,
                 EU_VMISC = 10'b1010000100,
                 EU_VSHIFT= 10'b1010001000,
                 EU_VPERMU= 10'b1010010000,
                 EU_VFDSU = 10'b1011000001,
                 EU_VDIVU = 10'b1011000010,
                 EU_VLSU  = 10'b1011100000;

// instruction groups (reported for debug / future splitter)
localparam [3:0] G_VSETVLI = 4'd0, G_VSETVL  = 4'd1, G_VSETIVLI= 4'd2,
                 G_OPIVV   = 4'd3, G_OPIVX   = 4'd4, G_OPIVI   = 4'd5,
                 G_OPMVV   = 4'd6, G_OPMVX   = 4'd7, G_OPFVV   = 4'd8,
                 G_OPFVF   = 4'd9, G_VLOAD   = 4'd10,G_VSTORE  = 4'd11;

// decode classes
localparam [4:0] C_NONE      = 5'd0,
                 C_VSET      = 5'd1,
                 C_LOAD      = 5'd2,
                 C_STORE     = 5'd3,
                 C_BIN       = 5'd4,
                 C_CMP       = 5'd5,
                 C_MASKLOG   = 5'd6,
                 C_MERGE     = 5'd7,
                 C_MOVE      = 5'd8,
                 C_RED       = 5'd9,
                 C_MASKUNARY = 5'd10,
                 C_IOTA      = 5'd11,
                 C_VID       = 5'd12,
                 C_VCPOP     = 5'd13,
                 C_VFIRST    = 5'd14,
                 C_VMVXS     = 5'd15,
                 C_VMVSX     = 5'd16,
                 C_VFMVFS    = 5'd17,
                 C_VFMVSF    = 5'd18,
                 C_GATHER    = 5'd19,
                 C_SLIDEUP   = 5'd20,
                 C_SLIDEDOWN = 5'd21,
                 C_SLIDE1UP  = 5'd22,
                 C_SLIDE1DOWN= 5'd23,
                 C_COMPRESS  = 5'd24,
                 C_VMVNR     = 5'd25,
                 C_EXT       = 5'd26,
                 C_CVT       = 5'd27,
                 C_FPMISC    = 5'd28,
                 C_VADC      = 5'd29,
                 C_VMADC     = 5'd30,
                 C_ZVBB      = 5'd31;

//------------------------------------------------------------------------------
// instruction fields
//------------------------------------------------------------------------------
wire [6:0] opcode = inst[6:0];
wire [2:0] form   = inst[14:12];
wire [5:0] funct6 = inst[31:26];
wire [4:0] vd     = inst[11:7];
wire [4:0] vs1    = inst[19:15];
wire [4:0] vs2    = inst[24:20];
wire       vm     = inst[25];
wire [2:0] width  = inst[14:12];
wire [2:0] nf     = inst[31:29];
wire       mew    = inst[28];
wire [1:0] mop    = inst[27:26];
wire [4:0] lumop  = inst[24:20];

wire [3:0] width_l2 = (width == 3'b000) ? 4'd0 :
                      (width == 3'b101) ? 4'd1 :
                      (width == 3'b110) ? 4'd2 : 4'd3;

// width encodings 001..011 belong to scalar FP loads/stores (FLH/FLW/FLD),
// 100 to FLQ.  The vector decoder must not claim those; the scalar FP
// decoder keeps them.  Vector widths are 000/101/110/111.
wire mem_vec_width = (width == 3'b000) || (width == 3'b101) ||
                     (width == 3'b110) || (width == 3'b111);
wire is_load_op  = (opcode == 7'b0000111);
wire is_store_op = (opcode == 7'b0100111);
wire is_opv_op   = (opcode == 7'b1010111);

assign vec_vm    = vm;
assign vec_vd    = vd;
assign vec_vs1   = vs1;
assign vec_vs2   = vs2;
assign vec_width = width;
assign vec_nf    = nf;
assign vec_mop   = mop;
assign vec_mew   = mew;
assign vec_lumop = lumop;
assign vec_ff    = is_load_op && mem_vec_width && (mop == 2'b00) &&
                   (lumop == 5'b10000);
assign vec_form  = form;
assign vec_lsu_load  = is_load_op  && mem_vec_width;
assign vec_lsu_store = is_store_op && mem_vec_width;

//------------------------------------------------------------------------------
// decode result registers
//------------------------------------------------------------------------------
reg        vld_r;
reg        illegal_r;
reg [3:0]  grp_r;
reg [4:0]  cls_r;
reg [9:0]  eu_r;
reg [19:0] func_r;
reg        vset_r, vsetvl_r, vset_imm_r, imm_zero_r;
reg        form_fp_r;
reg        f_widen_r, f_widen_w_r, f_narrow_r;
reg [2:0]  f_ext_r;             // vzext/vsext widening factor 1..3
reg        f_fp_widen_r, f_fp_widen_w_r, f_fp_narrow_r, f_fp_cvt_w_r;
reg        f_dste_r;
reg        f_vm0_r, f_vm1_r;
reg        f_vstart0_r;
reg        f_maskdst_r;
reg        f_reduce_r;
reg        f_noovl_s0_r, f_noovl_s1_r;
reg        f_single_s0_r, f_single_s1_r, f_single_dst_r;
reg        f_whole_r, f_maskmem_r;
reg        f_gather16_r;
reg        f_vd_nz_r;
reg        f_acc_r;
reg        f_fp_red_r, f_fp_redw_r;
reg        f_red_widen_r;
reg        f_vmvnr_r;

// operand read/write set
reg        dstv_r, dstv_late_r, dste_r, dst0_r, dstf_r;
reg        mem_idx_ovl_ok;
reg        srcv0_r, srcv1_r, srcv2_r, srcvm_r;
reg [4:0]  srcv0_reg_r, srcv1_reg_r, srcv2_reg_r;
reg        src0_r, src1_r, src1_imm_r, srcf1_r;

// legality
reg        op_legal_r, vm_chk_r, vstart_chk_r, vtype_chk_r;
reg        size_chk_r, align_chk_r, ovl_chk_r, fp_chk_r;

//------------------------------------------------------------------------------
// 1. encoding table (OP-V major opcode)
//------------------------------------------------------------------------------
always @(*) begin
    vld_r       = 1'b0;
    illegal_r   = 1'b0;
    grp_r       = G_VSETVLI;
    cls_r       = C_NONE;
    eu_r        = EU_CP0;
    func_r      = 20'b0;
    vset_r      = 1'b0;
    vsetvl_r    = 1'b0;
    vset_imm_r  = 1'b0;
    imm_zero_r  = 1'b0;
    form_fp_r   = 1'b0;
    f_widen_r   = 1'b0;
    f_widen_w_r = 1'b0;
    f_narrow_r  = 1'b0;
    f_ext_r     = 3'd0;
    f_fp_widen_r= 1'b0;
    f_fp_widen_w_r = 1'b0;
    f_fp_narrow_r  = 1'b0;
    f_fp_cvt_w_r   = 1'b0;
    f_dste_r    = 1'b0;
    f_vm0_r     = 1'b0;
    f_vm1_r     = 1'b0;
    f_vstart0_r = 1'b0;
    f_maskdst_r = 1'b0;
    f_reduce_r  = 1'b0;
    f_noovl_s0_r= 1'b0;
    f_noovl_s1_r= 1'b0;
    f_single_s0_r = 1'b0;
    f_single_s1_r = 1'b0;
    f_single_dst_r= 1'b0;
    f_whole_r   = 1'b0;
    f_maskmem_r = 1'b0;
    f_gather16_r= 1'b0;
    f_vd_nz_r   = 1'b0;
    f_acc_r     = 1'b0;
    f_fp_red_r  = 1'b0;
    f_fp_redw_r = 1'b0;
    f_red_widen_r = 1'b0;
    f_vmvnr_r   = 1'b0;
    op_legal_r  = 1'b0;

    if (is_opv_op) begin
        vld_r = 1'b1;
        case (form)
        F_OPIVV: grp_r = G_OPIVV;
        F_OPIVX: grp_r = G_OPIVX;
        F_OPIVI: grp_r = G_OPIVI;
        F_OPMVV: grp_r = G_OPMVV;
        F_OPMVX: grp_r = G_OPMVX;
        F_OPFVV: begin grp_r = G_OPFVV; form_fp_r = 1'b1; end
        F_OPFVF: begin grp_r = G_OPFVF; form_fp_r = 1'b1; end
        default: ;
        endcase

        case ({form, funct6})
        //--------------------------------------------------------------
        // OPIVV / OPIVX / OPIVI  integer arithmetic
        //--------------------------------------------------------------
        {F_OPIVV, 6'h00}, {F_OPIVX, 6'h00}, {F_OPIVI, 6'h00}:
            begin cls_r = C_BIN; eu_r = EU_VALU; op_legal_r = 1'b1; end   // vadd
        // Zvbb: vector and-not (OPIVV/OPIVX only)
        {F_OPIVV, 6'h01}, {F_OPIVX, 6'h01}:
            begin cls_r = C_BIN; eu_r = EU_VMISC; op_legal_r = 1'b1; end  // vandn
        {F_OPIVV, 6'h02}, {F_OPIVX, 6'h02}:
            begin cls_r = C_BIN; eu_r = EU_VALU; op_legal_r = 1'b1; end   // vsub
        {F_OPIVX, 6'h03}, {F_OPIVI, 6'h03}:
            begin cls_r = C_BIN; eu_r = EU_VALU; op_legal_r = 1'b1; end   // vrsub
        {F_OPIVV, 6'h04}, {F_OPIVX, 6'h04}:
            begin cls_r = C_BIN; eu_r = EU_VALU; op_legal_r = 1'b1; end   // vminu
        {F_OPIVV, 6'h05}, {F_OPIVX, 6'h05}:
            begin cls_r = C_BIN; eu_r = EU_VALU; op_legal_r = 1'b1; end   // vmin
        {F_OPIVV, 6'h06}, {F_OPIVX, 6'h06}:
            begin cls_r = C_BIN; eu_r = EU_VALU; op_legal_r = 1'b1; end   // vmaxu
        {F_OPIVV, 6'h07}, {F_OPIVX, 6'h07}:
            begin cls_r = C_BIN; eu_r = EU_VALU; op_legal_r = 1'b1; end   // vmax
        {F_OPIVV, 6'h09}, {F_OPIVX, 6'h09}, {F_OPIVI, 6'h09}:
            begin cls_r = C_BIN; eu_r = EU_VMISC; op_legal_r = 1'b1; end  // vand
        {F_OPIVV, 6'h0a}, {F_OPIVX, 6'h0a}, {F_OPIVI, 6'h0a}:
            begin cls_r = C_BIN; eu_r = EU_VMISC; op_legal_r = 1'b1; end  // vor
        {F_OPIVV, 6'h0b}, {F_OPIVX, 6'h0b}, {F_OPIVI, 6'h0b}:
            begin cls_r = C_BIN; eu_r = EU_VMISC; op_legal_r = 1'b1; end  // vxor

        // gather / slide / register gather
        {F_OPIVV, 6'h0c}, {F_OPIVX, 6'h0c}, {F_OPIVI, 6'h0c}:
            begin cls_r = C_GATHER; eu_r = EU_VPERMU; op_legal_r = 1'b1;
                  f_noovl_s0_r = 1'b1;
                  if (form == F_OPIVV) f_noovl_s1_r = 1'b1; end
        {F_OPIVV, 6'h0e}:
            begin cls_r = C_GATHER; eu_r = EU_VPERMU; op_legal_r = 1'b1;
                  f_gather16_r = 1'b1; f_noovl_s0_r = 1'b1;
                  f_noovl_s1_r = 1'b1; end
        {F_OPIVX, 6'h0e}, {F_OPIVI, 6'h0e}:
            begin cls_r = C_SLIDEUP; eu_r = EU_VPERMU; op_legal_r = 1'b1;
                  f_noovl_s0_r = 1'b1; end
        {F_OPIVX, 6'h0f}, {F_OPIVI, 6'h0f}:
            begin cls_r = C_SLIDEDOWN; eu_r = EU_VPERMU; op_legal_r = 1'b1; end
        {F_OPMVX, 6'h0e}:
            begin cls_r = C_SLIDE1UP; eu_r = EU_VPERMU; op_legal_r = 1'b1;
                  f_noovl_s0_r = 1'b1; end
        {F_OPMVX, 6'h0f}:
            begin cls_r = C_SLIDE1DOWN; eu_r = EU_VPERMU; op_legal_r = 1'b1; end

        // add-with-carry / mask-result add
        {F_OPIVV, 6'h10}, {F_OPIVX, 6'h10}, {F_OPIVI, 6'h10}:
            begin cls_r = C_VADC; eu_r = EU_VALU; op_legal_r = 1'b1;
                  f_vm0_r = 1'b1; f_vd_nz_r = 1'b1; end                  // vadc
        {F_OPIVV, 6'h11}, {F_OPIVX, 6'h11}, {F_OPIVI, 6'h11}:
            begin cls_r = C_VMADC; eu_r = EU_VALU; op_legal_r = 1'b1;
                  f_maskdst_r = 1'b1; f_single_dst_r = 1'b1; end        // vmadc
        {F_OPIVV, 6'h12}, {F_OPIVX, 6'h12}:
            begin cls_r = C_VADC; eu_r = EU_VALU; op_legal_r = 1'b1;
                  f_vm0_r = 1'b1; f_vd_nz_r = 1'b1; end                  // vsbc
        {F_OPIVV, 6'h13}, {F_OPIVX, 6'h13}:
            begin cls_r = C_VMADC; eu_r = EU_VALU; op_legal_r = 1'b1;
                  f_maskdst_r = 1'b1; f_single_dst_r = 1'b1; end        // vmsbc

        // merge / move
        {F_OPIVV, 6'h17}, {F_OPIVX, 6'h17}, {F_OPIVI, 6'h17}:
            begin
                if (!vm) begin
                    cls_r = C_MERGE; eu_r = EU_VMISC; op_legal_r = 1'b1;
                    f_vm0_r = 1'b1;
                end
                else if (vs2 == 5'b0) begin
                    cls_r = C_MOVE; eu_r = EU_VMISC; op_legal_r = 1'b1;
                    f_vm1_r = 1'b1;
                end
            end

        // integer compare
        {F_OPIVV, 6'h18}, {F_OPIVX, 6'h18}, {F_OPIVI, 6'h18},
        {F_OPIVV, 6'h19}, {F_OPIVX, 6'h19}, {F_OPIVI, 6'h19},
        {F_OPIVV, 6'h1a}, {F_OPIVX, 6'h1a},
        {F_OPIVV, 6'h1b}, {F_OPIVX, 6'h1b},
        {F_OPIVV, 6'h1c}, {F_OPIVX, 6'h1c}, {F_OPIVI, 6'h1c},
        {F_OPIVV, 6'h1d}, {F_OPIVX, 6'h1d}, {F_OPIVI, 6'h1d},
        {F_OPIVX, 6'h1e}, {F_OPIVI, 6'h1e},
        {F_OPIVX, 6'h1f}, {F_OPIVI, 6'h1f}:
            begin cls_r = C_CMP; eu_r = EU_VALU; op_legal_r = 1'b1;
                  f_maskdst_r = 1'b1; f_single_dst_r = 1'b1; end

        // saturating add/sub, average, min/max already above
        {F_OPIVV, 6'h20}, {F_OPIVX, 6'h20}, {F_OPIVI, 6'h20},
        {F_OPIVV, 6'h21}, {F_OPIVX, 6'h21}, {F_OPIVI, 6'h21},
        {F_OPIVV, 6'h22}, {F_OPIVX, 6'h22},
        {F_OPIVV, 6'h23}, {F_OPIVX, 6'h23}:
            begin cls_r = C_BIN; eu_r = EU_VALU; op_legal_r = 1'b1;
                  f_dste_r = 1'b1; end

        // Zvbb: rotate right / left.  vror.vi takes a 6-bit immediate that
        // does not fit in vs1, so its top bit is the low bit of funct6: 010100
        // is the imm[5]=0 half and 010101 the imm[5]=1 half of one instruction.
        // Rejecting 0x15 rejected half the immediate range.
        {F_OPIVV, 6'h14}, {F_OPIVX, 6'h14}, {F_OPIVI, 6'h14},
        {F_OPIVI, 6'h15}:
            begin cls_r = C_BIN; eu_r = EU_VSHIFT; op_legal_r = 1'b1; end  // vror
        {F_OPIVV, 6'h15}, {F_OPIVX, 6'h15}:
            begin cls_r = C_BIN; eu_r = EU_VSHIFT; op_legal_r = 1'b1; end  // vrol
        // Zvbb: widening shift left logical
        {F_OPIVV, 6'h35}, {F_OPIVX, 6'h35}, {F_OPIVI, 6'h35}:
            begin cls_r = C_BIN; eu_r = EU_VSHIFT; op_legal_r = 1'b1;
                  f_widen_r = 1'b1; end                                // vwsll
        // shifts and fixed-point shifts
        {F_OPIVV, 6'h25}, {F_OPIVX, 6'h25}, {F_OPIVI, 6'h25},
        {F_OPIVV, 6'h28}, {F_OPIVX, 6'h28}, {F_OPIVI, 6'h28},
        {F_OPIVV, 6'h29}, {F_OPIVX, 6'h29}, {F_OPIVI, 6'h29},
        {F_OPIVV, 6'h2a}, {F_OPIVX, 6'h2a}, {F_OPIVI, 6'h2a},
        {F_OPIVV, 6'h2b}, {F_OPIVX, 6'h2b}, {F_OPIVI, 6'h2b}:
            begin cls_r = C_BIN; eu_r = EU_VSHIFT; op_legal_r = 1'b1; end

        // vsmul
        {F_OPIVV, 6'h27}, {F_OPIVX, 6'h27}:
            begin cls_r = C_BIN; eu_r = EU_VMULU; op_legal_r = 1'b1;
                  f_dste_r = 1'b1; end

        // widening integer reductions (OPIVV 0x30/0x31)
        {F_OPIVV, 6'h30}, {F_OPIVV, 6'h31}:
            begin cls_r = C_RED; eu_r = EU_VREDU; op_legal_r = 1'b1;
                  f_reduce_r = 1'b1; f_red_widen_r = 1'b1;
                  f_vstart0_r = 1'b1; end

        // narrowing shifts / clip (vnclip saturates -> vxsat)
        {F_OPIVV, 6'h2c}, {F_OPIVX, 6'h2c}, {F_OPIVI, 6'h2c},
        {F_OPIVV, 6'h2d}, {F_OPIVX, 6'h2d}, {F_OPIVI, 6'h2d}:
            begin cls_r = C_BIN; eu_r = EU_VSHIFT; op_legal_r = 1'b1;
                  f_narrow_r = 1'b1; end
        {F_OPIVV, 6'h2e}, {F_OPIVX, 6'h2e}, {F_OPIVI, 6'h2e},
        {F_OPIVV, 6'h2f}, {F_OPIVX, 6'h2f}, {F_OPIVI, 6'h2f}:
            begin cls_r = C_BIN; eu_r = EU_VSHIFT; op_legal_r = 1'b1;
                  f_narrow_r = 1'b1; f_dste_r = 1'b1; end

        // vmv<nr>r.v: OPIVI 100111, simm in {0,1,3,7}, vm=1
        {F_OPIVI, 6'h27}:
            begin
                if ((vs1 == 5'd0) || (vs1 == 5'd1) ||
                    (vs1 == 5'd3) || (vs1 == 5'd7)) begin
                    cls_r = C_VMVNR; eu_r = EU_VPERMU; op_legal_r = 1'b1;
                    f_vm1_r = 1'b1; f_vmvnr_r = 1'b1;
                end
            end

        //--------------------------------------------------------------
        // OPMVV / OPMVX  integer reductions, mask/move, multiply/divide
        //--------------------------------------------------------------
        {F_OPMVV, 6'h00}, {F_OPMVV, 6'h01}, {F_OPMVV, 6'h02},
        {F_OPMVV, 6'h03}, {F_OPMVV, 6'h04}, {F_OPMVV, 6'h05},
        {F_OPMVV, 6'h06}, {F_OPMVV, 6'h07}:
            begin cls_r = C_RED; eu_r = EU_VREDU; op_legal_r = 1'b1;
                  f_reduce_r = 1'b1; f_vstart0_r = 1'b1; end

        {F_OPMVV, 6'h08}, {F_OPMVX, 6'h08},
        {F_OPMVV, 6'h09}, {F_OPMVX, 6'h09},
        {F_OPMVV, 6'h0a}, {F_OPMVX, 6'h0a},
        {F_OPMVV, 6'h0b}, {F_OPMVX, 6'h0b}:
            begin cls_r = C_BIN; eu_r = EU_VALU; op_legal_r = 1'b1; end

        // VWXUNARY0: vmv.x.s / vcpop / vfirst
        {F_OPMVV, 6'h10}:
            begin
                if (vs1 == 5'h00) begin
                    cls_r = C_VMVXS; eu_r = EU_VPERMU; op_legal_r = 1'b1;
                    f_vm1_r = 1'b1; f_single_s0_r = 1'b1;
                end
                else if (vs1 == 5'h10) begin
                    cls_r = C_VCPOP; eu_r = EU_VMISC; op_legal_r = 1'b1;
                    f_single_s0_r = 1'b1; f_vstart0_r = 1'b1;
                end
                else if (vs1 == 5'h11) begin
                    cls_r = C_VFIRST; eu_r = EU_VMISC; op_legal_r = 1'b1;
                    f_single_s0_r = 1'b1; f_vstart0_r = 1'b1;
                end
            end

        // VRXUNARY0: vmv.s.x (vs2 == 0)
        {F_OPMVX, 6'h10}:
            begin
                if (vs2 == 5'b0) begin
                    cls_r = C_VMVSX; eu_r = EU_VMISC; op_legal_r = 1'b1;
                    f_vm1_r = 1'b1; f_single_dst_r = 1'b1;
                end
            end

        // VXUNARY0: vzext / vsext
        {F_OPMVV, 6'h12}:
            begin
                if ((vs1 >= 5'd2) && (vs1 <= 5'd7)) begin
                    cls_r = C_EXT; eu_r = EU_VPERMU; op_legal_r = 1'b1;
                    // Selector pairs: 2/3 = vf8, 4/5 = vf4, 6/7 = vf2, and
                    // the low bit only picks zext from sext.  The factor is
                    // therefore (vs1-2)>>1, not a function of vs1[2:1]: that
                    // slices the raw field and mislabels 4 of the 6 selectors.
                    // No encoding oracle can see this, every selector is a
                    // legal encoding, so the factor is pinned by the directed
                    // cases in the decoder testbench.
                    case (vs1)
                        5'd2, 5'd3: f_ext_r = 3'd3;   // source EEW = SEW/8
                        5'd4, 5'd5: f_ext_r = 3'd2;   // source EEW = SEW/4
                        5'd6, 5'd7: f_ext_r = 3'd1;   // source EEW = SEW/2
                        default:    f_ext_r = 3'd0;
                    endcase
                end
                else if (vs1 == 5'h08 || vs1 == 5'h09 || vs1 == 5'h0A ||
                         vs1 == 5'h0C || vs1 == 5'h0D || vs1 == 5'h0E) begin
                    cls_r = C_ZVBB; eu_r = EU_VMISC; op_legal_r = 1'b1;
                end
            end

        // VMUNARY0: vmsbf/vmsif/vmsof/viota/vid
        {F_OPMVV, 6'h14}:
            begin
                if (vs1 == 5'h01 || vs1 == 5'h02 || vs1 == 5'h03) begin
                    cls_r = C_MASKUNARY; eu_r = EU_VMISC; op_legal_r = 1'b1;
                    f_maskdst_r = 1'b1; f_single_s0_r = 1'b1;
                    f_single_dst_r = 1'b1; f_vstart0_r = 1'b1;
                    f_noovl_s0_r = 1'b1;
                end
                else if (vs1 == 5'h10) begin
                    cls_r = C_IOTA; eu_r = EU_VMISC; op_legal_r = 1'b1;
                    f_single_s0_r = 1'b1; f_vstart0_r = 1'b1;
                    f_noovl_s0_r = 1'b1;
                end
                else if (vs1 == 5'h11 && vs2 == 5'b0) begin
                    cls_r = C_VID; eu_r = EU_VMISC; op_legal_r = 1'b1;
                end
            end

        // vcompress (vm=1)
        {F_OPMVV, 6'h17}:
            begin
                cls_r = C_COMPRESS; eu_r = EU_VPERMU; op_legal_r = 1'b1;
                f_vm1_r = 1'b1; f_single_s1_r = 1'b1;
                f_noovl_s0_r = 1'b1; f_noovl_s1_r = 1'b1;
                f_vstart0_r = 1'b1;
            end

        // mask logical (vm=1, single-register operands)
        {F_OPMVV, 6'h18}, {F_OPMVV, 6'h19}, {F_OPMVV, 6'h1a},
        {F_OPMVV, 6'h1b}, {F_OPMVV, 6'h1c}, {F_OPMVV, 6'h1d},
        {F_OPMVV, 6'h1e}, {F_OPMVV, 6'h1f}:
            begin cls_r = C_MASKLOG; eu_r = EU_VMISC; op_legal_r = 1'b1;
                  f_vm1_r = 1'b1; f_maskdst_r = 1'b1;
                  f_single_s0_r = 1'b1; f_single_s1_r = 1'b1;
                  f_single_dst_r = 1'b1; end

        // divide / remainder
        {F_OPMVV, 6'h20}, {F_OPMVX, 6'h20},
        {F_OPMVV, 6'h21}, {F_OPMVX, 6'h21},
        {F_OPMVV, 6'h22}, {F_OPMVX, 6'h22},
        {F_OPMVV, 6'h23}, {F_OPMVX, 6'h23}:
            begin cls_r = C_BIN; eu_r = EU_VDIVU; op_legal_r = 1'b1; end

        // multiply high / multiply
        {F_OPMVV, 6'h24}, {F_OPMVX, 6'h24},
        {F_OPMVV, 6'h25}, {F_OPMVX, 6'h25},
        {F_OPMVV, 6'h26}, {F_OPMVX, 6'h26},
        {F_OPMVV, 6'h27}, {F_OPMVX, 6'h27}:
            begin cls_r = C_BIN; eu_r = EU_VMULU; op_legal_r = 1'b1; end

        // integer multiply-add (vd is an accumulator source)
        {F_OPMVV, 6'h29}, {F_OPMVX, 6'h29},
        {F_OPMVV, 6'h2b}, {F_OPMVX, 6'h2b},
        {F_OPMVV, 6'h2d}, {F_OPMVX, 6'h2d},
        {F_OPMVV, 6'h2f}, {F_OPMVX, 6'h2f}:
            begin cls_r = C_BIN; eu_r = EU_VMULU; op_legal_r = 1'b1;
                  f_acc_r = 1'b1; end

        // widening arithmetic and widening multiply
        {F_OPMVV, 6'h30}, {F_OPMVX, 6'h30},
        {F_OPMVV, 6'h31}, {F_OPMVX, 6'h31},
        {F_OPMVV, 6'h32}, {F_OPMVX, 6'h32},
        {F_OPMVV, 6'h33}, {F_OPMVX, 6'h33},
        {F_OPMVV, 6'h38}, {F_OPMVX, 6'h38},
        {F_OPMVV, 6'h3a}, {F_OPMVX, 6'h3a},
        {F_OPMVV, 6'h3b}, {F_OPMVX, 6'h3b}:
            begin cls_r = C_BIN; eu_r = EU_VMULU; op_legal_r = 1'b1;
                  f_widen_r = 1'b1; end
        // .w forms: vs2 is already double-width
        {F_OPMVV, 6'h34}, {F_OPMVX, 6'h34},
        {F_OPMVV, 6'h35}, {F_OPMVX, 6'h35},
        {F_OPMVV, 6'h36}, {F_OPMVX, 6'h36},
        {F_OPMVV, 6'h37}, {F_OPMVX, 6'h37}:
            begin cls_r = C_BIN; eu_r = EU_VMULU; op_legal_r = 1'b1;
                  f_widen_r = 1'b1; f_widen_w_r = 1'b1; end
        // 0x3e is vwmaccus only in the scalar form; the vector-vector encoding
        // 011110 is unallocated.  Accepting it as a widening MAC claimed an
        // instruction the ISA does not define.
        {F_OPMVV, 6'h3c}, {F_OPMVX, 6'h3c},
        {F_OPMVV, 6'h3d}, {F_OPMVX, 6'h3d},
        {F_OPMVX, 6'h3e},
        {F_OPMVV, 6'h3f}, {F_OPMVX, 6'h3f}:
            begin cls_r = C_BIN; eu_r = EU_VMULU; op_legal_r = 1'b1;
                  f_widen_r = 1'b1; f_dste_r = 1'b1; f_acc_r = 1'b1; end

        //--------------------------------------------------------------
        // OPFVV / OPFVF  floating point
        //--------------------------------------------------------------
        {F_OPFVV, 6'h00}, {F_OPFVF, 6'h00},
        {F_OPFVV, 6'h02}, {F_OPFVF, 6'h02},
        {F_OPFVV, 6'h04}, {F_OPFVF, 6'h04},
        {F_OPFVV, 6'h06}, {F_OPFVF, 6'h06}:
            begin cls_r = C_BIN; eu_r = EU_VFALU; op_legal_r = 1'b1;
                  f_dste_r = 1'b1; end
        {F_OPFVV, 6'h08}, {F_OPFVF, 6'h08},
        {F_OPFVV, 6'h09}, {F_OPFVF, 6'h09},
        {F_OPFVV, 6'h0a}, {F_OPFVF, 6'h0a}:
            begin cls_r = C_BIN; eu_r = EU_VFALU; op_legal_r = 1'b1; end  // sgnj
        {F_OPFVF, 6'h0e}, {F_OPFVF, 6'h0f}:
            begin cls_r = (funct6 == 6'h0e) ? C_SLIDE1UP : C_SLIDE1DOWN;
                  eu_r = EU_VPERMU; op_legal_r = 1'b1;
                  if (funct6 == 6'h0e) f_noovl_s0_r = 1'b1;
                  f_dste_r = 1'b1; end
        {F_OPFVV, 6'h10}:
            begin
                if (vs1 == 5'b0) begin
                    cls_r = C_VFMVFS; eu_r = EU_VFSPU; op_legal_r = 1'b1;
                    f_vm1_r = 1'b1; f_single_s0_r = 1'b1;
                end
            end
        {F_OPFVF, 6'h10}:
            begin
                if (vs2 == 5'b0) begin
                    cls_r = C_VFMVSF; eu_r = EU_VFSPU; op_legal_r = 1'b1;
                    f_vm1_r = 1'b1; f_single_dst_r = 1'b1;
                end
            end

        // VFUNARY0: conversions
        {F_OPFVV, 6'h12}:
            begin
                case (vs1)
                5'h00, 5'h01, 5'h02, 5'h03, 5'h06, 5'h07:
                    begin cls_r = C_CVT; eu_r = EU_VFCVT; op_legal_r = 1'b1;
                          f_dste_r = 1'b1; end
                5'h08, 5'h09, 5'h0a, 5'h0b, 5'h0c, 5'h0e, 5'h0f:
                    begin cls_r = C_CVT; eu_r = EU_VFCVT; op_legal_r = 1'b1;
                          f_dste_r = 1'b1; f_fp_cvt_w_r = 1'b1; end
                5'h10, 5'h11, 5'h12, 5'h13, 5'h14, 5'h15, 5'h16, 5'h17:
                    begin cls_r = C_CVT; eu_r = EU_VFCVT; op_legal_r = 1'b1;
                          f_dste_r = 1'b1; f_fp_narrow_r = 1'b1; end
                default: ;
                endcase
            end

        // VFUNARY1: sqrt / rsqrt7 / rec7 / class
        {F_OPFVV, 6'h13}:
            begin
                case (vs1)
                5'h00:
                    begin cls_r = C_FPMISC; eu_r = EU_VFDSU; op_legal_r = 1'b1;
                          f_dste_r = 1'b1; end
                5'h04, 5'h05:
                    begin cls_r = C_FPMISC; eu_r = EU_VFSPU; op_legal_r = 1'b1;
                          f_dste_r = 1'b1; end
                5'h10:
                    begin cls_r = C_FPMISC; eu_r = EU_VFSPU; op_legal_r = 1'b1; end
                default: ;
                endcase
            end

        // FP compare
        {F_OPFVV, 6'h18}, {F_OPFVF, 6'h18},
        {F_OPFVV, 6'h19}, {F_OPFVF, 6'h19},
        {F_OPFVV, 6'h1b}, {F_OPFVF, 6'h1b},
        {F_OPFVV, 6'h1c}, {F_OPFVF, 6'h1c},
        {F_OPFVF, 6'h1d}, {F_OPFVF, 6'h1f}:
            begin cls_r = C_CMP; eu_r = EU_VFALU; op_legal_r = 1'b1;
                  f_maskdst_r = 1'b1; f_single_dst_r = 1'b1;
                  f_dste_r = 1'b1; end

        // FP merge / move
        {F_OPFVF, 6'h17}:
            begin
                if (!vm) begin
                    cls_r = C_MERGE; eu_r = EU_VFSPU; op_legal_r = 1'b1;
                    f_vm0_r = 1'b1;
                end
                else if (vs2 == 5'b0) begin
                    cls_r = C_MOVE; eu_r = EU_VFSPU; op_legal_r = 1'b1;
                    f_vm1_r = 1'b1;
                end
            end

        // FP div / mul / fma
        {F_OPFVV, 6'h20}, {F_OPFVF, 6'h20},
        {F_OPFVF, 6'h21}:
            begin cls_r = C_BIN; eu_r = EU_VFDSU; op_legal_r = 1'b1;
                  f_dste_r = 1'b1; end
        {F_OPFVV, 6'h24}, {F_OPFVF, 6'h24},
        {F_OPFVF, 6'h27}:
            begin cls_r = C_BIN; eu_r = EU_VFMAU; op_legal_r = 1'b1;
                  f_dste_r = 1'b1; end
        {F_OPFVV, 6'h28}, {F_OPFVF, 6'h28},
        {F_OPFVV, 6'h29}, {F_OPFVF, 6'h29},
        {F_OPFVV, 6'h2a}, {F_OPFVF, 6'h2a},
        {F_OPFVV, 6'h2b}, {F_OPFVF, 6'h2b},
        {F_OPFVV, 6'h2c}, {F_OPFVF, 6'h2c},
        {F_OPFVV, 6'h2d}, {F_OPFVF, 6'h2d},
        {F_OPFVV, 6'h2e}, {F_OPFVF, 6'h2e},
        {F_OPFVV, 6'h2f}, {F_OPFVF, 6'h2f}:
            begin cls_r = C_BIN; eu_r = EU_VFMAU; op_legal_r = 1'b1;
                  f_dste_r = 1'b1; f_acc_r = 1'b1; end

        // FP widening add/sub (dest 2*SEW)
        {F_OPFVV, 6'h30}, {F_OPFVF, 6'h30},
        {F_OPFVV, 6'h32}, {F_OPFVF, 6'h32}:
            begin cls_r = C_BIN; eu_r = EU_VFALU; op_legal_r = 1'b1;
                  f_fp_widen_r = 1'b1; f_dste_r = 1'b1; end
        {F_OPFVV, 6'h34}, {F_OPFVF, 6'h34},
        {F_OPFVV, 6'h36}, {F_OPFVF, 6'h36}:
            begin cls_r = C_BIN; eu_r = EU_VFALU; op_legal_r = 1'b1;
                  f_fp_widen_r = 1'b1; f_fp_widen_w_r = 1'b1;
                  f_dste_r = 1'b1; end
        {F_OPFVV, 6'h38}, {F_OPFVF, 6'h38}:
            begin cls_r = C_BIN; eu_r = EU_VFMAU; op_legal_r = 1'b1;
                  f_fp_widen_r = 1'b1; f_dste_r = 1'b1; end
        {F_OPFVV, 6'h3c}, {F_OPFVF, 6'h3c},
        {F_OPFVV, 6'h3d}, {F_OPFVF, 6'h3d},
        {F_OPFVV, 6'h3e}, {F_OPFVF, 6'h3e},
        {F_OPFVV, 6'h3f}, {F_OPFVF, 6'h3f}:
            begin cls_r = C_BIN; eu_r = EU_VFMAU; op_legal_r = 1'b1;
                  f_fp_widen_r = 1'b1; f_dste_r = 1'b1; f_acc_r = 1'b1; end

        // FP reductions
        {F_OPFVV, 6'h01}, {F_OPFVV, 6'h03},
        {F_OPFVV, 6'h05}, {F_OPFVV, 6'h07}:
            begin cls_r = C_RED; eu_r = EU_VFALU; op_legal_r = 1'b1;
                  f_reduce_r = 1'b1; f_dste_r = 1'b1;
                  f_fp_red_r = 1'b1; f_vstart0_r = 1'b1; end
        {F_OPFVV, 6'h31}, {F_OPFVV, 6'h33}:
            begin cls_r = C_RED; eu_r = EU_VFALU; op_legal_r = 1'b1;
                  f_reduce_r = 1'b1; f_dste_r = 1'b1;
                  f_fp_redw_r = 1'b1; f_vstart0_r = 1'b1; end

        //--------------------------------------------------------------
        // OPCFG  vsetvli / vsetvl / vsetivli
        //--------------------------------------------------------------
        {F_OCFG, 6'h00}: begin
            // bit31 distinguishes vsetvli (0) from vsetvl/vsetivli (1)
        end
        default: ;
        endcase

        // OPIVI immediates that the spec defines as zero-extended
        // (gather/slide offsets, shift and rounding amounts).
        if (form == F_OPIVI &&
            (funct6 == 6'h0c || funct6 == 6'h0e || funct6 == 6'h0f ||
             funct6 == 6'h25 || funct6 == 6'h28 || funct6 == 6'h29 ||
             funct6 == 6'h2a || funct6 == 6'h2b || funct6 == 6'h2c ||
             funct6 == 6'h2d || funct6 == 6'h2e || funct6 == 6'h2f ||
             funct6 == 6'h35))
            imm_zero_r = 1'b1;

        // vset* is checked separately because funct6 is not a valid key
        if (form == F_OCFG) begin
            if (!inst[31]) begin
                vset_r = 1'b1; cls_r = C_VSET; eu_r = EU_CP0; op_legal_r = 1'b1;
                grp_r = G_VSETVLI; func_r = 20'b0;
            end
            else if (!inst[30]) begin
                if (inst[29:25] == 5'b0) begin
                    vset_r = 1'b1; vsetvl_r = 1'b1; cls_r = C_VSET;
                    eu_r = EU_CP0; op_legal_r = 1'b1; grp_r = G_VSETVL;
                    func_r = 20'b0;
                end
            end
            else begin
                vset_r = 1'b1; vset_imm_r = 1'b1; cls_r = C_VSET;
                eu_r = EU_CP0; op_legal_r = 1'b1; grp_r = G_VSETIVLI;
                func_r = 20'b0;
            end
        end
    end
    else if (is_load_op || is_store_op) begin
        vld_r = mem_vec_width;
        if (is_load_op)  grp_r = G_VLOAD;
        if (is_store_op) grp_r = G_VSTORE;
        if (mem_vec_width) begin
            cls_r = is_load_op ? C_LOAD : C_STORE;
            eu_r  = EU_VLSU;
            op_legal_r = (mew == 1'b0) && mem_vec_width;
            if (mop == 2'b00) begin
                if (lumop == 5'b01000) begin          // whole register
                    f_whole_r = 1'b1; f_vm1_r = 1'b1;
                    // M1 (2e0): the 2dx EEW==SEW trap is gone.  Its reason was
                    // the AG's one live cp0 SEW read, closed by 2dz (the seq's
                    // seq_sew export, aq_core.v:2936): the walk, the split and
                    // the merge now run at the captured EEW end to end, so
                    // EEW != SEW walks consistently instead of hanging, and the
                    // whole forms are vtype-independent the way the ISA says.
                    if (is_store_op) op_legal_r = op_legal_r && (width == 3'b000);
                end
                else if (lumop == 5'b01011) begin      // mask load/store
                    f_maskmem_r = 1'b1; f_vm1_r = 1'b1;
                    op_legal_r = op_legal_r && (width == 3'b000) && (nf == 3'b0);
                end
                else if (is_load_op && lumop == 5'b10000) begin
                    // fault-only-first, base checks already applied
                end
                else if (lumop == 5'b00000) begin
                    // normal unit-stride
                end
                else begin
                    op_legal_r = 1'b0;
                end
            end
            // M5 (2e4): segmented forms are architectural.  nf is the
            // NFIELDS-1 field count for every form except whole-register,
            // where it is the register count (nf 1/3/7 for vl2re/vl4re/vl8re).
            // The operand rules below already enforce EMUL*NFIELDS<=8, the
            // field-group alignment/range, and indexed segment-load overlap.
            // strided / indexed: inst[24:20] is rs2/vs2, not lumop/sumop
        end
    end

    // canonical micro-op encoding
    if (cls_r == C_LOAD || cls_r == C_STORE) begin
        func_r = {vm, nf, 1'b0, (mop == 2'b00 && is_load_op && lumop == 5'b10000),
                  mop, width, mew, 7'b0, (cls_r == C_STORE)};
    end
    else if (cls_r == C_VSET) begin
        func_r = 20'b0;
    end
    else begin
        func_r = {form, funct6, vm, vs1, 5'b0};
    end
end

//------------------------------------------------------------------------------
// 2. operand read/write set
//------------------------------------------------------------------------------
always @(*) begin
    dstv_r      = 1'b0;
    dstv_late_r = 1'b0;
    dste_r      = 1'b0;
    dst0_r      = 1'b0;
    dstf_r      = 1'b0;
    srcv0_r     = 1'b0;
    srcv1_r     = 1'b0;
    srcv2_r     = 1'b0;
    srcvm_r     = 1'b0;
    srcv0_reg_r = vs2;
    srcv1_reg_r = vs1;
    srcv2_reg_r = vd;
    src0_r      = 1'b0;
    src1_r      = 1'b0;
    src1_imm_r  = 1'b0;
    srcf1_r     = 1'b0;

    case (cls_r)
    C_BIN: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
        case (form)
        F_OPIVV, F_OPMVV, F_OPFVV: srcv1_r   = 1'b1;
        F_OPIVX, F_OPMVX:          src1_r    = 1'b1;
        F_OPIVI:                   src1_imm_r= 1'b1;
        F_OPFVF:                   srcf1_r   = 1'b1;
        default: ;
        endcase
        srcv2_r = f_acc_r || !vm;   // vd accumulator / merge source
        srcvm_r = !vm;
        dste_r  = f_dste_r;
    end
    C_CMP: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
        case (form)
        F_OPIVV, F_OPMVV, F_OPFVV: srcv1_r   = 1'b1;
        F_OPIVX, F_OPMVX:          src1_r    = 1'b1;
        F_OPIVI:                   src1_imm_r= 1'b1;
        F_OPFVF:                   srcf1_r   = 1'b1;
        default: ;
        endcase
        srcv2_r = !vm;
        srcvm_r = !vm;
        dste_r  = f_dste_r;
    end
    C_MASKLOG: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
        srcv1_r = 1'b1;
    end
    C_MERGE: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
        srcvm_r = 1'b1;
        case (form)
        F_OPIVV: srcv1_r   = 1'b1;
        F_OPIVX: src1_r    = 1'b1;
        F_OPIVI: src1_imm_r= 1'b1;
        F_OPFVF: srcf1_r   = 1'b1;
        default: ;
        endcase
    end
    C_MOVE: begin
        dstv_r = 1'b1;
        case (form)
        F_OPIVV: srcv1_r   = 1'b1;
        F_OPIVX: src1_r    = 1'b1;
        F_OPIVI: src1_imm_r= 1'b1;
        F_OPFVF: srcf1_r   = 1'b1;
        default: ;
        endcase
    end
    C_RED: begin
        dstv_late_r = 1'b1;
        srcv0_r     = 1'b1;
        srcv2_r     = 1'b1;
        srcv2_reg_r = vs1;          // reduction accumulator is vs1[0]
        srcvm_r     = !vm;
        dste_r      = f_dste_r;
    end
    C_MASKUNARY: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
        srcv2_r = !vm;
        srcvm_r = !vm;
    end
    C_IOTA: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
        srcv2_r = !vm;
        srcvm_r = !vm;
    end
    C_VID: begin
        dstv_r  = 1'b1;
        srcv2_r = !vm;
        srcvm_r = !vm;
    end
    C_VCPOP, C_VFIRST: begin
        dst0_r  = 1'b1;
        srcv0_r = 1'b1;
        srcvm_r = !vm;
    end
    C_VMVXS: begin
        dst0_r  = 1'b1;
        srcv0_r = 1'b1;
    end
    C_VMVSX: begin
        dstv_r = 1'b1;
        src1_r = 1'b1;
    end
    C_VFMVFS: begin
        dstf_r  = 1'b1;
        srcv0_r = 1'b1;
    end
    C_VFMVSF: begin
        dstv_r  = 1'b1;
        srcf1_r = 1'b1;
    end
    C_GATHER: begin
        dstv_r      = 1'b1;
        dstv_late_r = 1'b1;
        srcv0_r     = 1'b1;
        srcv2_r     = !vm;
        srcvm_r     = !vm;
        case (form)
        F_OPIVV: srcv1_r   = 1'b1;
        F_OPIVX: src1_r    = 1'b1;
        F_OPIVI: src1_imm_r= 1'b1;
        default: ;
        endcase
    end
    C_SLIDEUP: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
        srcv2_r = 1'b1;            // unchanged destination prefix
        srcvm_r = !vm;
        case (form)
        F_OPIVX: src1_r    = 1'b1;
        F_OPIVI: src1_imm_r= 1'b1;
        default: ;
        endcase
    end
    C_SLIDEDOWN: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
        srcv2_r = (!vm) || (rvv_vstart != 7'b0);
        srcvm_r = !vm;
        case (form)
        F_OPIVX: src1_r    = 1'b1;
        F_OPIVI: src1_imm_r= 1'b1;
        default: ;
        endcase
    end
    C_SLIDE1UP: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
        srcv2_r = 1'b1;
        srcvm_r = !vm;
        if (form == F_OPFVF) srcf1_r = 1'b1; else src1_r = 1'b1;
        dste_r  = f_dste_r;
    end
    C_SLIDE1DOWN: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
        srcv2_r = (!vm) || (rvv_vstart != 7'b0);
        srcvm_r = !vm;
        if (form == F_OPFVF) srcf1_r = 1'b1; else src1_r = 1'b1;
        dste_r  = f_dste_r;
    end
    C_COMPRESS: begin
        dstv_r      = 1'b1;
        dstv_late_r = 1'b1;
        srcv0_r     = 1'b1;
        srcv1_r     = 1'b1;
    end
    C_VMVNR: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
    end
    C_EXT: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
        srcv2_r = !vm;
        srcvm_r = !vm;
    end
    C_ZVBB: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
        srcv2_r = !vm;
        srcvm_r = !vm;
    end
    C_CVT: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
        srcv2_r = !vm;
        srcvm_r = !vm;
        dste_r  = 1'b1;
    end
    C_FPMISC: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
        srcv2_r = !vm;
        srcvm_r = !vm;
        dste_r  = f_dste_r;
    end
    C_VADC: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
        srcvm_r = 1'b1;            // v0 is the carry-in, vm=0
        case (form)
        F_OPIVV: srcv1_r   = 1'b1;
        F_OPIVX: src1_r    = 1'b1;
        F_OPIVI: src1_imm_r= 1'b1;
        default: ;
        endcase
    end
    C_VMADC: begin
        dstv_r  = 1'b1;
        srcv0_r = 1'b1;
        srcvm_r = !vm;             // v0 is the carry-in only when vm=0
        case (form)
        F_OPIVV: srcv1_r   = 1'b1;
        F_OPIVX: src1_r    = 1'b1;
        F_OPIVI: src1_imm_r= 1'b1;
        default: ;
        endcase
    end
    C_LOAD: begin
        dstv_r  = 1'b1;
        src1_r  = 1'b1;            // rs1 base address
        src0_r  = 1'b1;            // ... and it is the src0 operand, see below
        if (mop == 2'b01 || mop == 2'b11) srcv0_r = 1'b1;  // vs2 offset
        if (mop == 2'b10)                 src0_r  = 1'b1;  // rs2 stride
        srcvm_r = (!vm) && !f_whole_r && !f_maskmem_r;
    end
    C_STORE: begin
        srcv1_r     = 1'b1;
        srcv1_reg_r = inst[11:7];  // vs3 store data
        src1_r      = 1'b1;
        src0_r      = 1'b1;        // rs1 base address, as for C_LOAD
        if (mop == 2'b01 || mop == 2'b11) srcv0_r = 1'b1;
        if (mop == 2'b10)                 src0_r  = 1'b1;
        srcvm_r = (!vm) && !f_whole_r && !f_maskmem_r;
    end
    C_VSET: begin
        dst0_r = 1'b1;
        if (vsetvl_r) begin
            src0_r = 1'b1;          // rs2 = vtype
            src1_r = 1'b1;          // rs1 = AVL
        end
        else if (vset_imm_r) begin
            src1_imm_r = 1'b1;      // uimm5 = AVL
        end
        else begin
            src1_r = 1'b1;          // vsetvli: rs1 = AVL
        end
    end
    default: ;
    endcase
end

//------------------------------------------------------------------------------
// 3. legality checks
//------------------------------------------------------------------------------
integer lmul_l2;
integer sew_l2;
integer d_log2, s0_log2, s1_log2, i_log2;
integer d_span, s0_span, s1_span, i_span;
reg     d_align, s0_align, s1_align, i_align;
reg     d_range, s0_range, s1_range, i_range;
reg     vtype_dep;
reg     vtype_bad;
reg     d_ovl_s0, d_ovl_s1, d_ovl_v0;
reg     widen_ok_s0, widen_ok_s1, narrow_ok_s0;
reg     nreg_ok;
reg [3:0] nfields;
reg [3:0] nreg;
reg [4:0] d_chk_reg, s0_chk_reg, s1_chk_reg;
integer   d_chk_log, s0_chk_log, s1_chk_log;
reg [3:0] d_chk_nf, s0_chk_nf, s1_chk_nf;
integer   md_d_eew_l2, md_d_emul_l, md_s0_eew_l2, md_s0_emul_l,
          md_s1_eew_l2, md_s1_emul_l;
integer   md_nreg_log;

function automatic emul_ok;
    input integer l;
    begin
        emul_ok = (l >= -3) && (l <= 3);   // 1/8 <= EMUL <= 8
    end
endfunction

// Absolute EEW/EMUL metadata encoders.  Out-of-range values (not normally
// produced for a legal instruction) collapse to the deterministic 8b/m1
// encodings so the reserved EMUL 100 and EEW bit2=1 are never emitted.
function automatic [2:0] enc_eew;
    input integer l2;
    begin
        case (l2)
        3:       enc_eew = 3'd0;
        4:       enc_eew = 3'd1;
        5:       enc_eew = 3'd2;
        6:       enc_eew = 3'd3;
        default: enc_eew = 3'd0;
        endcase
    end
endfunction
function automatic [2:0] enc_emul;
    input integer l;
    begin
        case (l)
        -3:      enc_emul = 3'd5;   // mf8
        -2:      enc_emul = 3'd6;   // mf4
        -1:      enc_emul = 3'd7;   // mf2
        0:       enc_emul = 3'd0;   // m1
        1:       enc_emul = 3'd1;   // m2
        2:       enc_emul = 3'd2;   // m4
        3:       enc_emul = 3'd3;   // m8
        default: enc_emul = 3'd0;
        endcase
    end
endfunction

function automatic align_ok;
    input [4:0] r;
    input integer l;
    begin
        align_ok = (l <= 0) || ((r & ((1 << l) - 1)) == 0);
    end
endfunction

function automatic [3:0] regs_of;
    input integer l;
    begin
        regs_of = (l > 0) ? (1 << l) : 1;
    end
endfunction

function automatic range_ok;
    input [4:0] r;
    input integer l;
    input [3:0] n;
    integer span;
    begin
        span = regs_of(l) * n;
        range_ok = (span <= 8) && ((r + span) <= 32);
    end
endfunction

function automatic ovl;
    input [4:0] r1;
    input integer l1;
    input [3:0] n1;
    input [4:0] r2;
    input integer l2;
    input [3:0] n2;
    integer e1, e2;
    begin
        e1 = r1 + regs_of(l1) * n1;
        e2 = r2 + regs_of(l2) * n2;
        ovl = (r1 < e2) && (r2 < e1);
    end
endfunction

always @(*) begin
    lmul_l2  = rvv_vlmul[2] ? (rvv_vlmul - 8) : rvv_vlmul;
    sew_l2   = 3 + rvv_vsew;

    // default: every legal operation uses LMUL=SEW operands
    d_log2  = lmul_l2;
    s0_log2 = lmul_l2;
    s1_log2 = lmul_l2;
    i_log2  = lmul_l2;
    nfields = nf + 4'd1;
    nreg    = 4'd1;
    nreg_ok = 1'b1;

    // arithmetic effective-width factors
    if (f_widen_r)    d_log2  = lmul_l2 + 1;
    if (f_widen_w_r)  s0_log2 = lmul_l2 + 1;
    if (f_narrow_r)   s0_log2 = lmul_l2 + 1;
    // vzext/vsext narrow the source, they do not widen the destination: SEW
    // and LMUL describe the destination, while the source is read at SEW/2^f.
    if (f_ext_r != 0) s0_log2 = lmul_l2 - f_ext_r;
    if (f_fp_widen_r)   d_log2  = lmul_l2 + 1;
    if (f_fp_widen_w_r) s0_log2 = lmul_l2 + 1;
    if (f_fp_narrow_r)  s0_log2 = lmul_l2 + 1;
    if (f_fp_cvt_w_r)   d_log2  = lmul_l2 + 1;

    if (cls_r == C_LOAD || cls_r == C_STORE) begin
        if (f_whole_r) begin
            nreg    = {1'b0, nf} + 4'd1;
            nreg_ok = (nreg == 4'd1) || (nreg == 4'd2) ||
                      (nreg == 4'd4) || (nreg == 4'd8);
        end
        else if (f_maskmem_r) begin
            d_log2 = 0;             // mask load/store touches one register
        end
        else if (mop == 2'b01 || mop == 2'b11) begin
            d_log2 = lmul_l2;       // indexed data uses SEW/LMUL
            i_log2 = lmul_l2 + (3 + width_l2) - sew_l2;
        end
        else begin
            d_log2 = lmul_l2 + (3 + width_l2) - sew_l2;
        end
    end
    if (cls_r == C_GATHER && f_gather16_r) begin
        i_log2 = lmul_l2 + 4 - sew_l2;
    end
    if (f_vmvnr_r) begin
        nreg = {1'b0, vs1[2:0]} + 4'd1;
    end

    // effective register groups used for alignment / range / overlap
    d_chk_reg  = vd;
    d_chk_log  = (f_single_dst_r || f_maskmem_r) ? 0 : d_log2;
    d_chk_nf   = (cls_r == C_LOAD || cls_r == C_STORE) ? nfields : 4'd1;
    s0_chk_reg = vs2;
    s0_chk_log = (f_single_s0_r) ? 0 : s0_log2;
    s0_chk_nf  = (cls_r == C_LOAD || cls_r == C_STORE) ? nfields : 4'd1;
    s1_chk_reg = (cls_r == C_STORE) ? inst[11:7] : vs1;
    s1_chk_log = (f_single_s1_r) ? 0 : s1_log2;
    s1_chk_nf  = (cls_r == C_STORE) ? nfields : 4'd1;

    if (cls_r == C_LOAD || cls_r == C_STORE) begin
        if (mop == 2'b01 || mop == 2'b11) begin
            s0_chk_log = i_log2;    // vs2 is the index group
            s0_chk_nf  = 4'd1;
        end
        if (f_whole_r) begin
            d_chk_log = (nreg == 4'd1) ? 0 : (nreg == 4'd2) ? 1 :
                        (nreg == 4'd4) ? 2 : 3;
            d_chk_nf  = 4'd1;
            s0_chk_log = d_chk_log;
            s0_chk_nf  = 4'd1;
            s1_chk_log = d_chk_log;
            s1_chk_nf  = 4'd1;
        end
        else if (f_maskmem_r) begin
            d_chk_log = 0; d_chk_nf = 4'd1;
            s1_chk_log = 0; s1_chk_nf = 4'd1;
        end
        else if (cls_r == C_STORE) begin
            // A unit-stride or strided store carries its data in the vs3 field
            // and that group is sized by the memory EEW, which d_log2 already
            // holds; checking it against SEW/LMUL instead accepted groups that
            // are too wide and rejected groups that are legal.  Indexed stores
            // keep SEW/LMUL for the data, which is also what d_log2 holds.
            s1_chk_log = (f_single_s1_r) ? 0 : d_log2;
        end
    end
    if (f_vmvnr_r) begin
        d_chk_reg = vd;
        d_chk_log = (nreg == 4'd1) ? 0 : (nreg == 4'd2) ? 1 :
                    (nreg == 4'd4) ? 2 : 3;
        d_chk_nf = 4'd1;
        s0_chk_reg = vs2;
        s0_chk_log = d_chk_log;
        s0_chk_nf  = 4'd1;
    end

    // group alignment / range / no-wrap
    //---- indexed load: the index group may overlap the destination group at
    // exactly one slot.  Measured against spike and qemu over all 11,264
    // indexed loads of the operand sweep, which agree with each other on every
    // one of them: an index group at least as wide as the destination may
    // overlap it at vd itself; a narrower one only at the top of that group;
    // and a narrower group whose own EMUL is fractional has no slot at all, so
    // it may not overlap.  A multi-field destination may not overlap either.
    // Indexed stores read both operands and carry no constraint, which is what
    // spike implements; qemu rejects those as well and is the stricter of the
    // two, so this rule follows spike and the difference is recorded in
    // regress/README.md.
    //
    // Without this the decoder accepted every overlap.  tb_aq_rvv_mem_sem
    // carries the same rule, and re-injecting its absence fails there.
    mem_idx_ovl_ok = 1'b1;
    if ((cls_r == C_LOAD) && (mop == 2'b01 || mop == 2'b11) &&
        !f_whole_r && !f_maskmem_r) begin
        if (ovl(vd, d_log2, nfields, vs2, i_log2, 4'd1)) begin
            if (nfields != 4'd1)
                mem_idx_ovl_ok = 1'b0;
            else if ((i_log2 < d_log2) && (i_log2 < 0))
                mem_idx_ovl_ok = 1'b0;
            else if (i_log2 >= d_log2)
                mem_idx_ovl_ok = (vs2 == vd);
            else
                mem_idx_ovl_ok = (vs2 == (vd + regs_of(d_log2) - regs_of(i_log2)));
        end
    end

    d_align  = emul_ok(d_chk_log)  && align_ok(d_chk_reg,  d_chk_log);
    s0_align = emul_ok(s0_chk_log) && align_ok(s0_chk_reg, s0_chk_log);
    s1_align = emul_ok(s1_chk_log) && align_ok(s1_chk_reg, s1_chk_log);
    i_align  = emul_ok(i_log2)     && align_ok(vs1, i_log2);

    d_range  = range_ok(d_chk_reg,  d_chk_log,  d_chk_nf);
    s0_range = range_ok(s0_chk_reg, s0_chk_log, s0_chk_nf);
    s1_range = range_ok(s1_chk_reg, s1_chk_log, s1_chk_nf);
    i_range  = range_ok(vs1, i_log2, 4'd1);

    // overlap uses the architectural operand widths
    d_ovl_s0 = ovl(vd, (f_single_dst_r ? 0 : d_log2), 1,
                   vs2, (f_single_s0_r ? 0 : s0_log2), 1);
    d_ovl_s1 = ovl(vd, (f_single_dst_r ? 0 : d_log2), 1,
                   (cls_r == C_GATHER && f_gather16_r) ? vs1 : s1_chk_reg,
                   (cls_r == C_GATHER && f_gather16_r) ? i_log2 :
                   (f_single_s1_r ? 0 : s1_log2), 1);
    d_ovl_v0 = (vd == 5'b0);

    // widening: a source may only overlap the highest part of the dest
    widen_ok_s0 = !d_ovl_s0 ||
                  ((s0_log2 >= 0) &&
                   (vs2 == (vd + regs_of(d_log2) - regs_of(s0_log2))));
    widen_ok_s1 = !d_ovl_s1 ||
                  ((s1_log2 >= 0) &&
                   (vs1 == (vd + regs_of(d_log2) - regs_of(s1_log2))));
    // narrowing: a source may only overlap the lowest part of the dest
    narrow_ok_s0 = !d_ovl_s0 || (vs2 == vd);

    //---- encoding-level checks -------------------------------------------
    vm_chk_r     = 1'b1;
    vstart_chk_r = 1'b1;
    size_chk_r   = 1'b1;
    align_chk_r  = 1'b1;
    ovl_chk_r    = 1'b1;
    fp_chk_r     = 1'b1;

    if (f_vm0_r) vm_chk_r = (vm == 1'b0);
    if (f_vm1_r) vm_chk_r = (vm == 1'b1);
    if (f_vstart0_r) vstart_chk_r = (rvv_vstart == 7'b0);

    if (f_widen_r) size_chk_r = size_chk_r &&
        ((lmul_l2 + 1) <= 3) && (rvv_vsew <= 3'd2);
    if (f_widen_w_r) size_chk_r = size_chk_r && ((lmul_l2 + 1) <= 3);
    if (f_narrow_r) size_chk_r = size_chk_r &&
        ((lmul_l2 + 1) <= 3) && (rvv_vsew <= 3'd2);
    // vsext/vzext legality is about the narrowed source: SEW must be wide
    // enough for the factor (source EEW = SEW/2^f >= 8 bit) and the source
    // EMUL = LMUL/2^f must still be at least mf8.
    if (f_ext_r != 0) size_chk_r = size_chk_r &&
        (rvv_vsew >= f_ext_r) && emul_ok(s0_log2);
    if (f_fp_cvt_w_r || f_fp_widen_r) size_chk_r = size_chk_r &&
        ((lmul_l2 + 1) <= 3) && (rvv_vsew <= 3'd2) && (rvv_vsew >= 3'd1);
    if (f_fp_narrow_r) size_chk_r = size_chk_r &&
        ((lmul_l2 + 1) <= 3) && (rvv_vsew <= 3'd2) && (rvv_vsew >= 3'd1);
    if (f_red_widen_r) size_chk_r = size_chk_r && (rvv_vsew <= 3'd2);
    if (f_fp_red_r) size_chk_r = size_chk_r && (rvv_vsew >= 3'd1);
    if (f_fp_redw_r) size_chk_r = size_chk_r &&
        (rvv_vsew >= 3'd1) && (rvv_vsew <= 3'd2);
    if (form_fp_r) size_chk_r = size_chk_r && (rvv_vsew >= 3'd1);

    // FP state / rounding mode
    if (form_fp_r) fp_chk_r = (cp0_fs != 2'b00) && (cp0_frm <= 3'd4);

    // vtype legality: vset*, whole-register and vmv<nr>r ignore vtype.
    // Mask logical instructions operate on raw mask bit positions independent
    // of SEW/LMUL (so a reserved vtype encoding without vill does not trap
    // them), but vill still makes every vtype-dependent vector op illegal.
    vtype_dep = !(cls_r == C_VSET || cls_r == C_VMVNR ||
                  (f_whole_r && (cls_r == C_LOAD || cls_r == C_STORE)));
    vtype_bad = rvv_vsew[2] || (rvv_vlmul == 3'b100);
    vtype_chk_r = !(vtype_dep &&
                    (rvv_vill || (vtype_bad && cls_r != C_MASKLOG)));

    // register alignment / range
    if (dstv_r) align_chk_r = align_chk_r && d_align && d_range;
    if (srcv0_r) align_chk_r = align_chk_r && s0_align && s0_range;
    if (srcv1_r && !(cls_r == C_GATHER && f_gather16_r))
        align_chk_r = align_chk_r && s1_align && s1_range;
    if (cls_r == C_GATHER && f_gather16_r)
        align_chk_r = align_chk_r && i_align && i_range;
    if (f_whole_r || f_vmvnr_r) align_chk_r = align_chk_r && nreg_ok;

    // destination/source overlap
    if (!mem_idx_ovl_ok) ovl_chk_r = 1'b0;
    if (f_noovl_s0_r && d_ovl_s0) ovl_chk_r = 1'b0;
    if (f_noovl_s1_r && d_ovl_s1) ovl_chk_r = 1'b0;
    if (cls_r != C_RED) begin
        if (f_widen_r && !f_widen_w_r) ovl_chk_r = ovl_chk_r && widen_ok_s0;
        if ((f_widen_r || f_widen_w_r) && srcv1_r)
            ovl_chk_r = ovl_chk_r && widen_ok_s1;
        if (f_narrow_r) ovl_chk_r = ovl_chk_r && narrow_ok_s0;
        if (f_ext_r != 0) ovl_chk_r = ovl_chk_r && widen_ok_s0;
        if (f_fp_cvt_w_r) ovl_chk_r = ovl_chk_r && widen_ok_s0;
        if (f_fp_widen_r && !f_fp_widen_w_r)
            ovl_chk_r = ovl_chk_r && widen_ok_s0;
        if (f_fp_widen_r && srcv1_r)
            ovl_chk_r = ovl_chk_r && widen_ok_s1;
        if (f_fp_narrow_r) ovl_chk_r = ovl_chk_r && narrow_ok_s0;
    end

    // masked destination must not overlap v0
    if (!vm && dstv_r && !f_maskdst_r && !f_reduce_r && d_ovl_v0)
        ovl_chk_r = 1'b0;

    // vadc/vsbc cannot write v0
    if (f_vd_nz_r && (vd == 5'b0)) ovl_chk_r = 1'b0;

    //------------------------------------------------------------------
    // Per-role EEW/EMUL metadata
    //
    // The engine descriptors carry the absolute operand widths, not just
    // the ISA-level SEW/LMUL.  Each role starts at SEW/LMUL and the family
    // rules below apply the same widening/narrowing/ext/index/mask/single
    // roles the legality checks above use.  Non-vector instructions are
    // gated to 0/0 at the outputs.
    //------------------------------------------------------------------
    md_d_eew_l2  = sew_l2;
    md_d_emul_l  = lmul_l2;
    md_s0_eew_l2 = sew_l2;
    md_s0_emul_l = lmul_l2;
    md_s1_eew_l2 = sew_l2;
    md_s1_emul_l = lmul_l2;
    md_nreg_log  = (nreg == 4'd1) ? 0 : (nreg == 4'd2) ? 1 :
                   (nreg == 4'd4) ? 2 : (nreg == 4'd8) ? 3 : 0;

    // arithmetic effective-width factors
    if (f_widen_r || f_fp_widen_r || f_fp_cvt_w_r) begin
        md_d_eew_l2 = sew_l2 + 1;
        md_d_emul_l = lmul_l2 + 1;
    end
    if (f_widen_w_r || f_narrow_r || f_fp_widen_w_r || f_fp_narrow_r) begin
        md_s0_eew_l2 = sew_l2 + 1;
        md_s0_emul_l = lmul_l2 + 1;
    end
    if (f_ext_r != 3'd0) begin
        md_s0_eew_l2 = sew_l2 - {29'd0, f_ext_r};
        md_s0_emul_l = lmul_l2 - {29'd0, f_ext_r};
    end

    // reductions: scalar destination and accumulator in element 0 of one
    // register; widening reductions widen both by one element width, while
    // the vs2 source group stays at SEW/LMUL.
    if (cls_r == C_RED) begin
        md_d_eew_l2  = (f_red_widen_r || f_fp_redw_r) ? (sew_l2 + 1) : sew_l2;
        md_d_emul_l  = 0;
        md_s1_eew_l2 = (f_red_widen_r || f_fp_redw_r) ? (sew_l2 + 1) : sew_l2;
        md_s1_emul_l = 0;
    end

    // memory forms
    if (cls_r == C_LOAD || cls_r == C_STORE) begin
        if (f_whole_r) begin
            // whole-register access ignores vtype: EEW is the encoded width,
            // EMUL is the register count.
            md_d_eew_l2  = 3 + {28'd0, width_l2};
            md_d_emul_l  = md_nreg_log;
            md_s1_eew_l2 = 3 + {28'd0, width_l2};
            md_s1_emul_l = md_nreg_log;
        end
        else if (f_maskmem_r) begin
            // mask load/store: EEW=8, EMUL=m1
            md_d_eew_l2  = 3;
            md_d_emul_l  = 0;
            md_s1_eew_l2 = 3;
            md_s1_emul_l = 0;
        end
        else if (mop == 2'b01 || mop == 2'b11) begin
            // indexed: data stays SEW/LMUL, vs2 index uses width/i_log2
            md_d_eew_l2  = sew_l2;
            md_d_emul_l  = lmul_l2;
            md_s1_eew_l2 = sew_l2;
            md_s1_emul_l = lmul_l2;
            md_s0_eew_l2 = 3 + {28'd0, width_l2};
            md_s0_emul_l = i_log2;
        end
        else begin
            // unit-stride / strided: data uses the encoded memory width and
            // the d_log2 group
            md_d_eew_l2  = 3 + {28'd0, width_l2};
            md_d_emul_l  = d_log2;
            md_s1_eew_l2 = 3 + {28'd0, width_l2};
            md_s1_emul_l = d_log2;
        end
    end

    // gather16: vs1 index is 16-bit with i_log2 group
    if ((cls_r == C_GATHER) && f_gather16_r) begin
        md_s1_eew_l2 = 4;
        md_s1_emul_l = i_log2;
    end

    // vmv<nr>r.v: destination and vs2 source both cover NREG registers
    if (f_vmvnr_r) begin
        md_d_eew_l2  = sew_l2;
        md_d_emul_l  = md_nreg_log;
        md_s0_eew_l2 = sew_l2;
        md_s0_emul_l = md_nreg_log;
    end

    // single-register roles (mask destination/source, scalar element
    // transfers, vcompress vs1): EMUL m1, EEW kept at the role's SEW
    if (f_single_dst_r) md_d_emul_l  = 0;
    if (f_single_s0_r)  md_s0_emul_l = 0;
    if (f_single_s1_r)  md_s1_emul_l = 0;
end

//------------------------------------------------------------------------------
// 4. outputs
//------------------------------------------------------------------------------
assign vec_vld     = vld_r;
assign vec_illegal = vld_r && !(op_legal_r && vm_chk_r && vstart_chk_r &&
                                vtype_chk_r && size_chk_r && align_chk_r &&
                                ovl_chk_r && fp_chk_r);
// Encoding legality on its own: the table hit plus the vm constraint, which is
// part of the encoding rather than of the operands.  Size, alignment, overlap
// and FP availability are excluded because they depend on vtype and on register
// indices; mixing all of it into one verdict is what let a table entry that gave
// vmseq the wrong operation hide behind an unrelated check.  The legality
// oracle test compares this against the ratified ISA.
// nreg_ok belongs here rather than with the alignment checks: the nf field of a
// whole-register access spells the register count, so an nf of 3 is not a
// misaligned encoding, it is an encoding that does not exist.
assign vec_op_legal = op_legal_r && vm_chk_r && nreg_ok;
assign vec_grp     = grp_r;
assign vec_eu      = eu_r;
assign vec_func    = func_r;
assign vec_vset    = vset_r;
assign vec_vsetvl  = vsetvl_r;
assign vec_vset_imm= vset_imm_r;
assign vec_imm_zero= imm_zero_r;

//----------------------------------------------------------------------
// The OPIVI immediate is not always signed
//
// Most .vi forms carry a sign-extended 5-bit immediate, but the shift, rotate
// and index forms do not:
//
//   vsll/vsrl/vsra/vssrl/vssra.vi, vnsrl/vnsra.wi, vnclip/vnclipu.wi
//       zero-extended 5-bit shift amount
//   vrgather.vi, vslideup.vi, vslidedown.vi
//       zero-extended 5-bit element index
//   vror.vi
//       six bits: the amount does not fit in the field, so imm[5] is the low
//       bit of funct6 -- 010100 is the imm[5]=0 half and 010101 the imm[5]=1
//       half of the same instruction
//
// Sign-extending all of them turns vsrl.vi ... 24 at e32 into a shift by 8 and
// vror.vi ... 32 into a rotate by 0, so the kind travels with the decode.
//----------------------------------------------------------------------
localparam [1:0] IMM_SIGNED5   = 2'd0,
                 IMM_UNSIGNED5 = 2'd1,
                 IMM_ROTATE6   = 2'd2;

reg  [1:0] imm_kind_r;   // in the decode always block

always @(*) begin
    imm_kind_r = IMM_SIGNED5;
    if (form == 3'b011) begin            // OPIVI
        if ((funct6 == 6'h14) || (funct6 == 6'h15))
            imm_kind_r = IMM_ROTATE6;    // vror.vi, both halves
        else if (funct6 == 6'h0c ||    // vrgather.vi
                 funct6 == 6'h0e ||    // vslideup.vi
                 funct6 == 6'h0f ||    // vslidedown.vi
                 funct6 == 6'h25 ||    // vsll.vi
                 funct6 == 6'h28 ||    // vsrl.vi
                 funct6 == 6'h29 ||    // vsra.vi
                 funct6 == 6'h2a ||    // vssrl.vi
                 funct6 == 6'h2b ||    // vssra.vi
                 funct6 == 6'h2c ||    // vnsrl.wi
                 funct6 == 6'h2d ||    // vnsra.wi
                 funct6 == 6'h2e ||    // vnclipu.wi
                 funct6 == 6'h2f ||    // vnclip.wi
                 funct6 == 6'h35)      // vwsll.vi
            imm_kind_r = IMM_UNSIGNED5;
    end
end

assign vec_imm_kind = imm_kind_r;

assign vec_dstv_vld      = dstv_r;
assign vec_dstv_late_vld = dstv_late_r;
assign vec_dste_vld      = dste_r;
assign vec_dst0_vld      = dst0_r;
assign vec_dstf_vld      = dstf_r;
assign vec_srcv0_vld     = srcv0_r;
assign vec_srcv1_vld     = srcv1_r;
assign vec_srcv2_vld     = srcv2_r;
assign vec_srcvm_vld     = srcvm_r;
assign vec_srcv0_reg     = srcv0_reg_r;
assign vec_srcv1_reg     = srcv1_reg_r;
assign vec_srcv2_reg     = srcv2_reg_r;
assign vec_src0_vld      = src0_r;
assign vec_src1_vld      = src1_r;
assign vec_src1_imm_vld  = src1_imm_r;
assign vec_srcf1_vld     = srcf1_r;

// Per-operand metadata is meaningful only for vector arithmetic/memory
// operations; non-vector and vset/vsetvl/vsetivli decode to 0/0.
wire   md_vld = vld_r && (cls_r != C_VSET);
assign vec_dst_eew  = md_vld ? enc_eew(md_d_eew_l2)   : 3'd0;
assign vec_dst_emul = md_vld ? enc_emul(md_d_emul_l)  : 3'd0;
assign vec_s0_eew   = md_vld ? enc_eew(md_s0_eew_l2)  : 3'd0;
assign vec_s0_emul  = md_vld ? enc_emul(md_s0_emul_l) : 3'd0;
assign vec_s1_eew   = md_vld ? enc_eew(md_s1_eew_l2)  : 3'd0;
assign vec_s1_emul  = md_vld ? enc_emul(md_s1_emul_l) : 3'd0;
endmodule
