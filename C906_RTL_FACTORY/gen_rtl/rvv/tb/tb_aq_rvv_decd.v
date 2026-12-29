`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_rvv_decd unit test -- RVV 1.0 encode/decode, operand set and legality
//
//  1. every reserved OP-V (funct3, funct6) point must trap
//  2. directed cases for all instruction classes, operand sets and EU/func
//  3. SEW/LMUL, widening/narrowing, alignment, overlap, vstart, FS/frm,
//     whole-register / mask memory, vill exemptions
//------------------------------------------------------------------------------
module tb_aq_rvv_decd;

reg  [31:0] inst;
reg         vill;
reg  [2:0]  vsew, vlmul;
reg  [6:0]  vstart;
reg  [2:0]  frm;
reg  [1:0]  fs;

wire        vld, ill;
wire [3:0]  grp;
wire [2:0]  form;
wire [9:0]  eu;
wire [19:0] func;
wire        vset, vsetvl, vset_imm, imm_zero;
wire [1:0]  imm_kind;
wire        vm;
wire [4:0]  vd, vs1, vs2;
wire [2:0]  width, nf;
wire [1:0]  mop;
wire        mew, ff;
wire [4:0]  lumop;
wire        dv, dl, de, d0, df;
wire        s0, s1, s2, sm;
wire [4:0]  r0, r1, r2;
wire        a0, a1, ai, af;
wire        ld, st;
wire [2:0]  md_d_eew, md_d_emul, md_s0_eew, md_s0_emul, md_s1_eew, md_s1_emul;

integer errors;

aq_rvv_decd dut (
    .inst(inst), .rvv_vill(vill), .rvv_vsew(vsew), .rvv_vlmul(vlmul),
    .rvv_vstart(vstart), .cp0_frm(frm), .cp0_fs(fs),
    .vec_vld(vld), .vec_illegal(ill), .vec_op_legal(), .vec_grp(grp),
    .vec_form(form),
    .vec_eu(eu), .vec_func(func), .vec_vset(vset), .vec_vsetvl(vsetvl),
    .vec_vset_imm(vset_imm), .vec_imm_zero(imm_zero),
    .vec_imm_kind(imm_kind),
    .vec_vm(vm), .vec_vd(vd), .vec_vs1(vs1),
    .vec_vs2(vs2), .vec_width(width), .vec_nf(nf), .vec_mop(mop),
    .vec_mew(mew), .vec_ff(ff), .vec_lumop(lumop),
    .vec_dstv_vld(dv), .vec_dstv_late_vld(dl), .vec_dste_vld(de),
    .vec_dst0_vld(d0), .vec_dstf_vld(df),
    .vec_srcv0_vld(s0), .vec_srcv1_vld(s1), .vec_srcv2_vld(s2),
    .vec_srcvm_vld(sm), .vec_srcv0_reg(r0), .vec_srcv1_reg(r1),
    .vec_srcv2_reg(r2), .vec_src0_vld(a0), .vec_src1_vld(a1),
    .vec_src1_imm_vld(ai), .vec_srcf1_vld(af),
    .vec_lsu_load(ld), .vec_lsu_store(st),
    .vec_dst_eew(md_d_eew), .vec_dst_emul(md_d_emul),
    .vec_s0_eew(md_s0_eew), .vec_s0_emul(md_s0_emul),
    .vec_s1_eew(md_s1_eew), .vec_s1_emul(md_s1_emul)
);

//------------------------------------------------------------------------------
// Decode / execute agreement harness
//
// aq_rvv_decd decides legality; aq_rvv_uop_map decides what the engine will
// actually run.  They are two independently hand-kept tables and nothing
// related them.  The sweep below asserts the one direction that must always
// hold -- everything the engine executes must decode as legal, so a supported
// op can never come back as an illegal-instruction trap -- over the whole
// OP-V arithmetic encoding space.
//
// It deliberately does NOT cover the other P0-3 failure mode, where funct6
// 0x18 (vmseq) was mapped onto the vsltu operation.  Both encodings are legal
// and both write a mask, so legality and destination form agree; only the
// encoding->operation identity is wrong.  No invariant over these two tables
// can see that, which is why the replacement for them is one generated table
// rather than another hand-kept cross-check.
//------------------------------------------------------------------------------
reg  [2:0]  um_form;
reg  [5:0]  um_f6;
reg         um_vm;
reg  [4:0]  um_vs2, um_vs1, um_vd;
reg  [2:0]  um_vsew, um_vlmul;
reg  [7:0]  um_vl;
reg  [6:0]  um_vstart;
wire        um_sup;
wire [7:0]  um_op;
wire [2:0]  um_sew, um_lmul;
wire [7:0]  um_vl_o;
wire [6:0]  um_vstart_o;
wire        um_vm_o, um_scalar;
wire [4:0]  um_vd_o, um_vs2_o, um_vs1_o;
integer     xf, xf6, xvmi, xv2, x_lns;
// legal-but-not-executable encodings, per (form, funct6): the list the
// NOTE below summarises as a single number
integer     x_miss[0:6][0:63];
reg  [2:0]  x_frm3;
reg  [4:0]  x_v2sel;

aq_rvv_uop_map um (
    .form(um_form), .funct6(um_f6), .vm(um_vm),
    .vs2(um_vs2), .vs1(um_vs1), .vd(um_vd),
    .vsew(um_vsew), .vlmul(um_vlmul), .vl(um_vl), .vstart(um_vstart),
    .dst_eew(3'd2), .dst_emul(3'd0),
    .s0_eew(3'd2), .s0_emul(3'd0),
    .s1_eew(3'd2), .s1_emul(3'd0),
    .supported(um_sup), .uop_op(um_op), .uop_sew(um_sew),
    .uop_vlmul(um_lmul), .uop_vl(um_vl_o), .uop_vstart(um_vstart_o),
    .uop_vm(um_vm_o), .uop_vd(um_vd_o), .uop_vs2(um_vs2_o),
    .uop_vs1(um_vs1_o), .uop_scalar_en(um_scalar),
    .uop_vd_eew(), .uop_vd_emul(),
    .uop_vs2_eew(), .uop_vs2_emul(),
    .uop_vs1_eew(), .uop_vs1_emul());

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

// spec 1.0 ch.16/17 legal funct6 per operand form
localparam [63:0] M_OPIVV = 64'h0023ffaf3fbf5ef7,
                  M_OPFVV = 64'hf15fff111b0d07ff,
                  M_OPMVV = 64'hbdffaaffff950fff,
                  M_OPIVI = 64'h0020ffa3f3b3de09,
                  M_OPIVX = 64'h0020ffafffbfdeff,
                  M_OPFVF = 64'hf155ff93bb81c755,
                  M_OPMVX = 64'hfdffaaff0001cf00;

function [31:0] opv;
    input [2:0] f3;
    input [5:0] f6;
    input       v;
    input [4:0] a2, a1, d;
    begin
        opv = {f6, v, a2, a1, f3, d, 7'b1010111};
    end
endfunction

function [31:0] memop;
    input       store;
    input [2:0] f_nf;
    input       f_mew;
    input [1:0] f_mop;
    input       v;
    input [4:0] f20;
    input [4:0] rs1;
    input [2:0] f_width;
    input [4:0] d;
    begin
        memop = {f_nf, f_mew, f_mop, v, f20, rs1, f_width, d,
                 store ? 7'b0100111 : 7'b0000111};
    end
endfunction

task setv;
    input [2:0] sew, lmul;
    input [6:0] start;
    begin
        vsew = sew; vlmul = lmul; vstart = start;
        vill = 1'b0; frm = 3'b000; fs = 2'b11;
    end
endtask

task chk_ef;
    input [255:0] nm;
    input         e_ill;
    input [9:0]   e_eu;
    input [19:0]  e_func;
    begin
        #1;
        if (vld !== 1'b1 || ill !== e_ill ||
            (!e_ill && (eu !== e_eu || func !== e_func))) begin
            $display("FAIL %0s: vld=%b ill=%b eu=%h/%h func=%h/%h",
                     nm, vld, ill, eu, e_eu, func, e_func);
            errors = errors + 1;
        end
    end
endtask

task chk_val;
    input [255:0] nm;
    input         e_dv, e_dl, e_de, e_d0, e_df;
    input         e_s0, e_s1, e_s2, e_sm;
    input         e_a0, e_a1, e_ai, e_af;
    input         e_ld, e_st;
    begin
        #1;
        if ({dv,dl,de,d0,df,s0,s1,s2,sm,a0,a1,ai,af,ld,st} !==
            {e_dv,e_dl,e_de,e_d0,e_df,e_s0,e_s1,e_s2,e_sm,e_a0,e_a1,e_ai,e_af,e_ld,e_st}) begin
            $display("FAIL %0s valids: dv dl de d0 df s0 s1 s2 sm a0 a1 ai af ld st = %b",
                     nm, dv,dl,de,d0,df,s0,s1,s2,sm,a0,a1,ai,af,ld,st);
            errors = errors + 1;
        end
    end
endtask

task chk_regs;
    input [255:0] nm;
    input [4:0] e_r0, e_r1, e_r2;
    begin
        #1;
        if (r0 !== e_r0 || r1 !== e_r1 || r2 !== e_r2) begin
            $display("FAIL %0s regs: r0=%0d/%0d r1=%0d/%0d r2=%0d/%0d",
                     nm, r0,e_r0, r1,e_r1, r2,e_r2);
            errors = errors + 1;
        end
    end
endtask

task chk_md;
    input [255:0] nm;
    input [2:0] e_de, e_dm, e_s0e, e_s0m, e_s1e, e_s1m;
    begin
        #1;
        if (md_d_eew !== e_de || md_d_emul !== e_dm ||
            md_s0_eew !== e_s0e || md_s0_emul !== e_s0m ||
            md_s1_eew !== e_s1e || md_s1_emul !== e_s1m) begin
            $display("FAIL %0s metadata: d=%0d/%0d s0=%0d/%0d s1=%0d/%0d exp d=%0d/%0d s0=%0d/%0d s1=%0d/%0d",
                     nm, md_d_eew, md_d_emul, md_s0_eew, md_s0_emul,
                     md_s1_eew, md_s1_emul,
                     e_de, e_dm, e_s0e, e_s0m, e_s1e, e_s1m);
            errors = errors + 1;
        end
    end
endtask

integer f, c;
reg [63:0] mask;

initial begin
    errors = 0;
    setv(3'd2, 3'd0, 7'd0);

    //--------------------------------------------------------------
    // reserved OP-V encodings must trap for every field combination
    //--------------------------------------------------------------
    for (f = 0; f < 7; f = f + 1) begin
        case (f)
        0: mask = M_OPIVV; 1: mask = M_OPFVV; 2: mask = M_OPMVV;
        3: mask = M_OPIVI; 4: mask = M_OPIVX; 5: mask = M_OPFVF;
        default: mask = M_OPMVX;
        endcase
        for (c = 0; c < 64; c = c + 1) begin
            if (!mask[c]) begin
                inst = opv(f[2:0], c[5:0], 1'b1, 5'd0, 5'd0, 5'd1);
                #1;
                if (vld !== 1'b1 || ill !== 1'b1) begin
                    $display("FAIL reserved f3=%0d f6=%02h: vld=%b ill=%b", f, c, vld, ill);
                    errors = errors + 1;
                end
            end
        end
    end

    //--------------------------------------------------------------
    // integer binary / compare / mask
    //--------------------------------------------------------------
    setv(3'd2, 3'd0, 7'd0);
    inst = opv(3'b000, 6'h00, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vadd.vv", 0, EU_VALU, {3'b000,6'h00,1'b1,5'd3,5'b0});
    chk_val("vadd.vv", 1,0,0,0,0, 1,1,0,0, 0,0,0,0, 0,0);
    chk_regs("vadd.vv", 5'd2, 5'd3, 5'd1);
    inst = opv(3'b000, 6'h00, 1'b0, 5'd2, 5'd3, 5'd1);
    chk_val("vadd.vv v0.t", 1,0,0,0,0, 1,1,1,1, 0,0,0,0, 0,0);
    inst = opv(3'b100, 6'h00, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vadd.vx", 0, EU_VALU, {3'b100,6'h00,1'b1,5'd3,5'b0});
    chk_val("vadd.vx", 1,0,0,0,0, 1,0,0,0, 0,1,0,0, 0,0);
    if (imm_zero !== 1'b0) begin
        $display("FAIL vadd.vi imm_zero"); errors = errors + 1;
    end
    inst = opv(3'b011, 6'h03, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vrsub.vi", 0, EU_VALU, {3'b011,6'h03,1'b1,5'd3,5'b0});
    chk_val("vrsub.vi", 1,0,0,0,0, 1,0,0,0, 0,0,1,0, 0,0);
    inst = opv(3'b000, 6'h09, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vand.vv", 0, EU_VMISC, {3'b000,6'h09,1'b1,5'd3,5'b0});
    inst = opv(3'b000, 6'h25, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vsll.vv", 0, EU_VSHIFT, {3'b000,6'h25,1'b1,5'd3,5'b0});
    inst = opv(3'b010, 6'h20, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vdivu.vv", 0, EU_VDIVU, {3'b010,6'h20,1'b1,5'd3,5'b0});
    inst = opv(3'b010, 6'h2d, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vmacc.vv", 0, EU_VMULU, {3'b010,6'h2d,1'b1,5'd3,5'b0});
    chk_val("vmacc.vv", 1,0,0,0,0, 1,1,1,0, 0,0,0,0, 0,0);
    inst = opv(3'b000, 6'h18, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vmseq.vv", 0, EU_VALU, {3'b000,6'h18,1'b1,5'd3,5'b0});
    chk_val("vmseq.vv", 1,0,0,0,0, 1,1,0,0, 0,0,0,0, 0,0);
    inst = opv(3'b000, 6'h18, 1'b0, 5'd2, 5'd3, 5'd0);
    chk_val("vmseq.vv v0.t vd=v0", 1,0,0,0,0, 1,1,1,1, 0,0,0,0, 0,0);

    // carry / merge / move
    inst = opv(3'b000, 6'h10, 1'b0, 5'd2, 5'd3, 5'd1);
    chk_ef("vadc.vvm", 0, EU_VALU, {3'b000,6'h10,1'b0,5'd3,5'b0});
    chk_val("vadc.vvm", 1,0,0,0,0, 1,1,0,1, 0,0,0,0, 0,0);
    inst = opv(3'b000, 6'h10, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vadc vm=1 illegal", 1, EU_VALU, {3'b000,6'h10,1'b1,5'd3,5'b0});
    inst = opv(3'b000, 6'h10, 1'b0, 5'd2, 5'd3, 5'd0);
    chk_ef("vadc vd=0 illegal", 1, EU_VALU, {3'b000,6'h10,1'b0,5'd3,5'b0});
    inst = opv(3'b000, 6'h11, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vmadc.vv", 0, EU_VALU, {3'b000,6'h11,1'b1,5'd3,5'b0});
    chk_val("vmadc.vv", 1,0,0,0,0, 1,1,0,0, 0,0,0,0, 0,0);
    inst = opv(3'b000, 6'h11, 1'b0, 5'd2, 5'd3, 5'd1);
    chk_val("vmadc.vvm", 1,0,0,0,0, 1,1,0,1, 0,0,0,0, 0,0);
    inst = opv(3'b000, 6'h17, 1'b0, 5'd2, 5'd3, 5'd1);
    chk_ef("vmerge.vvm", 0, EU_VMISC, {3'b000,6'h17,1'b0,5'd3,5'b0});
    chk_val("vmerge.vvm", 1,0,0,0,0, 1,1,0,1, 0,0,0,0, 0,0);
    inst = opv(3'b000, 6'h17, 1'b1, 5'd0, 5'd3, 5'd1);
    chk_ef("vmv.v.v", 0, EU_VMISC, {3'b000,6'h17,1'b1,5'd3,5'b0});
    chk_val("vmv.v.v", 1,0,0,0,0, 0,1,0,0, 0,0,0,0, 0,0);
    inst = opv(3'b000, 6'h17, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vmv.v.v vs2!=0 illegal", 1, EU_VMISC, {3'b000,6'h17,1'b1,5'd3,5'b0});
    inst = opv(3'b010, 6'h19, 1'b0, 5'd2, 5'd3, 5'd1);
    chk_ef("vmand vm=0 illegal", 1, EU_VMISC, {3'b010,6'h19,1'b0,5'd3,5'b0});
    inst = opv(3'b010, 6'h19, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vmand.mm", 0, EU_VMISC, {3'b010,6'h19,1'b1,5'd3,5'b0});
    chk_val("vmand.mm", 1,0,0,0,0, 1,1,0,0, 0,0,0,0, 0,0);
    chk_regs("vmand.mm", 5'd2, 5'd3, 5'd1);
    // mask-logical vtype: SEW/LMUL are irrelevant to raw mask bits, so a
    // reserved vsew/vlmul without vill is still legal; vill traps.
    setv(3'd2, 3'd0, 7'd0);
    vsew = 3'b100;  // reserved vsew, vill=0
    inst = opv(3'b010, 6'h19, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vmand.mm vsew=4 legal", 0, EU_VMISC, {3'b010,6'h19,1'b1,5'd3,5'b0});
    setv(3'd2, 3'b100, 7'd0);  // reserved vlmul, vill=0
    inst = opv(3'b010, 6'h1a, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vmor.mm vlmul=4 legal", 0, EU_VMISC, {3'b010,6'h1a,1'b1,5'd3,5'b0});
    vill = 1'b1;
    inst = opv(3'b010, 6'h1b, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vmxor.mm vill illegal", 1, EU_VMISC, {3'b010,6'h1b,1'b1,5'd3,5'b0});
    vill = 1'b0;

    // merge/move scalar source roles and vtype legality
    setv(3'd2, 3'd0, 7'd0);
    inst = opv(3'b100, 6'h17, 1'b0, 5'd2, 5'd3, 5'd1);   // vmerge.vxm
    chk_ef("vmerge.vxm", 0, EU_VMISC, {3'b100,6'h17,1'b0,5'd3,5'b0});
    chk_val("vmerge.vxm", 1,0,0,0,0, 1,0,0,1, 0,1,0,0, 0,0);
    chk_regs("vmerge.vxm", 5'd2, 5'd3, 5'd1);
    inst = opv(3'b011, 6'h17, 1'b0, 5'd2, 5'd16, 5'd1);  // vmerge.vim -16
    chk_ef("vmerge.vim", 0, EU_VMISC, {3'b011,6'h17,1'b0,5'd16,5'b0});
    chk_val("vmerge.vim", 1,0,0,0,0, 1,0,0,1, 0,0,1,0, 0,0);
    inst = opv(3'b100, 6'h17, 1'b1, 5'd0, 5'd3, 5'd1);   // vmv.v.x
    chk_ef("vmv.v.x", 0, EU_VMISC, {3'b100,6'h17,1'b1,5'd3,5'b0});
    chk_val("vmv.v.x", 1,0,0,0,0, 0,0,0,0, 0,1,0,0, 0,0);
    chk_regs("vmv.v.x", 5'd0, 5'd3, 5'd1);
    inst = opv(3'b011, 6'h17, 1'b1, 5'd0, 5'd15, 5'd1);  // vmv.v.i 15
    chk_ef("vmv.v.i", 0, EU_VMISC, {3'b011,6'h17,1'b1,5'd15,5'b0});
    chk_val("vmv.v.i", 1,0,0,0,0, 0,0,0,0, 0,0,1,0, 0,0);
    inst = opv(3'b000, 6'h17, 1'b0, 5'd2, 5'd3, 5'd0);   // vmerge vd=v0 illegal
    chk_ef("vmerge vd=v0 illegal", 1, EU_VMISC, {3'b000,6'h17,1'b0,5'd3,5'b0});
    inst = opv(3'b000, 6'h17, 1'b1, 5'd0, 5'd3, 5'd0);   // vmv vd=v0 legal
    chk_ef("vmv vd=v0 legal", 0, EU_VMISC, {3'b000,6'h17,1'b1,5'd3,5'b0});
    // merge and move keep full vtype legality
    vsew = 3'b100;  // reserved vsew, vill=0
    inst = opv(3'b000, 6'h17, 1'b0, 5'd2, 5'd3, 5'd1);
    chk_ef("vmerge vsew=4 illegal", 1, EU_VMISC, {3'b000,6'h17,1'b0,5'd3,5'b0});
    inst = opv(3'b000, 6'h17, 1'b1, 5'd0, 5'd3, 5'd1);
    chk_ef("vmv vsew=4 illegal", 1, EU_VMISC, {3'b000,6'h17,1'b1,5'd3,5'b0});
    setv(3'd2, 3'b100, 7'd0);  // reserved vlmul, vill=0
    inst = opv(3'b000, 6'h17, 1'b0, 5'd2, 5'd3, 5'd1);
    chk_ef("vmerge vlmul=4 illegal", 1, EU_VMISC, {3'b000,6'h17,1'b0,5'd3,5'b0});
    inst = opv(3'b000, 6'h17, 1'b1, 5'd0, 5'd3, 5'd1);
    chk_ef("vmv vlmul=4 illegal", 1, EU_VMISC, {3'b000,6'h17,1'b1,5'd3,5'b0});
    vill = 1'b1;
    inst = opv(3'b000, 6'h17, 1'b0, 5'd2, 5'd3, 5'd1);
    chk_ef("vmerge vill illegal", 1, EU_VMISC, {3'b000,6'h17,1'b0,5'd3,5'b0});
    inst = opv(3'b000, 6'h17, 1'b1, 5'd0, 5'd3, 5'd1);
    chk_ef("vmv vill illegal", 1, EU_VMISC, {3'b000,6'h17,1'b1,5'd3,5'b0});
    vill = 1'b0;
    setv(3'd2, 3'd0, 7'd0);

    // reductions read vs1[0], not vd
    inst = opv(3'b010, 6'h00, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vredsum.vs", 0, EU_VREDU, {3'b010,6'h00,1'b1,5'd3,5'b0});
    chk_val("vredsum.vs", 0,1,0,0,0, 1,0,1,0, 0,0,0,0, 0,0);
    chk_regs("vredsum.vs", 5'd2, 5'd3, 5'd3);

    // Stateful reductions and walker/stateful vstart legality (2e26):
    // reductions (integer, widening integer, FP and widening FP), vcompress,
    // viota and mask-prefix unary must trap on nonzero vstart; vid.v restarts
    // from vstart and must stay legal.  Reduction destination overlap with
    // both source operands is permitted because the result writes only vd[0]
    // after the source walk.
    setv(3'd2, 3'd0, 7'd0);
    vstart = 7'd1;
    inst = opv(3'b010, 6'h00, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vredsum vstart!=0 illegal", 1, EU_VREDU, {3'b010,6'h00,1'b1,5'd3,5'b0});
    inst = opv(3'b010, 6'h07, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vredmax vstart!=0 illegal", 1, EU_VREDU, {3'b010,6'h07,1'b1,5'd3,5'b0});
    inst = opv(3'b000, 6'h30, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vwredsumu vstart!=0 illegal", 1, EU_VREDU, {3'b000,6'h30,1'b1,5'd3,5'b0});
    inst = opv(3'b001, 6'h01, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vfredosum vstart!=0 illegal", 1, EU_VFALU, {3'b001,6'h01,1'b1,5'd3,5'b0});
    inst = opv(3'b001, 6'h31, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vfwredosum vstart!=0 illegal", 1, EU_VFALU, {3'b001,6'h31,1'b1,5'd3,5'b0});
    vstart = 7'd0;
    inst = opv(3'b010, 6'h00, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vredsum vstart0 legal", 0, EU_VREDU, {3'b010,6'h00,1'b1,5'd3,5'b0});
    inst = opv(3'b000, 6'h30, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vwredsumu vstart0 legal", 0, EU_VREDU, {3'b000,6'h30,1'b1,5'd3,5'b0});
    inst = opv(3'b001, 6'h01, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vfredosum vstart0 legal", 0, EU_VFALU, {3'b001,6'h01,1'b1,5'd3,5'b0});
    inst = opv(3'b001, 6'h31, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vfwredosum vstart0 legal", 0, EU_VFALU, {3'b001,6'h31,1'b1,5'd3,5'b0});
    inst = opv(3'b010, 6'h00, 1'b1, 5'd2, 5'd3, 5'd2);
    chk_ef("vredsum vd==vs2 legal", 0, EU_VREDU, {3'b010,6'h00,1'b1,5'd3,5'b0});
    inst = opv(3'b010, 6'h00, 1'b1, 5'd3, 5'd2, 5'd2);
    chk_ef("vredsum vd==vs1 legal", 0, EU_VREDU, {3'b010,6'h00,1'b1,5'd2,5'b0});

    // Walker/stateful nonzero-vstart legality and overlap constraints.
    setv(3'd2, 3'd0, 7'd0);
    vstart = 7'd1;
    inst = opv(3'b010, 6'h17, 1'b1, 5'd2, 5'd3, 5'd4);
    chk_ef("vcompress vstart!=0 illegal", 1, EU_VPERMU, {3'b010,6'h17,1'b1,5'd3,5'b0});
    inst = opv(3'b010, 6'h14, 1'b1, 5'd2, 5'h10, 5'd4);
    chk_ef("viota vstart!=0 illegal", 1, EU_VMISC, {3'b010,6'h14,1'b1,5'h10,5'b0});
    inst = opv(3'b010, 6'h14, 1'b1, 5'd2, 5'h01, 5'd4);
    chk_ef("vmsbf vstart!=0 illegal", 1, EU_VMISC, {3'b010,6'h14,1'b1,5'd1,5'b0});
    inst = opv(3'b010, 6'h14, 1'b1, 5'd2, 5'h02, 5'd4);
    chk_ef("vmsof vstart!=0 illegal", 1, EU_VMISC, {3'b010,6'h14,1'b1,5'd2,5'b0});
    inst = opv(3'b010, 6'h14, 1'b1, 5'd2, 5'h03, 5'd4);
    chk_ef("vmsif vstart!=0 illegal", 1, EU_VMISC, {3'b010,6'h14,1'b1,5'd3,5'b0});
    inst = opv(3'b010, 6'h14, 1'b1, 5'd0, 5'h11, 5'd4);
    chk_ef("vid vstart!=0 legal", 0, EU_VMISC, {3'b010,6'h14,1'b1,5'h11,5'b0});
    inst = opv(3'b000, 6'h0c, 1'b1, 5'd2, 5'd3, 5'd4);
    chk_ef("vrgather vstart!=0 legal", 0, EU_VPERMU, {3'b000,6'h0c,1'b1,5'd3,5'b0});
    inst = opv(3'b100, 6'h0e, 1'b1, 5'd2, 5'd3, 5'd4);
    chk_ef("vslideup vstart!=0 legal", 0, EU_VPERMU, {3'b100,6'h0e,1'b1,5'd3,5'b0});
    inst = opv(3'b100, 6'h0f, 1'b1, 5'd2, 5'd3, 5'd4);
    chk_ef("vslidedown vstart!=0 legal", 0, EU_VPERMU, {3'b100,6'h0f,1'b1,5'd3,5'b0});
    vstart = 7'd0;
    // vcompress also forbids destination overlap with either source: vs2 is
    // the data group, vs1 is the raw mask register.
    inst = opv(3'b010, 6'h17, 1'b1, 5'd4, 5'd2, 5'd2);
    chk_ef("vcompress dest==mask illegal", 1, EU_VPERMU, {3'b010,6'h17,1'b1,5'd2,5'b0});
    inst = opv(3'b010, 6'h17, 1'b1, 5'd2, 5'd3, 5'd2);
    chk_ef("vcompress dest==data illegal", 1, EU_VPERMU, {3'b010,6'h17,1'b1,5'd3,5'b0});

    //--------------------------------------------------------------
    // widening / narrowing
    //--------------------------------------------------------------
    setv(3'd2, 3'd0, 7'd0);
    inst = opv(3'b010, 6'h33, 1'b1, 5'd0, 5'd1, 5'd2);  // vwadd.vv
    chk_ef("vwadd.vv", 0, EU_VMULU, {3'b010,6'h33,1'b1,5'd1,5'b0});
    inst = opv(3'b010, 6'h33, 1'b1, 5'd0, 5'd1, 5'd1);  // dest v1 misaligned
    chk_ef("vwadd.vv vd odd illegal", 1, EU_VMULU, {3'b010,6'h33,1'b1,5'd1,5'b0});
    setv(3'd3, 3'd0, 7'd0);
    inst = opv(3'b010, 6'h33, 1'b1, 5'd0, 5'd1, 5'd2);
    chk_ef("vwadd SEW=64 illegal", 1, EU_VMULU, {3'b010,6'h33,1'b1,5'd1,5'b0});
    setv(3'd2, 3'd3, 7'd0);
    inst = opv(3'b010, 6'h33, 1'b1, 5'd0, 5'd1, 5'd8);
    chk_ef("vwadd LMUL=8 illegal", 1, EU_VMULU, {3'b010,6'h33,1'b1,5'd1,5'b0});
    setv(3'd2, 3'd0, 7'd0);
    inst = opv(3'b010, 6'h36, 1'b1, 5'd2, 5'd3, 5'd4); // vwaddu.w
    chk_ef("vwaddu.w", 0, EU_VMULU, {3'b010,6'h36,1'b1,5'd3,5'b0});
    inst = opv(3'b011, 6'h2c, 1'b1, 5'd0, 5'd1, 5'd0); // vnsrl.wi
    chk_ef("vnsrl.wi vd==vs2", 0, EU_VSHIFT, {3'b011,6'h2c,1'b1,5'd1,5'b0});
    inst = opv(3'b011, 6'h2c, 1'b1, 5'd2, 5'd1, 5'd3); // dest overlaps high part
    chk_ef("vnsrl vd!=vs2 overlap illegal", 1, EU_VSHIFT, {3'b011,6'h2c,1'b1,5'd1,5'b0});
    setv(3'd3, 3'd0, 7'd0);
    inst = opv(3'b011, 6'h2c, 1'b1, 5'd0, 5'd1, 5'd0);
    chk_ef("vnsrl SEW=64 illegal", 1, EU_VSHIFT, {3'b011,6'h2c,1'b1,5'd1,5'b0});
    // vzext/vsext narrow the *source*; SEW and LMUL describe the destination.
    // Selector pairs 2/3, 4/5, 6/7 give the factor 3, 2, 1 and the source group
    // is LMUL/2^f.  Neither the selector mapping nor the direction is visible
    // to an encoding oracle, every selector is a legal encoding, so both are
    // pinned here.  The cases this replaces asserted the reversed rule
    // (destination widened), which is what let the bug through.
    //
    // Overlap follows the widening rule: the source may only occupy the top of
    // the destination group, which means a fractional source EMUL can never
    // overlap, while a source sitting above the destination is fine.
    setv(3'd2, 3'd0, 7'd0);                                 // e32, m1
    inst = opv(3'b010, 6'h12, 1'b1, 5'd0, 5'd2, 5'd0);      // vzext.vf8 v0, v0
    chk_ef("vzext.vf8 e32 illegal", 1, EU_VPERMU, {3'b010,6'h12,1'b1,5'd2,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd0, 5'd3, 5'd0);      // vsext.vf8
    chk_ef("vsext.vf8 e32 illegal", 1, EU_VPERMU, {3'b010,6'h12,1'b1,5'd3,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd1, 5'd4, 5'd0);      // vzext.vf4, source e8
    chk_ef("vzext.vf4 e32 legal", 0, EU_VPERMU, {3'b010,6'h12,1'b1,5'd4,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd3, 5'd5, 5'd0);      // vsext.vf4, odd source
    chk_ef("vsext.vf4 e32 legal", 0, EU_VPERMU, {3'b010,6'h12,1'b1,5'd5,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd2, 5'd6, 5'd0);      // vzext.vf2
    chk_ef("vzext.vf2", 0, EU_VPERMU, {3'b010,6'h12,1'b1,5'd6,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd1, 5'd7, 5'd4);      // vsext.vf2, odd dest
    chk_ef("vsext.vf2 odd vd legal", 0, EU_VPERMU, {3'b010,6'h12,1'b1,5'd7,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd0, 5'd6, 5'd0);      // source under dest
    chk_ef("vzext.vf2 fractional overlap illegal", 1, EU_VPERMU, {3'b010,6'h12,1'b1,5'd6,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd0, 5'd1, 5'd0);      // selector 1
    chk_ef("vzext selector 1 illegal", 1, EU_VPERMU, {3'b010,6'h12,1'b1,5'd1,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd0, 5'd0, 5'd0);      // selector 0
    chk_ef("vzext selector 0 illegal", 1, EU_VPERMU, {3'b010,6'h12,1'b1,5'd0,5'b0});

    setv(3'd0, 3'd0, 7'd0);                                 // e8, m1
    inst = opv(3'b010, 6'h12, 1'b1, 5'd0, 5'd6, 5'd0);      // source EEW 4 bit
    chk_ef("vzext.vf2 e8 illegal", 1, EU_VPERMU, {3'b010,6'h12,1'b1,5'd6,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd0, 5'd4, 5'd0);      // source EEW 2 bit
    chk_ef("vzext.vf4 e8 illegal", 1, EU_VPERMU, {3'b010,6'h12,1'b1,5'd4,5'b0});

    setv(3'd1, 3'd0, 7'd0);                                 // e16, m1
    inst = opv(3'b010, 6'h12, 1'b1, 5'd0, 5'd2, 5'd0);      // vf8 needs SEW=64
    chk_ef("vzext.vf8 SEW16 illegal", 1, EU_VPERMU, {3'b010,6'h12,1'b1,5'd2,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd0, 5'd4, 5'd0);      // vf4 needs SEW>=32
    chk_ef("vzext.vf4 SEW16 illegal", 1, EU_VPERMU, {3'b010,6'h12,1'b1,5'd4,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd1, 5'd6, 5'd0);      // vf2 source e8
    chk_ef("vzext.vf2 SEW16 legal", 0, EU_VPERMU, {3'b010,6'h12,1'b1,5'd6,5'b0});

    setv(3'd1, 3'd3, 7'd0);                                 // e16, m8
    inst = opv(3'b010, 6'h12, 1'b1, 5'd4, 5'd6, 5'd0);      // source EMUL m4, top
    chk_ef("vzext.vf2 src aligned legal", 0, EU_VPERMU, {3'b010,6'h12,1'b1,5'd6,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd5, 5'd6, 5'd0);      // m4 group misaligned
    chk_ef("vzext.vf2 src misaligned illegal", 1, EU_VPERMU, {3'b010,6'h12,1'b1,5'd6,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd0, 5'd6, 5'd0);      // source under dest
    chk_ef("vzext.vf2 low overlap illegal", 1, EU_VPERMU, {3'b010,6'h12,1'b1,5'd6,5'b0});

    setv(3'd3, 3'd3, 7'd0);                                 // e64, m8
    inst = opv(3'b010, 6'h12, 1'b1, 5'd7, 5'd2, 5'd0);      // vf8 source EMUL m1, top
    chk_ef("vsext.vf8 e64 m8 legal", 0, EU_VPERMU, {3'b010,6'h12,1'b1,5'd2,5'b0});

    setv(3'd3, 3'd5, 7'd0);                                 // e64, mf8
    inst = opv(3'b010, 6'h12, 1'b1, 5'd0, 5'd6, 5'd0);      // source EMUL mf16
    chk_ef("vzext.vf2 mf8 illegal", 1, EU_VPERMU, {3'b010,6'h12,1'b1,5'd6,5'b0});

    //--------------------------------------------------------------
    // gather / slide / compress / mask unary / iota / vid
    //--------------------------------------------------------------
    setv(3'd2, 3'd0, 7'd0);
    inst = opv(3'b011, 6'h0c, 1'b1, 5'd2, 5'd3, 5'd4);
    chk_ef("vrgather.vi", 0, EU_VPERMU, {3'b011,6'h0c,1'b1,5'd3,5'b0});
    if (imm_zero !== 1'b1) begin
        $display("FAIL vrgather.vi imm_zero"); errors = errors + 1;
    end
    inst = opv(3'b000, 6'h0c, 1'b1, 5'd2, 5'd3, 5'd2);
    chk_ef("vrgather.vv overlap illegal", 1, EU_VPERMU, {3'b000,6'h0c,1'b1,5'd3,5'b0});
    inst = opv(3'b000, 6'h0e, 1'b1, 5'd2, 5'd3, 5'd4);
    chk_ef("vrgatherei16", 0, EU_VPERMU, {3'b000,6'h0e,1'b1,5'd3,5'b0});
    // vrgatherei16 index EMUL is (16/SEW)*LMUL, not LMUL
    setv(3'd3, 3'd1, 7'd0);  // SEW=64, LMUL=2 -> index EMUL=1/2
    inst = opv(3'b000, 6'h0e, 1'b1, 5'd4, 5'd1, 5'd2);
    chk_ef("vrgatherei16 odd vs1 ok", 0, EU_VPERMU, {3'b000,6'h0e,1'b1,5'd1,5'b0});
    setv(3'd0, 3'd0, 7'd0);  // SEW=8, LMUL=1 -> index EMUL=2
    inst = opv(3'b000, 6'h0e, 1'b1, 5'd4, 5'd1, 5'd2);
    chk_ef("vrgatherei16 index misaligned illegal", 1, EU_VPERMU, {3'b000,6'h0e,1'b1,5'd1,5'b0});
    setv(3'd2, 3'd0, 7'd0);
    inst = opv(3'b100, 6'h0e, 1'b1, 5'd2, 5'd3, 5'd2);
    chk_ef("vslideup overlap illegal", 1, EU_VPERMU, {3'b100,6'h0e,1'b1,5'd3,5'b0});
    inst = opv(3'b100, 6'h0f, 1'b1, 5'd2, 5'd3, 5'd2);
    chk_ef("vslidedown overlap ok", 0, EU_VPERMU, {3'b100,6'h0f,1'b1,5'd3,5'b0});
    inst = opv(3'b010, 6'h17, 1'b1, 5'd2, 5'd3, 5'd2);
    chk_ef("vcompress dest==src illegal", 1, EU_VPERMU, {3'b010,6'h17,1'b1,5'd3,5'b0});
    inst = opv(3'b010, 6'h17, 1'b1, 5'd2, 5'd3, 5'd4);
    chk_ef("vcompress", 0, EU_VPERMU, {3'b010,6'h17,1'b1,5'd3,5'b0});
    chk_val("vcompress", 1,1,0,0,0, 1,1,0,0, 0,0,0,0, 0,0);
    inst = opv(3'b010, 6'h14, 1'b1, 5'd2, 5'd1, 5'd4);
    chk_ef("vmsbf", 0, EU_VMISC, {3'b010,6'h14,1'b1,5'd1,5'b0});
    inst = opv(3'b010, 6'h14, 1'b1, 5'd2, 5'd1, 5'd2);
    chk_ef("vmsbf dest==src illegal", 1, EU_VMISC, {3'b010,6'h14,1'b1,5'd1,5'b0});
    vstart = 7'd1;
    inst = opv(3'b010, 6'h14, 1'b1, 5'd2, 5'd1, 5'd4);
    chk_ef("vmsbf vstart!=0 illegal", 1, EU_VMISC, {3'b010,6'h14,1'b1,5'd1,5'b0});
    vstart = 7'd0;
    inst = opv(3'b010, 6'h14, 1'b1, 5'd2, 5'h10, 5'd4);
    chk_ef("viota", 0, EU_VMISC, {3'b010,6'h14,1'b1,5'h10,5'b0});
    inst = opv(3'b010, 6'h14, 1'b1, 5'd4, 5'h10, 5'd4);
    chk_ef("viota dest==src illegal", 1, EU_VMISC, {3'b010,6'h14,1'b1,5'h10,5'b0});
    inst = opv(3'b010, 6'h14, 1'b1, 5'd0, 5'h11, 5'd4);
    chk_ef("vid", 0, EU_VMISC, {3'b010,6'h14,1'b1,5'h11,5'b0});
    inst = opv(3'b010, 6'h14, 1'b1, 5'd2, 5'h11, 5'd4);
    chk_ef("vid vs2!=0 illegal", 1, EU_VMISC, {3'b010,6'h14,1'b1,5'h11,5'b0});
    inst = opv(3'b010, 6'h10, 1'b1, 5'd2, 5'h10, 5'd4);
    chk_ef("vcpop", 0, EU_VMISC, {3'b010,6'h10,1'b1,5'h10,5'b0});
    chk_val("vcpop", 0,0,0,1,0, 1,0,0,0, 0,0,0,0, 0,0);
    inst = opv(3'b010, 6'h10, 1'b1, 5'd2, 5'h11, 5'd4);
    chk_ef("vfirst", 0, EU_VMISC, {3'b010,6'h10,1'b1,5'h11,5'b0});
    vstart = 7'd2;
    inst = opv(3'b010, 6'h10, 1'b1, 5'd2, 5'h10, 5'd4);
    chk_ef("vcpop vstart!=0 illegal", 1, EU_VMISC, {3'b010,6'h10,1'b1,5'h10,5'b0});
    vstart = 7'd0;
    inst = opv(3'b010, 6'h14, 1'b1, 5'd4, 5'h10, 5'd4);
    chk_val("viota vd=v0 masked ok", 1,0,0,0,0, 1,0,0,0, 0,0,0,0, 0,0);
    inst = opv(3'b010, 6'h14, 1'b0, 5'd4, 5'h10, 5'd0);
    chk_ef("viota masked vd=v0 illegal", 1, EU_VMISC, {3'b010,6'h14,1'b0,5'h10,5'b0});

    // scalar moves
    inst = opv(3'b010, 6'h10, 1'b1, 5'd2, 5'd0, 5'd4);
    chk_ef("vmv.x.s", 0, EU_VPERMU, {3'b010,6'h10,1'b1,5'd0,5'b0});
    chk_val("vmv.x.s", 0,0,0,1,0, 1,0,0,0, 0,0,0,0, 0,0);
    inst = opv(3'b010, 6'h10, 1'b0, 5'd2, 5'd0, 5'd4);
    chk_ef("vmv.x.s vm=0 illegal", 1, EU_VPERMU, {3'b010,6'h10,1'b0,5'd0,5'b0});
    inst = opv(3'b110, 6'h10, 1'b1, 5'd0, 5'd3, 5'd4);
    chk_ef("vmv.s.x", 0, EU_VMISC, {3'b110,6'h10,1'b1,5'd3,5'b0});
    chk_val("vmv.s.x", 1,0,0,0,0, 0,0,0,0, 0,1,0,0, 0,0);
    inst = opv(3'b110, 6'h10, 1'b1, 5'd2, 5'd3, 5'd4);
    chk_ef("vmv.s.x vs2!=0 illegal", 1, EU_VMISC, {3'b110,6'h10,1'b1,5'd3,5'b0});

    // whole vector register move
    inst = opv(3'b011, 6'h27, 1'b1, 5'd8, 5'd3, 5'd4);
    chk_ef("vmv4r.v", 0, EU_VPERMU, {3'b011,6'h27,1'b1,5'd3,5'b0});
    chk_val("vmv4r.v", 1,0,0,0,0, 1,0,0,0, 0,0,0,0, 0,0);
    inst = opv(3'b011, 6'h27, 1'b1, 5'd8, 5'd2, 5'd4);
    chk_ef("vmv<nr>r bad simm illegal", 1, EU_VPERMU, {3'b011,6'h27,1'b1,5'd2,5'b0});
    inst = opv(3'b011, 6'h27, 1'b0, 5'd8, 5'd3, 5'd4);
    chk_ef("vmv<nr>r vm=0 illegal", 1, EU_VPERMU, {3'b011,6'h27,1'b0,5'd3,5'b0});
    inst = opv(3'b011, 6'h27, 1'b1, 5'd8, 5'd3, 5'd2);
    chk_ef("vmv4r vd misaligned illegal", 1, EU_VPERMU, {3'b011,6'h27,1'b1,5'd3,5'b0});
    vill = 1'b1;
    inst = opv(3'b011, 6'h27, 1'b1, 5'd8, 5'd3, 5'd4);
    chk_ef("vmv4r vill ok", 0, EU_VPERMU, {3'b011,6'h27,1'b1,5'd3,5'b0});
    vill = 1'b0;

    //--------------------------------------------------------------
    // floating point
    //--------------------------------------------------------------
    setv(3'd2, 3'd0, 7'd0);
    inst = opv(3'b001, 6'h00, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vfadd.vv", 0, EU_VFALU, {3'b001,6'h00,1'b1,5'd3,5'b0});
    chk_val("vfadd.vv", 1,0,1,0,0, 1,1,0,0, 0,0,0,0, 0,0);
    inst = opv(3'b101, 6'h00, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vfadd.vf", 0, EU_VFALU, {3'b101,6'h00,1'b1,5'd3,5'b0});
    chk_val("vfadd.vf", 1,0,1,0,0, 1,0,0,0, 0,0,0,1, 0,0);
    fs = 2'b00;
    inst = opv(3'b001, 6'h00, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vfadd FS=off illegal", 1, EU_VFALU, {3'b001,6'h00,1'b1,5'd3,5'b0});
    fs = 2'b11; frm = 3'd5;
    chk_ef("vfadd frm=5 illegal", 1, EU_VFALU, {3'b001,6'h00,1'b1,5'd3,5'b0});
    frm = 3'd0;
    setv(3'd0, 3'd0, 7'd0);
    inst = opv(3'b001, 6'h00, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vfadd SEW=8 illegal", 1, EU_VFALU, {3'b001,6'h00,1'b1,5'd3,5'b0});
    setv(3'd2, 3'd0, 7'd0);
    inst = opv(3'b001, 6'h08, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vfsgnj.vv", 0, EU_VFALU, {3'b001,6'h08,1'b1,5'd3,5'b0});
    chk_val("vfsgnj.vv dste=0", 1,0,0,0,0, 1,1,0,0, 0,0,0,0, 0,0);
    inst = opv(3'b001, 6'h13, 1'b1, 5'd2, 5'd0, 5'd1);
    chk_ef("vfsqrt", 0, EU_VFDSU, {3'b001,6'h13,1'b1,5'd0,5'b0});
    inst = opv(3'b001, 6'h13, 1'b1, 5'd2, 5'd4, 5'd1);
    chk_ef("vfrsqrt7", 0, EU_VFSPU, {3'b001,6'h13,1'b1,5'd4,5'b0});
    inst = opv(3'b001, 6'h13, 1'b1, 5'd2, 5'h10, 5'd1);
    chk_ef("vfclass", 0, EU_VFSPU, {3'b001,6'h13,1'b1,5'h10,5'b0});
    chk_val("vfclass dste=0", 1,0,0,0,0, 1,0,0,0, 0,0,0,0, 0,0);
    inst = opv(3'b001, 6'h12, 1'b1, 5'd2, 5'd0, 5'd1);
    chk_ef("vfcvt.xu.f.v", 0, EU_VFCVT, {3'b001,6'h12,1'b1,5'd0,5'b0});
    setv(3'd2, 3'd0, 7'd0);
    inst = opv(3'b001, 6'h12, 1'b1, 5'd0, 5'd8, 5'd2);
    chk_ef("vfwcvt.xu.f.v", 0, EU_VFCVT, {3'b001,6'h12,1'b1,5'd8,5'b0});
    inst = opv(3'b001, 6'h12, 1'b1, 5'd2, 5'h10, 5'd1);
    chk_ef("vfncvt.xu.f.w", 0, EU_VFCVT, {3'b001,6'h12,1'b1,5'h10,5'b0});
    setv(3'd3, 3'd0, 7'd0);
    inst = opv(3'b001, 6'h12, 1'b1, 5'd2, 5'd8, 5'd2);
    chk_ef("vfwcvt SEW=64 illegal", 1, EU_VFCVT, {3'b001,6'h12,1'b1,5'd8,5'b0});
    setv(3'd2, 3'd0, 7'd0);
    inst = opv(3'b101, 6'h10, 1'b1, 5'd0, 5'd3, 5'd4);
    chk_ef("vfmv.s.f", 0, EU_VFSPU, {3'b101,6'h10,1'b1,5'd3,5'b0});
    chk_val("vfmv.s.f", 1,0,0,0,0, 0,0,0,0, 0,0,0,1, 0,0);
    inst = opv(3'b001, 6'h10, 1'b1, 5'd2, 5'd0, 5'd4);
    chk_ef("vfmv.f.s", 0, EU_VFSPU, {3'b001,6'h10,1'b1,5'd0,5'b0});
    chk_val("vfmv.f.s", 0,0,0,0,1, 1,0,0,0, 0,0,0,0, 0,0);
    inst = opv(3'b101, 6'h17, 1'b0, 5'd2, 5'd3, 5'd4);
    chk_ef("vfmerge.vfm", 0, EU_VFSPU, {3'b101,6'h17,1'b0,5'd3,5'b0});
    inst = opv(3'b101, 6'h17, 1'b1, 5'd0, 5'd3, 5'd4);
    chk_ef("vfmv.v.f", 0, EU_VFSPU, {3'b101,6'h17,1'b1,5'd3,5'b0});

    //--------------------------------------------------------------
    // vset
    //--------------------------------------------------------------
    setv(3'd2, 3'd0, 7'd0);
    inst = 32'h0c007057;  // vsetvli
    chk_ef("vsetvli", 0, EU_CP0, 20'b0);
    chk_val("vsetvli", 0,0,0,1,0, 0,0,0,0, 0,1,0,0, 0,0);
    if (!(vset && !vsetvl && !vset_imm)) begin
        $display("FAIL vsetvli class flags"); errors = errors + 1;
    end
    inst = 32'h80007057;  // vsetvl
    chk_ef("vsetvl", 0, EU_CP0, 20'b0);
    chk_val("vsetvl", 0,0,0,1,0, 0,0,0,0, 1,1,0,0, 0,0);
    if (!(vset && vsetvl && !vset_imm)) begin
        $display("FAIL vsetvl class flags"); errors = errors + 1;
    end
    inst = 32'hc0007057;  // vsetivli
    chk_ef("vsetivli", 0, EU_CP0, 20'b0);
    chk_val("vsetivli", 0,0,0,1,0, 0,0,0,0, 0,0,1,0, 0,0);
    if (!(vset && !vsetvl && vset_imm)) begin
        $display("FAIL vsetivli class flags"); errors = errors + 1;
    end
    inst = 32'h82007057;  // vsetvl with reserved funct7 field
    chk_ef("vsetvl reserved", 1, EU_CP0, 20'b0);
    vill = 1'b1;
    inst = 32'h0c007057;
    chk_ef("vsetvli vill ok", 0, EU_CP0, 20'b0);
    vill = 1'b0;

    //--------------------------------------------------------------
    // vector memory
    //--------------------------------------------------------------
    setv(3'd2, 3'd0, 7'd0);
    inst = memop(0, 3'd0, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b110, 5'd1);
    chk_ef("vle32.v", 0, EU_VLSU, {1'b1,3'd0,1'b0,1'b0,2'b00,3'b110,1'b0,7'b0,1'b0});
    chk_val("vle32.v", 1,0,0,0,0, 0,0,0,0, 1,1,0,0, 1,0);
    inst = memop(0, 3'd0, 1'b1, 2'b00, 1'b1, 5'd0, 5'd5, 3'b110, 5'd1);
    chk_ef("vle32 mew=1 illegal", 1, EU_VLSU, 20'h0);
    inst = memop(0, 3'd0, 1'b0, 2'b00, 1'b0, 5'd0, 5'd5, 3'b110, 5'd1);
    chk_val("vle32.v v0.t", 1,0,0,0,0, 0,0,0,1, 1,1,0,0, 1,0);
    inst = memop(0, 3'd0, 1'b0, 2'b10, 1'b1, 5'd7, 5'd5, 3'b110, 5'd1);
    chk_val("vlse32.v stride", 1,0,0,0,0, 0,0,0,0, 1,1,0,0, 1,0);
    inst = memop(0, 3'd0, 1'b0, 2'b01, 1'b1, 5'd7, 5'd5, 3'b110, 5'd1);
    chk_val("vluxei32.v index", 1,0,0,0,0, 1,0,0,0, 1,1,0,0, 1,0);
    inst = memop(0, 3'd0, 1'b0, 2'b00, 1'b1, 5'b10000, 5'd5, 3'b110, 5'd1);
    chk_ef("vle32ff.v", 0, EU_VLSU, {1'b1,3'd0,1'b0,1'b1,2'b00,3'b110,1'b0,7'b0,1'b0});
    if (ff !== 1'b1) begin $display("FAIL vle32ff ff"); errors=errors+1; end
    inst = memop(1, 3'd0, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b000, 5'd1);
    chk_val("vse8.v", 0,0,0,0,0, 0,1,0,0, 1,1,0,0, 0,1);
    inst = memop(1, 3'd0, 1'b0, 2'b00, 1'b1, 5'b10000, 5'd5, 3'b000, 5'd1);
    chk_ef("vse8ff illegal", 1, EU_VLSU, 20'h0);
    inst = memop(1, 3'd0, 1'b0, 2'b00, 1'b0, 5'd0, 5'd5, 3'b000, 5'd1);
    chk_val("vse8.v v0.t", 0,0,0,0,0, 0,1,0,1, 1,1,0,0, 0,1);

    //--------------------------------------------------------------
    // store data operand: its group is sized by the memory EEW
    //--------------------------------------------------------------
    // A unit-stride/strided store carries its data in the vs3 field and spans
    // LMUL*EEW/SEW registers.  Sizing that group by SEW/LMUL instead rejected
    // legal stores and accepted stores whose group is too wide; both
    // directions are pinned here, plus the load side, which was already right.
    setv(3'd0, 3'd0, 7'd0);                                  // e8, m1
    inst = memop(1, 3'd0, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b111, 5'd1);
    chk_ef("vse64.v e8m1 vs3=1 illegal", 1, EU_VLSU, 20'h0);
    inst = memop(1, 3'd0, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b111, 5'd8);
    chk_ef("vse64.v e8m1 vs3=8 legal", 0, EU_VLSU,
           {1'b1,3'd0,1'b0,1'b0,2'b00,3'b111,1'b0,7'b0,1'b1});
    inst = memop(1, 3'd0, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b110, 5'd1);
    chk_ef("vse32.v e8m1 vs3=1 illegal", 1, EU_VLSU, 20'h0);
    inst = memop(1, 3'd0, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b110, 5'd4);
    chk_ef("vse32.v e8m1 vs3=4 legal", 0, EU_VLSU,
           {1'b1,3'd0,1'b0,1'b0,2'b00,3'b110,1'b0,7'b0,1'b1});
    inst = memop(0, 3'd0, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b111, 5'd1);
    chk_ef("vle64.v e8m1 vd=1 illegal", 1, EU_VLSU, 20'h0);
    inst = memop(0, 3'd0, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b111, 5'd8);
    chk_ef("vle64.v e8m1 vd=8 legal", 0, EU_VLSU,
           {1'b1,3'd0,1'b0,1'b0,2'b00,3'b111,1'b0,7'b0,1'b0});

    setv(3'd3, 3'd3, 7'd0);                                  // e64, m8
    inst = memop(1, 3'd0, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b000, 5'd1);
    chk_ef("vse8.v e64m8 vs3=1 legal", 0, EU_VLSU,
           {1'b1,3'd0,1'b0,1'b0,2'b00,3'b000,1'b0,7'b0,1'b1});
    inst = memop(1, 3'd0, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b110, 5'd8);
    chk_ef("vse32.v e64m8 vs3=8 legal", 0, EU_VLSU,
           {1'b1,3'd0,1'b0,1'b0,2'b00,3'b110,1'b0,7'b0,1'b1});
    inst = memop(1, 3'd0, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b110, 5'd1);
    chk_ef("vse32.v e64m8 vs3=1 illegal", 1, EU_VLSU, 20'h0);

    // mask load/store
    inst = memop(0, 3'd0, 1'b0, 2'b00, 1'b1, 5'b01011, 5'd5, 3'b000, 5'd1);
    chk_ef("vlm.v", 0, EU_VLSU, {1'b1,3'd0,1'b0,1'b0,2'b00,3'b000,1'b0,7'b0,1'b0});
    inst = memop(0, 3'd0, 1'b0, 2'b00, 1'b0, 5'b01011, 5'd5, 3'b000, 5'd1);
    chk_ef("vlm.v vm=0 illegal", 1, EU_VLSU, 20'h0);
    inst = memop(0, 3'd1, 1'b0, 2'b00, 1'b1, 5'b01011, 5'd5, 3'b000, 5'd1);
    chk_ef("vlm.v nf!=0 illegal", 1, EU_VLSU, 20'h0);
    inst = memop(1, 3'd0, 1'b0, 2'b00, 1'b1, 5'b01011, 5'd5, 3'b000, 5'd1);
    chk_ef("vsm.v", 0, EU_VLSU, {1'b1,3'd0,1'b0,1'b0,2'b00,3'b000,1'b0,7'b0,1'b1});

    // whole-register load/store.  M1 (2e0): the whole forms are
    // vtype-independent the way the ISA says -- the 2dx EEW==SEW trap is
    // gone together with its reason (2dz closed the AG's live SEW read:
    // the seq's seq_sew export, aq_core.v:2936, so the walk, the split
    // and the merge run at the captured EEW), and the e8 rows below run
    // under SEW=16 on purpose: EEW != SEW is the covered case now.
    setv(3'd1, 3'd0, 7'd0);           // SEW=16: vl1re16, then the e8 rows
    inst = memop(0, 3'd0, 1'b0, 2'b00, 1'b1, 5'b01000, 5'd5, 3'b101, 5'd1);
    chk_ef("vl1re16.v", 0, EU_VLSU, {1'b1,3'd0,1'b0,1'b0,2'b00,3'b101,1'b0,7'b0,1'b0});
    vill = 1'b1;
    chk_ef("vl1re16.v vill ok", 0, EU_VLSU, {1'b1,3'd0,1'b0,1'b0,2'b00,3'b101,1'b0,7'b0,1'b0});
    vill = 1'b0;
    inst = memop(0, 3'd0, 1'b0, 2'b00, 1'b1, 5'b01000, 5'd5, 3'b000, 5'd1);
    chk_ef("vl1re8 SEW!=EEW legal (2e0)", 0, EU_VLSU, {1'b1,3'd0,1'b0,1'b0,2'b00,3'b000,1'b0,7'b0,1'b0});
    inst = memop(0, 3'd1, 1'b0, 2'b00, 1'b1, 5'b01000, 5'd5, 3'b000, 5'd8);
    chk_ef("vl2r.v", 0, EU_VLSU, {1'b1,3'd1,1'b0,1'b0,2'b00,3'b000,1'b0,7'b0,1'b0});
    inst = memop(0, 3'd3, 1'b0, 2'b00, 1'b1, 5'b01000, 5'd5, 3'b000, 5'd4);
    chk_ef("vl4re8.v", 0, EU_VLSU, {1'b1,3'd3,1'b0,1'b0,2'b00,3'b000,1'b0,7'b0,1'b0});
    inst = memop(0, 3'd3, 1'b0, 2'b00, 1'b1, 5'b01000, 5'd5, 3'b000, 5'd2);
    chk_ef("vl4re8 vd misaligned illegal", 1, EU_VLSU, 20'h0);
    inst = memop(0, 3'd2, 1'b0, 2'b00, 1'b1, 5'b01000, 5'd5, 3'b000, 5'd4);
    chk_ef("vl<nr>r nreg=3 illegal", 1, EU_VLSU, 20'h0);
    inst = memop(1, 3'd0, 1'b0, 2'b00, 1'b1, 5'b01000, 5'd5, 3'b000, 5'd1);
    chk_ef("vs1r.v", 0, EU_VLSU, {1'b1,3'd0,1'b0,1'b0,2'b00,3'b000,1'b0,7'b0,1'b1});
    inst = memop(1, 3'd1, 1'b0, 2'b00, 1'b1, 5'b01000, 5'd5, 3'b000, 5'd8);
    chk_ef("vs2r.v", 0, EU_VLSU, {1'b1,3'd1,1'b0,1'b0,2'b00,3'b000,1'b0,7'b0,1'b1});
    setv(3'd2, 3'd0, 7'd0);           // SEW=32: the store width rule alone
    inst = memop(1, 3'd0, 1'b0, 2'b00, 1'b1, 5'b01000, 5'd5, 3'b110, 5'd1);
    chk_ef("vs1r width!=0 illegal", 1, EU_VLSU, 20'h0);

    // segment: EMUL*NFIELDS, field-group alignment and register range
    // M5 (2e4): segments are legal; the 2dw trap is gone.  The alignment is
    // to each field group's EMUL (vd + f*EMUL), not to EMUL*NFIELDS, while
    // EMUL*NFIELDS<=8 and vd+ceil(EMUL)*NFIELDS<=32 still bound the group.
    setv(3'd0, 3'd2, 7'd0);  // SEW=8, LMUL=4 -> EMUL=4
    inst = memop(0, 3'd1, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b000, 5'd8);
    chk_ef("vle8 segment nf=2 legal", 0, EU_VLSU,
           {1'b1,3'd1,1'b0,1'b0,2'b00,3'b000,1'b0,7'b0,1'b0});
    inst = memop(0, 3'd3, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b000, 5'd8);
    chk_ef("vle8 segment nf=4 span>8 illegal", 1, EU_VLSU, 20'h0);
    inst = memop(0, 3'd1, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b000, 5'd28);
    chk_ef("vle8 segment vd range illegal", 1, EU_VLSU, 20'h0);
    setv(3'd0, 3'd3, 7'd0);  // LMUL=8, nf=2 -> span 16
    inst = memop(0, 3'd1, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b000, 5'd0);
    chk_ef("vle8 LMUL8 nf=2 illegal", 1, EU_VLSU, 20'h0);
    // e32/m1 (EMUL=1): the fields start at vd + f; a three-field group is
    // legal and its FF load is a legal load form.
    setv(3'd2, 3'd0, 7'd0);
    inst = memop(0, 3'd2, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b110, 5'd8);
    chk_ef("vlseg3e32 legal", 0, EU_VLSU,
           {1'b1,3'd2,1'b0,1'b0,2'b00,3'b110,1'b0,7'b0,1'b0});
    inst = memop(0, 3'd1, 1'b0, 2'b00, 1'b1, 5'b10000, 5'd5, 3'b110, 5'd8);
    chk_ef("vlseg2e32ff legal", 0, EU_VLSU,
           {1'b1,3'd1,1'b0,1'b1,2'b00,3'b110,1'b0,7'b0,1'b0});
    // e64 at e32/m1 (EMUL=2): vd must be aligned to 2, and the two fields span
    // 4 registers (vd=28 still fits; vd=30 wraps past v31).
    inst = memop(0, 3'd1, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b111, 5'd9);
    chk_ef("vle64 segment vd=9 misaligned illegal", 1, EU_VLSU, 20'h0);
    inst = memop(0, 3'd1, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b111, 5'd8);
    chk_ef("vle64 segment vd=8 legal", 0, EU_VLSU,
           {1'b1,3'd1,1'b0,1'b0,2'b00,3'b111,1'b0,7'b0,1'b0});
    inst = memop(0, 3'd1, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b111, 5'd30);
    chk_ef("vle64 segment vd=30 range illegal", 1, EU_VLSU, 20'h0);
    // masked segment load may not target v0; the same vd=0 unmasked is legal.
    inst = memop(0, 3'd1, 1'b0, 2'b00, 1'b0, 5'd0, 5'd5, 3'b110, 5'd0);
    chk_ef("vlseg2e32 v0.t vd=0 illegal", 1, EU_VLSU, 20'h0);
    inst = memop(0, 3'd1, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b110, 5'd0);
    chk_ef("vlseg2e32 vm=1 vd=0 legal", 0, EU_VLSU,
           {1'b1,3'd1,1'b0,1'b0,2'b00,3'b110,1'b0,7'b0,1'b0});
    // indexed segment load: any overlap with the index group is reserved for
    // multi-field destinations; a disjoint index group is legal.
    setv(3'd2, 3'd0, 7'd0);
    inst = memop(0, 3'd1, 1'b0, 2'b01, 1'b1, 5'd8, 5'd5, 3'b110, 5'd8);
    chk_ef("vluxseg2e32 index overlaps vd illegal", 1, EU_VLSU, 20'h0);
    inst = memop(0, 3'd1, 1'b0, 2'b01, 1'b1, 5'd10, 5'd5, 3'b110, 5'd8);
    chk_ef("vluxseg2e32 index disjoint legal", 0, EU_VLSU,
           {1'b1,3'd1,1'b0,1'b0,2'b01,3'b110,1'b0,7'b0,1'b0});

    // reserved lumop/sumop, index alignment and whole-register range
    inst = memop(0, 3'd0, 1'b0, 2'b00, 1'b1, 5'd1, 5'd5, 3'b000, 5'd1);
    chk_ef("vle8 reserved lumop illegal", 1, EU_VLSU, 20'h0);
    inst = memop(1, 3'd0, 1'b0, 2'b00, 1'b1, 5'd1, 5'd5, 3'b000, 5'd1);
    chk_ef("vse8 reserved sumop illegal", 1, EU_VLSU, 20'h0);
    setv(3'd2, 3'd0, 7'd0);
    inst = memop(0, 3'd0, 1'b0, 2'b01, 1'b1, 5'd3, 5'd5, 3'b111, 5'd1);
    chk_ef("vluxei64 index misaligned illegal", 1, EU_VLSU, 20'h0);
    inst = memop(0, 3'd0, 1'b0, 2'b01, 1'b1, 5'd4, 5'd5, 3'b111, 5'd1);
    chk_ef("vluxei64 index ok", 0, EU_VLSU,
          {1'b1,3'd0,1'b0,1'b0,2'b01,3'b111,1'b0,7'b0,1'b0});
    inst = memop(0, 3'd3, 1'b0, 2'b00, 1'b1, 5'b01000, 5'd5, 3'b000, 5'd30);
    chk_ef("vl4re8 vd+nreg>32 illegal", 1, EU_VLSU, 20'h0);
    inst = memop(0, 3'd0, 1'b0, 2'b00, 1'b1, 5'b01011, 5'd5, 3'b000, 5'd1);
    chk_ef("vlm.v legal", 0, EU_VLSU,
          {1'b1,3'd0,1'b0,1'b0,2'b00,3'b000,1'b0,7'b0,1'b0});
    chk_val("vlm.v legal", 1,0,0,0,0, 0,0,0,0, 1,1,0,0, 1,0);

    // EMUL below 1/8 is a reserved memory encoding (SEW=64, LMUL=1/2)
    setv(3'd3, 3'd7, 7'd0);
    inst = memop(0, 3'd0, 1'b0, 2'b00, 1'b1, 5'd0, 5'd5, 3'b000, 5'd1);
    chk_ef("vle8 EMUL<1/8 illegal", 1, EU_VLSU, 20'h0);
    inst = memop(0, 3'd0, 1'b0, 2'b01, 1'b1, 5'd0, 5'd5, 3'b000, 5'd1);
    chk_ef("vluxei8 index EMUL<1/8 illegal", 1, EU_VLSU, 20'h0);

    // scalar FP load must stay with the FP decoder
    inst = 32'h00012087;  // flw f1, 0(x2)
    #1;
    if (vld !== 1'b0) begin $display("FAIL flw claimed by vector: vld=%b", vld); errors=errors+1; end
    inst = 32'h00013087;  // fld (width 011)
    #1;
    if (vld !== 1'b0) begin $display("FAIL fld claimed by vector: vld=%b", vld); errors=errors+1; end

    // vill traps ordinary vector ops but not vtype-independent ones
    vill = 1'b1;
    inst = opv(3'b000, 6'h00, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vadd vill illegal", 1, EU_VALU, {3'b000,6'h00,1'b1,5'd3,5'b0});
    vill = 1'b0;

    // vtype reserved
    vsew = 3'b100;
    inst = opv(3'b000, 6'h00, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vadd vsew=4 illegal", 1, EU_VALU, {3'b000,6'h00,1'b1,5'd3,5'b0});
    vsew = 3'd2; vlmul = 3'b100;
    inst = opv(3'b000, 6'h00, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vadd vlmul=4 illegal", 1, EU_VALU, {3'b000,6'h00,1'b1,5'd3,5'b0});
    vlmul = 3'd0;

    // LMUL alignment
    setv(3'd2, 3'd1, 7'd0);  // LMUL=2
    inst = opv(3'b000, 6'h00, 1'b1, 5'd2, 5'd4, 5'd2);
    chk_ef("vadd LMUL2 vd=2 ok", 0, EU_VALU, {3'b000,6'h00,1'b1,5'd4,5'b0});
    inst = opv(3'b000, 6'h00, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vadd LMUL2 vd=1 illegal", 1, EU_VALU, {3'b000,6'h00,1'b1,5'd3,5'b0});
    inst = opv(3'b000, 6'h00, 1'b1, 5'd1, 5'd3, 5'd2);
    chk_ef("vadd LMUL2 vs2=1 illegal", 1, EU_VALU, {3'b000,6'h00,1'b1,5'd3,5'b0});

    //--------------------------------------------------------------
    //--------------------------------------------------------------
    // Zvbb (vector bit manipulation) decode
    //--------------------------------------------------------------
    setv(3'd2, 3'd0, 7'd0);

    inst = opv(3'b000, 6'h01, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vandn.vv", 0, EU_VMISC, {3'b000,6'h01,1'b1,5'd3,5'b0});
    chk_val("vandn.vv", 1,0,0,0,0, 1,1,0,0, 0,0,0,0, 0,0);
    chk_regs("vandn.vv", 5'd2, 5'd3, 5'd1);
    inst = opv(3'b100, 6'h01, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vandn.vx", 0, EU_VMISC, {3'b100,6'h01,1'b1,5'd3,5'b0});
    chk_val("vandn.vx", 1,0,0,0,0, 1,0,0,0, 0,1,0,0, 0,0);

    inst = opv(3'b000, 6'h15, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vrol.vv", 0, EU_VSHIFT, {3'b000,6'h15,1'b1,5'd3,5'b0});
    chk_val("vrol.vv", 1,0,0,0,0, 1,1,0,0, 0,0,0,0, 0,0);
    inst = opv(3'b100, 6'h15, 1'b0, 5'd2, 5'd3, 5'd1);
    chk_ef("vrol.vx", 0, EU_VSHIFT, {3'b100,6'h15,1'b0,5'd3,5'b0});
    chk_val("vrol.vx", 1,0,0,0,0, 1,0,1,1, 0,1,0,0, 0,0);

    inst = opv(3'b000, 6'h14, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vror.vv", 0, EU_VSHIFT, {3'b000,6'h14,1'b1,5'd3,5'b0});
    chk_val("vror.vv", 1,0,0,0,0, 1,1,0,0, 0,0,0,0, 0,0);
    inst = opv(3'b100, 6'h14, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vror.vx", 0, EU_VSHIFT, {3'b100,6'h14,1'b1,5'd3,5'b0});
    chk_val("vror.vx", 1,0,0,0,0, 1,0,0,0, 0,1,0,0, 0,0);
    inst = opv(3'b011, 6'h14, 1'b1, 5'd2, 5'd31, 5'd1);
    chk_ef("vror.vi", 0, EU_VSHIFT, {3'b011,6'h14,1'b1,5'd31,5'b0});
    chk_val("vror.vi", 1,0,0,0,0, 1,0,0,0, 0,0,1,0, 0,0);

    // vwsll: widening shift, destination EMUL = 2*LMUL; SEW<=32
    setv(3'd2, 3'd0, 7'd0);
    inst = opv(3'b000, 6'h35, 1'b1, 5'd8, 5'd10, 5'd2);
    chk_ef("vwsll.vv", 0, EU_VSHIFT, {3'b000,6'h35,1'b1,5'd10,5'b0});
    chk_val("vwsll.vv", 1,0,0,0,0, 1,1,0,0, 0,0,0,0, 0,0);
    chk_regs("vwsll.vv", 5'd8, 5'd10, 5'd2);
    inst = opv(3'b100, 6'h35, 1'b1, 5'd8, 5'd10, 5'd2);
    chk_ef("vwsll.vx", 0, EU_VSHIFT, {3'b100,6'h35,1'b1,5'd10,5'b0});
    chk_val("vwsll.vx", 1,0,0,0,0, 1,0,0,0, 0,1,0,0, 0,0);
    inst = opv(3'b011, 6'h35, 1'b1, 5'd8, 5'd31, 5'd2);
    chk_ef("vwsll.vi", 0, EU_VSHIFT, {3'b011,6'h35,1'b1,5'd31,5'b0});
    chk_val("vwsll.vi", 1,0,0,0,0, 1,0,0,0, 0,0,1,0, 0,0);
    setv(3'd3, 3'd0, 7'd0);
    inst = opv(3'b000, 6'h35, 1'b1, 5'd8, 5'd10, 5'd2);
    chk_ef("vwsll e64 illegal", 1, 0, 0);
    setv(3'd2, 3'd3, 7'd0);
    inst = opv(3'b000, 6'h35, 1'b1, 5'd8, 5'd10, 5'd2);
    chk_ef("vwsll m8 illegal", 1, 0, 0);

    // Zvbb unary space: vs1 selects vbrev8/vrev8/vbrev/vclz/vctz/vcpop.v
    setv(3'd2, 3'd0, 7'd0);
    inst = opv(3'b010, 6'h12, 1'b1, 5'd2, 5'h08, 5'd1);
    chk_ef("vbrev8.v", 0, EU_VMISC, {3'b010,6'h12,1'b1,5'h08,5'b0});
    chk_val("vbrev8.v", 1,0,0,0,0, 1,0,0,0, 0,0,0,0, 0,0);
    chk_regs("vbrev8.v", 5'd2, 5'h08, 5'd1);
    inst = opv(3'b010, 6'h12, 1'b1, 5'd2, 5'h09, 5'd1);
    chk_ef("vrev8.v", 0, EU_VMISC, {3'b010,6'h12,1'b1,5'h09,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd2, 5'h0A, 5'd1);
    chk_ef("vbrev.v", 0, EU_VMISC, {3'b010,6'h12,1'b1,5'h0A,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd2, 5'h0C, 5'd1);
    chk_ef("vclz.v", 0, EU_VMISC, {3'b010,6'h12,1'b1,5'h0C,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd2, 5'h0D, 5'd1);
    chk_ef("vctz.v", 0, EU_VMISC, {3'b010,6'h12,1'b1,5'h0D,5'b0});
    inst = opv(3'b010, 6'h12, 1'b1, 5'd2, 5'h0E, 5'd1);
    chk_ef("vcpop.v", 0, EU_VMISC, {3'b010,6'h12,1'b1,5'h0E,5'b0});
    chk_val("vcpop.v", 1,0,0,0,0, 1,0,0,0, 0,0,0,0, 0,0);

    inst = opv(3'b010, 6'h12, 1'b0, 5'd2, 5'h0A, 5'd1);
    chk_ef("vbrev.v v0.t", 0, EU_VMISC, {3'b010,6'h12,1'b0,5'h0A,5'b0});
    chk_val("vbrev.v v0.t", 1,0,0,0,0, 1,0,1,1, 0,0,0,0, 0,0);

    inst = opv(3'b010, 6'h12, 1'b1, 5'd2, 5'h0B, 5'd1);
    chk_ef("Zvbb vs1=b reserved", 1, 0, 0);
    inst = opv(3'b010, 6'h12, 1'b1, 5'd2, 5'h0F, 5'd1);
    chk_ef("Zvbb vs1=f reserved", 1, 0, 0);
    // vror.vi carries a 6-bit immediate whose top bit is the low bit of funct6,
    // so OPIVI 0x15 is the imm[5]=1 half of the same instruction, not a reserved
    // encoding.  tb_aq_rvv_legal holds this against the disassembler.
    inst = opv(3'b011, 6'h15, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vror.vi imm[5]=1", 0, EU_VSHIFT, {3'b011, 6'h15, 1'b1, 5'd3, 5'b0});

    //--------------------------------------------------------------
    // The rest of the mask compares
    //
    // These decoded as C_CMP already but had no uop, so the engine rejected
    // them as unsupported and every one of them trapped.  Pinned here at the
    // decode boundary: the destination is a mask register, the unit is VALU,
    // and the micro-op carries the form, funct6 and vm unchanged.
    //--------------------------------------------------------------
    inst = opv(3'b000, 6'h18, 1'b1, 5'd2, 5'd3, 5'd8);
    chk_ef("vmseq.vv", 0, EU_VALU, {3'b000, 6'h18, 1'b1, 5'd3, 5'b0});
    inst = opv(3'b000, 6'h19, 1'b1, 5'd2, 5'd3, 5'd8);
    chk_ef("vmsne.vv", 0, EU_VALU, {3'b000, 6'h19, 1'b1, 5'd3, 5'b0});
    inst = opv(3'b000, 6'h1c, 1'b1, 5'd2, 5'd3, 5'd8);
    chk_ef("vmsleu.vv", 0, EU_VALU, {3'b000, 6'h1c, 1'b1, 5'd3, 5'b0});
    inst = opv(3'b000, 6'h1d, 1'b1, 5'd2, 5'd3, 5'd8);
    chk_ef("vmsle.vv", 0, EU_VALU, {3'b000, 6'h1d, 1'b1, 5'd3, 5'b0});
    // masked forms take the same uop with vm clear
    inst = opv(3'b000, 6'h18, 1'b0, 5'd2, 5'd3, 5'd8);
    chk_ef("vmseq.vvm", 0, EU_VALU, {3'b000, 6'h18, 1'b0, 5'd3, 5'b0});
    // the greater-than pair exists only in scalar and immediate form
    inst = opv(3'b100, 6'h1f, 1'b1, 5'd2, 5'd3, 5'd8);
    chk_ef("vmsgt.vx", 0, EU_VALU, {3'b100, 6'h1f, 1'b1, 5'd3, 5'b0});
    inst = opv(3'b100, 6'h1e, 1'b1, 5'd2, 5'd3, 5'd8);
    chk_ef("vmsgtu.vx", 0, EU_VALU, {3'b100, 6'h1e, 1'b1, 5'd3, 5'b0});
    inst = opv(3'b011, 6'h1e, 1'b1, 5'd2, 5'd3, 5'd8);
    chk_ef("vmsgtu.vi", 0, EU_VALU, {3'b011, 6'h1e, 1'b1, 5'd3, 5'b0});
    // ... and there is no vmsgt.vv: OPIVV 0x1f is a reserved encoding
    inst = opv(3'b000, 6'h1f, 1'b1, 5'd2, 5'd3, 5'd8);
    chk_ef("OPIVV 0x1f reserved", 1, 0, 0);
    // A masked compare may name v0 as its destination: masked-off elements of a
    // mask destination are undisturbed, so nothing is lost by aliasing the mask
    // source.  Assumed illegal first, then measured -- spike runs all three of
    // a masked compare writing v0, a masked compare writing v1 and an unmasked
    // compare writing v0 -- so the decoder's acceptance is the correct verdict.
    inst = opv(3'b000, 6'h18, 1'b0, 5'd2, 5'd3, 5'd0);
    chk_ef("vmseq.vvm writing v0", 0, EU_VALU, {3'b000, 6'h18, 1'b0, 5'd3, 5'b0});

    //--------------------------------------------------------------
    // Saturating add / subtract
    //
    // All four are OPIVV.  vsaddu and vsadd also have .vx and .vi; the signed
    // and unsigned subtract take no immediate, which is why OPIVI 0x22 and
    // 0x23 stay reserved.  The three operand forms share one ALU opcode because
    // the difference between them is decided before the engine (x[rs1] or the
    // sign-extended immediate in the vs1 field), so the micro-op carries the
    // form and the engine sees the same 0x2c..0x2f either way.
    //--------------------------------------------------------------
    inst = opv(3'b000, 6'h20, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vsaddu.vv", 0, EU_VALU, {3'b000, 6'h20, 1'b1, 5'd3, 5'b0});
    chk_val("vsaddu.vv", 1,0,1,0,0, 1,1,0,0, 0,0,0,0, 0,0);
    inst = opv(3'b000, 6'h21, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vsadd.vv", 0, EU_VALU, {3'b000, 6'h21, 1'b1, 5'd3, 5'b0});
    inst = opv(3'b000, 6'h22, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vssubu.vv", 0, EU_VALU, {3'b000, 6'h22, 1'b1, 5'd3, 5'b0});
    chk_val("vssubu.vv", 1,0,1,0,0, 1,1,0,0, 0,0,0,0, 0,0);
    inst = opv(3'b000, 6'h23, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vssub.vv", 0, EU_VALU, {3'b000, 6'h23, 1'b1, 5'd3, 5'b0});
    // masked: same uop, vm clear, and the execution mask is the extra source
    inst = opv(3'b000, 6'h20, 1'b0, 5'd2, 5'd3, 5'd1);
    chk_ef("vsaddu.vvm", 0, EU_VALU, {3'b000, 6'h20, 1'b0, 5'd3, 5'b0});
    chk_val("vsaddu.vvm", 1,0,1,0,0, 1,1,1,1, 0,0,0,0, 0,0);
    // scalar forms: x[rs1] replaces vs1
    inst = opv(3'b100, 6'h20, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vsaddu.vx", 0, EU_VALU, {3'b100, 6'h20, 1'b1, 5'd3, 5'b0});
    chk_val("vsaddu.vx", 1,0,1,0,0, 1,0,0,0, 0,1,0,0, 0,0);
    inst = opv(3'b100, 6'h21, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vsadd.vx", 0, EU_VALU, {3'b100, 6'h21, 1'b1, 5'd3, 5'b0});
    inst = opv(3'b100, 6'h22, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vssubu.vx", 0, EU_VALU, {3'b100, 6'h22, 1'b1, 5'd3, 5'b0});
    inst = opv(3'b100, 6'h23, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vssub.vx", 0, EU_VALU, {3'b100, 6'h23, 1'b1, 5'd3, 5'b0});
    // immediate forms: only the two adds exist
    inst = opv(3'b011, 6'h20, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vsaddu.vi", 0, EU_VALU, {3'b011, 6'h20, 1'b1, 5'd3, 5'b0});
    chk_val("vsaddu.vi", 1,0,1,0,0, 1,0,0,0, 0,0,1,0, 0,0);
    inst = opv(3'b011, 6'h21, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vsadd.vi", 0, EU_VALU, {3'b011, 6'h21, 1'b1, 5'd3, 5'b0});
    inst = opv(3'b011, 6'h22, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vssubu.vi reserved", 1, 0, 0);
    inst = opv(3'b011, 6'h23, 1'b1, 5'd2, 5'd3, 5'd1);
    chk_ef("vssub.vi reserved", 1, 0, 0);

    //--------------------------------------------------------------
    // The vs2 field, pinned
    //
    // The four-dimensional legality sweep holds vs2 at zero, because several
    // unary instructions require the bits they do not use to be zero and a
    // non-zero vs2 makes them look unallocated.  That leaves the question of
    // whether the decoder's own vs2 guards are right, so it is answered here
    // against the disassembler: every one of these is a reserved encoding when
    // vs2 is non-zero.  vfmv.f.s is the exception and is asserted legal --
    // there vs2 is the real source vector.
    //--------------------------------------------------------------
    inst = opv(3'b000, 6'h17, 1'b1, 5'd1, 5'd3, 5'd8);
    chk_ef("vmv.v.v with vs2 != 0", 1, 0, 0);
    inst = opv(3'b011, 6'h17, 1'b1, 5'd1, 5'd3, 5'd8);
    chk_ef("vmv.v.i with vs2 != 0", 1, 0, 0);
    inst = opv(3'b100, 6'h17, 1'b1, 5'd1, 5'd3, 5'd8);
    chk_ef("vmv.v.x with vs2 != 0", 1, 0, 0);
    inst = opv(3'b101, 6'h17, 1'b1, 5'd1, 5'd3, 5'd8);
    chk_ef("vfmv.v.f with vs2 != 0", 1, 0, 0);
    inst = opv(3'b110, 6'h10, 1'b1, 5'd1, 5'd0, 5'd8);
    chk_ef("vmv.s.x with vs2 != 0", 1, 0, 0);
    inst = opv(3'b010, 6'h14, 1'b1, 5'd1, 5'h11, 5'd8);
    chk_ef("vid.v with vs2 != 0", 1, 0, 0);
    inst = opv(3'b001, 6'h10, 1'b1, 5'd1, 5'd0, 5'd8);
    chk_ef("vfmv.f.s with vs2 != 0 is legal", 0, EU_VFSPU,
           {3'b001, 6'h10, 1'b1, 5'd0, 5'b0});

    //--------------------------------------------------------------
    // E1: decode / execute agreement sweep
    //--------------------------------------------------------------
    x_lns = 0;
    for (xf = 0; xf < 7; xf = xf + 1)
        for (xf6 = 0; xf6 < 64; xf6 = xf6 + 1) x_miss[xf][xf6] = 0;
    for (xf = 0; xf < 7; xf = xf + 1) begin
        case (xf)
        0: x_frm3 = 3'b000;   // OPIVV
        1: x_frm3 = 3'b001;   // OPFVV
        2: x_frm3 = 3'b010;   // OPMVV
        3: x_frm3 = 3'b011;   // OPIVI
        4: x_frm3 = 3'b100;   // OPIVX
        5: x_frm3 = 3'b101;   // OPFVF
        default: x_frm3 = 3'b110; // OPMVX
        endcase
        for (xf6 = 0; xf6 < 64; xf6 = xf6 + 1) begin
            for (xvmi = 0; xvmi < 2; xvmi = xvmi + 1) begin
                for (xv2 = 0; xv2 < 2; xv2 = xv2 + 1) begin
                    x_v2sel = xv2 ? 5'd0 : 5'd10;
                    // benign state: e32/m1, vstart 0, FS Dirty, frm RNE,
                    // even vd so group alignment and overlap rules are free
                    setv(3'd2, 3'd0, 7'd0);
                    fs = 2'b11; frm = 3'b000;
                    // vs1=6 is a legal vzext.vf2 selector at e32; using a
                    // selector that is itself illegal at the benign vtype
                    // would make the table/decoder agreement check fail on an
                    // encoding that is legal at wider SEWs instead.
                    inst = opv(x_frm3, xf6[5:0], xvmi[0], x_v2sel, 5'd6, 5'd8);
                    um_form = x_frm3; um_f6 = xf6[5:0]; um_vm = xvmi[0];
                    um_vs2 = x_v2sel; um_vs1 = 5'd6; um_vd = 5'd8;
                    um_vsew = vsew; um_vlmul = vlmul;
                    um_vl = 8'd4; um_vstart = vstart;
                    #1;
                    if (um_sup && (!vld || ill)) begin
                        $display("FAIL engine executes an illegal encoding: form=%b xf6=%h vm=%b vs2=%0d vld=%b ill=%b",
                                 x_frm3, xf6[5:0], xvmi[0], x_v2sel, vld, ill);
                        errors = errors + 1;
                    end
                    if (vld && !ill && !um_sup) begin
                        x_lns = x_lns + 1;
                        x_miss[xf][xf6] = x_miss[xf][xf6] + 1;
                    end
                end
            end
        end
    end
    // The number alone is a ratchet; the per-(form, funct6) list is the work
    // list, so that closing it is a matter of implementing named encodings
    // rather than of guessing where the coverage ends.
    $display("MISS: legal vector encodings are decoded but not executable:");
    for (xf = 0; xf < 7; xf = xf + 1)
        for (xf6 = 0; xf6 < 64; xf6 = xf6 + 1)
            if (x_miss[xf][xf6] != 0)
                $display("MISS form=%0d f6=%02h n=%0d", xf, xf6[5:0], x_miss[xf][xf6]);
    $display("NOTE: %0d legal vector encodings are decoded but not executable",
             x_lns);

    //------------------------------------------------------------------
    // Gather operand roles (vrgatherei16.vv)
    //
    // A review claimed the decoder analysed the gather-16 index group on the
    // wrong register.  It does not: the index is vs1 with a 16-bit EEW, which
    // is what deps/riscv-vector-tests says in generator/insn_vdvs2vs1vm.go
    // ("vrgatherei16 reads vs1 (16-bit indices) and vs2 (SEW data)") and what
    // the RTL does through i_log2 = lmul + 4 - sew.  Pinning it here rather
    // than re-arguing it later, with cases chosen so that a vs2-indexed
    // implementation fails: at e8/m1 the index group is two registers, so an
    // index on vs1 forces vs1 even and leaves vs2 free, and an index on vs2
    // would do the opposite.
    //------------------------------------------------------------------
    setv(3'd0, 3'd0, 7'd0);              // e8, m1: i_log2 = 0 + 4 - 3 = 1
    inst = opv(3'b000, 6'h0e, 1'b1, 5'd1, 5'd4, 5'd8);
    #1;
    if (ill) begin
        $display("FAIL gather16: indexed on vs1 with vs1 even/vs2 odd must be legal (form=%b vm=%b)",
                 inst[14:12], inst[25]);
        errors = errors + 1;
    end
    inst = opv(3'b000, 6'h0e, 1'b1, 5'd1, 5'd5, 5'd8);
    #1;
    if (!ill) begin
        $display("FAIL gather16: vs1 odd is misaligned for a 2-register index group, must be illegal");
        errors = errors + 1;
    end

    // the 16-bit index EEW holds regardless of SEW, so at e32/m1 the index
    // group is half a register and imposes no alignment at all
    setv(3'd2, 3'd0, 7'd0);              // e32, m1: i_log2 = 0 + 4 - 5 = -1
    inst = opv(3'b000, 6'h0e, 1'b1, 5'd1, 5'd5, 5'd8);
    #1;
    if (ill) begin
        $display("FAIL gather16: at e32 the 16-bit index group is below one register and unconstrained");
        errors = errors + 1;
    end

    // plain vrgather keeps SEW/LMUL indexing, so the same odd vs1 is fine
    setv(3'd0, 3'd0, 7'd0);
    inst = opv(3'b000, 6'h0c, 1'b1, 5'd1, 5'd5, 5'd8);
    #1;
    if (ill) begin
        $display("FAIL vrgather: vs1 indexing must follow SEW/LMUL, not the 16-bit rule");
        errors = errors + 1;
    end

    //------------------------------------------------------------------
    // OPIVI immediate kind
    //
    // The rs1 field of a .vi instruction is an immediate, and only the
    // arithmetic ones are signed.  Sign-extending all of them makes
    // vsrl.vi ... 24 a shift by 8 at e32, and vror.vi ... 32 a rotate by 0,
    // which is silent -- both encodings are legal, so an encoding oracle
    // cannot see it.  The kind now leaves the decoder, so pin it here and
    // pin the two shift/rotate cases that differ from the sign-extended
    // reading in tb_aq_rvv_p2g_top.
    //------------------------------------------------------------------
    setv(3'd2, 3'd0, 7'd0);
    inst = opv(3'b011, 6'h00, 1'b0, 5'd3, 5'd21, 5'd8);   // vadd.vi -5
    #1;
    if (imm_kind !== 2'd0) begin
        $display("FAIL imm kind: vadd.vi must read a signed 5-bit immediate");
        errors = errors + 1;
    end

    inst = opv(3'b011, 6'h25, 1'b0, 5'd3, 5'd21, 5'd8);   // vsll.vi 21
    #1;
    if (imm_kind !== 2'd1) begin
        $display("FAIL imm kind: vsll.vi must read a zero-extended immediate");
        errors = errors + 1;
    end

    inst = opv(3'b011, 6'h28, 1'b0, 5'd3, 5'd21, 5'd8);   // vsrl.vi 21
    #1;
    if (imm_kind !== 2'd1) begin
        $display("FAIL imm kind: vsrl.vi must read a zero-extended immediate");
        errors = errors + 1;
    end

    inst = opv(3'b011, 6'h2b, 1'b0, 5'd3, 5'd21, 5'd8);   // vssra.vi 21
    #1;
    if (imm_kind !== 2'd1) begin
        $display("FAIL imm kind: vssra.vi must read a zero-extended immediate");
        errors = errors + 1;
    end

    inst = opv(3'b011, 6'h0c, 1'b0, 5'd3, 5'd21, 5'd8);   // vrgather.vi 21
    #1;
    if (imm_kind !== 2'd1) begin
        $display("FAIL imm kind: vrgather.vi index must be zero-extended");
        errors = errors + 1;
    end

    // both halves of vror.vi are the same instruction with imm[5] folded into
    // the low bit of funct6
    inst = opv(3'b011, 6'h14, 1'b0, 5'd3, 5'd21, 5'd8);   // vror.vi imm[5]=0
    #1;
    if (imm_kind !== 2'd2) begin
        $display("FAIL imm kind: funct6 010100 is the imm[5]=0 half of vror.vi");
        errors = errors + 1;
    end
    inst = opv(3'b011, 6'h15, 1'b0, 5'd3, 5'd21, 5'd8);   // vror.vi imm[5]=1
    #1;
    if (imm_kind !== 2'd2) begin
        $display("FAIL imm kind: funct6 010101 is the imm[5]=1 half of vror.vi");
        errors = errors + 1;
    end

    // the .vx and .vv forms read a register, not an immediate; the kind must
    // not leak out of the .vi encoding
    inst = opv(3'b000, 6'h25, 1'b0, 5'd3, 5'd21, 5'd8);   // vsll.vv
    #1;
    if (imm_kind !== 2'd0) begin
        $display("FAIL imm kind: a .vv form must not be classified as .vi");
        errors = errors + 1;
    end


    //------------------------------------------------------------------
    // Per-operand EEW/EMUL metadata
    //
    // Encoding: EEW 0..3 = 8/16/32/64b; EMUL 0..3 = m1/m2/m4/m8,
    // 5/6/7 = mf8/mf4/mf2 (bit 2 selects fractional).  Same-width
    // arithmetic starts every role at SEW/LMUL; the directed cases below
    // pin the widening/narrowing/ext/reduction/memory/single/mask roles.
    //------------------------------------------------------------------
    // non-vector and vset decode to 0/0
    setv(3'd2, 3'd0, 7'd0);
    inst = 32'h00000013;                                  // addi x0, x0, 0
    chk_md("non-vector", 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0);
    inst = 32'h0c007057;                                  // vsetvli
    chk_md("vsetvli", 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0);
    inst = 32'h80007057;                                  // vsetvl
    chk_md("vsetvl", 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0);
    inst = 32'hc0007057;                                  // vsetivli
    chk_md("vsetivli", 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0);

    // same-width arithmetic: e8/m1, e32/m1, e64/m2
    setv(3'd0, 3'd0, 7'd0);
    inst = opv(3'b000, 6'h00, 1'b1, 5'd2, 5'd3, 5'd1);    // vadd.vv
    chk_md("vadd e8 m1", 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0);
    setv(3'd2, 3'd0, 7'd0);
    inst = opv(3'b000, 6'h00, 1'b1, 5'd2, 5'd3, 5'd1);    // vadd.vv
    chk_md("vadd e32 m1", 3'd2, 3'd0, 3'd2, 3'd0, 3'd2, 3'd0);
    setv(3'd3, 3'd1, 7'd0);
    inst = opv(3'b000, 6'h00, 1'b1, 5'd2, 5'd4, 5'd6);    // vadd.vv m2
    chk_md("vadd e64 m2", 3'd3, 3'd1, 3'd3, 3'd1, 3'd3, 3'd1);

    // widening: dest 2*SEW / 2*LMUL
    setv(3'd2, 3'd0, 7'd0);                               // e32, m1
    inst = opv(3'b010, 6'h31, 1'b1, 5'd0, 5'd1, 5'd2);    // vwadd.vv
    chk_md("vwadd.vv", 3'd3, 3'd1, 3'd2, 3'd0, 3'd2, 3'd0);
    // .w form: vs2 is already double-width, vs1 stays SEW/LMUL
    inst = opv(3'b010, 6'h35, 1'b1, 5'd0, 5'd1, 5'd2);    // vwadd.wv
    chk_md("vwadd.wv", 3'd3, 3'd1, 3'd3, 3'd1, 3'd2, 3'd0);
    // FP widening add/sub has the same destination widening
    inst = opv(3'b001, 6'h30, 1'b1, 5'd0, 5'd1, 5'd2);    // vfwadd.vv
    chk_md("vfwadd.vv", 3'd3, 3'd1, 3'd2, 3'd0, 3'd2, 3'd0);

    // narrowing: vs2 is 2*SEW / 2*LMUL, vs1 stays SEW/LMUL
    inst = opv(3'b000, 6'h2c, 1'b1, 5'd0, 5'd1, 5'd2);    // vnsrl.wv e32
    chk_md("vnsrl.wv", 3'd2, 3'd0, 3'd3, 3'd1, 3'd2, 3'd0);

    // vzext/vsext narrow the source: SEW/LMUL describe the destination
    setv(3'd2, 3'd1, 7'd0);                               // e32, m2
    inst = opv(3'b010, 6'h12, 1'b1, 5'd0, 5'd6, 5'd2);    // vzext.vf2
    chk_md("vzext.vf2", 3'd2, 3'd1, 3'd1, 3'd0, 3'd2, 3'd1);
    setv(3'd2, 3'd0, 7'd0);                               // e32, m1
    inst = opv(3'b010, 6'h12, 1'b1, 5'd0, 5'd4, 5'd2);    // vzext.vf4
    chk_md("vzext.vf4", 3'd2, 3'd0, 3'd0, 3'd6, 3'd2, 3'd0);
    setv(3'd3, 3'd1, 7'd0);                               // e64, m2
    inst = opv(3'b010, 6'h12, 1'b1, 5'd0, 5'd7, 5'd2);    // vsext.vf2
    chk_md("vsext.vf2", 3'd3, 3'd1, 3'd2, 3'd0, 3'd3, 3'd1);

    // reductions: scalar dest/accumulator are m1; vs2 keeps SEW/LMUL
    setv(3'd2, 3'd1, 7'd0);                               // e32, m2
    inst = opv(3'b010, 6'h00, 1'b1, 5'd2, 5'd0, 5'd4);    // vredsum.vs
    chk_md("vredsum.vs m2", 3'd2, 3'd0, 3'd2, 3'd1, 3'd2, 3'd0);
    setv(3'd2, 3'd0, 7'd0);                               // e32, m1
    inst = opv(3'b000, 6'h31, 1'b1, 5'd2, 5'd0, 5'd4);    // vwredsum.vs
    chk_md("vwredsum.vs", 3'd3, 3'd0, 3'd2, 3'd0, 3'd3, 3'd0);

    // single-register roles: compare/mask dest, mask operands, vmv.x.s
    setv(3'd2, 3'd1, 7'd0);                               // e32, m2
    inst = opv(3'b000, 6'h18, 1'b1, 5'd2, 5'd4, 5'd1);    // vmseq.vv
    chk_md("vmseq.vv m2", 3'd2, 3'd0, 3'd2, 3'd1, 3'd2, 3'd1);
    inst = opv(3'b010, 6'h19, 1'b1, 5'd2, 5'd4, 5'd1);    // vmand.mm
    chk_md("vmand.mm m2", 3'd2, 3'd0, 3'd2, 3'd0, 3'd2, 3'd0);
    inst = opv(3'b010, 6'h10, 1'b1, 5'd2, 5'd0, 5'd1);    // vmv.x.s
    chk_md("vmv.x.s m2", 3'd2, 3'd1, 3'd2, 3'd0, 3'd2, 3'd1);

    // vmv<nr>r.v: destination and vs2 span NREG, vs1 is the count field
    setv(3'd1, 3'd0, 7'd0);                               // e16, m1
    inst = opv(3'b011, 6'h27, 1'b1, 5'd0, 5'd3, 5'd4);    // vmv4r.v
    chk_md("vmv4r.v", 3'd1, 3'd2, 3'd1, 3'd2, 3'd1, 3'd0);

    // gather16: vs1 index is 16-bit, EMUL=(16/SEW)*LMUL
    setv(3'd0, 3'd0, 7'd0);                               // e8, m1
    inst = opv(3'b000, 6'h0e, 1'b1, 5'd2, 5'd4, 5'd8);    // vrgatherei16.vv
    chk_md("vrgatherei16 e8", 3'd0, 3'd0, 3'd0, 3'd0, 3'd1, 3'd1);
    setv(3'd2, 3'd0, 7'd0);                               // e32, m1
    inst = opv(3'b000, 6'h0e, 1'b1, 5'd2, 5'd0, 5'd8);    // vrgatherei16.vv
    chk_md("vrgatherei16 e32", 3'd2, 3'd0, 3'd2, 3'd0, 3'd1, 3'd7);

    // memory forms
    setv(3'd2, 3'd0, 7'd0);                               // e32, m1
    // unit-stride load e8: data EEW=8, EMUL=(8/32)*LMUL=mf4
    inst = memop(1'b0, 3'd0, 1'b0, 2'b00, 1'b1, 5'b00000, 5'd5, 3'b000, 5'd4);
    chk_md("vle8.v @e32", 3'd0, 3'd6, 3'd2, 3'd0, 3'd0, 3'd6);
    // strided load e16: EMUL=mf2
    inst = memop(1'b0, 3'd0, 1'b0, 2'b10, 1'b1, 5'd0, 5'd5, 3'b101, 5'd4);
    chk_md("vlse16.v @e32", 3'd1, 3'd7, 3'd2, 3'd0, 3'd1, 3'd7);
    // indexed load e8: data stays SEW/LMUL, vs2 index is width/i_log2
    inst = memop(1'b0, 3'd0, 1'b0, 2'b01, 1'b1, 5'd0, 5'd5, 3'b000, 5'd4);
    chk_md("vluxei8.v @e32", 3'd2, 3'd0, 3'd0, 3'd6, 3'd2, 3'd0);
    // indexed store: data in the s1 slot, index in s0
    inst = memop(1'b1, 3'd0, 1'b0, 2'b01, 1'b1, 5'd0, 5'd5, 3'b000, 5'd4);
    chk_md("vsuxei8.v @e32", 3'd2, 3'd0, 3'd0, 3'd6, 3'd2, 3'd0);
    // whole-register load: width/nreg override vtype
    setv(3'd2, 3'd0, 7'd0);
    inst = memop(1'b0, 3'd3, 1'b0, 2'b00, 1'b1, 5'b01000, 5'd5, 3'b110, 5'd8);
    chk_md("vl4re32.v", 3'd2, 3'd2, 3'd2, 3'd0, 3'd2, 3'd2);
    // whole-register store: e8, nreg=8 (nf=7), width must be 000
    inst = memop(1'b1, 3'd7, 1'b0, 2'b00, 1'b1, 5'b01000, 5'd5, 3'b000, 5'd8);
    chk_md("vs8r.v", 3'd0, 3'd3, 3'd2, 3'd0, 3'd0, 3'd3);
    // mask load/store: e8/m1 regardless of vtype
    inst = memop(1'b0, 3'd0, 1'b0, 2'b00, 1'b1, 5'b01011, 5'd5, 3'b000, 5'd4);
    chk_md("vlm.v", 3'd0, 3'd0, 3'd2, 3'd0, 3'd0, 3'd0);
    inst = memop(1'b1, 3'd0, 1'b0, 2'b00, 1'b1, 5'b01011, 5'd5, 3'b000, 5'd4);
    chk_md("vsm.v", 3'd0, 3'd0, 3'd2, 3'd0, 3'd0, 3'd0);

    if (errors == 0) $display("PASS: aq_rvv_decd directed tests");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

endmodule
