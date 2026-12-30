`timescale 1ns/1ps
`include "aq_rvv_cfig.h"
module tb_aq_rvv_uop_map;
reg [31:0] inst;
wire vec_vld, vec_illegal, vm;
wire [2:0] form, sew, lmul;
wire [4:0] vd, vs1, vs2;
wire supported;
wire [7:0] uop_op;
wire [2:0] uop_sew, uop_vlmul;
wire [7:0] uop_vl;
wire [6:0] uop_vstart;
wire uop_vm;
wire [4:0] uop_vd, uop_vs2, uop_vs1;
wire [2:0] uop_vd_eew, uop_vd_emul, uop_vs2_eew, uop_vs2_emul;
wire [2:0] uop_vs1_eew, uop_vs1_emul;
wire       uop_scalar_en, uop_fp_scalar;
integer errors;

aq_rvv_decd dec(
    .inst(inst), .rvv_vill(1'b0), .rvv_vsew(3'd2), .rvv_vlmul(3'd0),
    .rvv_vstart(7'd0), .cp0_frm(3'd0), .cp0_fs(2'd2),
    .vec_vld(vec_vld), .vec_illegal(vec_illegal), .vec_op_legal(), .vec_grp(),
    .vec_form(form), .vec_eu(), .vec_func(), .vec_vset(), .vec_vsetvl(),
    .vec_vset_imm(), .vec_imm_zero(), .vec_imm_kind(),
    .vec_vm(vm), .vec_vd(vd),
    .vec_vs1(vs1), .vec_vs2(vs2), .vec_width(), .vec_nf(), .vec_mop(),
    .vec_mew(), .vec_ff(), .vec_lumop(), .vec_dstv_vld(),
    .vec_dstv_late_vld(), .vec_dste_vld(), .vec_dst0_vld(), .vec_dstf_vld(),
    .vec_srcv0_vld(), .vec_srcv1_vld(), .vec_srcv2_vld(), .vec_srcvm_vld(),
    .vec_srcv0_reg(), .vec_srcv1_reg(), .vec_srcv2_reg(), .vec_src0_vld(),
    .vec_src1_vld(), .vec_src1_imm_vld(), .vec_srcf1_vld(),
    .vec_lsu_load(), .vec_lsu_store(),
    .vec_dst_eew(), .vec_dst_emul(),
    .vec_s0_eew(), .vec_s0_emul(),
    .vec_s1_eew(), .vec_s1_emul());

aq_rvv_uop_map map(
    .form(form), .funct6(inst[31:26]), .vm(vm), .vs2(vs2), .vs1(vs1), .vd(vd),
    .vsew(3'd2), .vlmul(3'd0), .vl(8'd16), .vstart(7'd0),
    .dst_eew(3'd2), .dst_emul(3'd0),
    .s0_eew(3'd2), .s0_emul(3'd0),
    .s1_eew(3'd2), .s1_emul(3'd0),
    .supported(supported), .uop_op(uop_op), .uop_sew(uop_sew),
    .uop_vlmul(uop_vlmul), .uop_vl(uop_vl), .uop_vstart(uop_vstart),
    .uop_vm(uop_vm), .uop_vd(uop_vd), .uop_vs2(uop_vs2), .uop_vs1(uop_vs1),
    .uop_vd_eew(uop_vd_eew), .uop_vd_emul(uop_vd_emul),
    .uop_vs2_eew(uop_vs2_eew), .uop_vs2_emul(uop_vs2_emul),
    .uop_vs1_eew(uop_vs1_eew), .uop_vs1_emul(uop_vs1_emul),
    .uop_scalar_en(uop_scalar_en), .uop_fp_scalar(uop_fp_scalar));

function [31:0] mk;
    input [5:0] f6; input v; input [4:0] s2, s1, d; input [2:0] fm;
    begin mk = {f6, v, s2, s1, fm, d, 7'b1010111}; end
endfunction

task chk; input [255:0] nm; input [5:0] f6; input v; input [4:0] s2,s1,d;
         input [2:0] fm; input esup; input [7:0] eop;
    begin
        inst = mk(f6, v, s2, s1, d, fm); #1;
        if (supported !== esup || (esup && uop_op !== eop)) begin
            $display("FAIL %0s form=%0d f6=%h got sup=%b op=%0d exp sup=%b op=%0d",
                     nm, fm, f6, supported, uop_op, esup, eop);
            errors = errors + 1;
        end
        if (uop_vd_eew !== 3'd2 || uop_vd_emul !== 3'd0 ||
            uop_vs2_eew !== 3'd2 || uop_vs2_emul !== 3'd0 ||
            uop_vs1_eew !== 3'd2 || uop_vs1_emul !== 3'd0) begin
            $display("FAIL %0s metadata pass-through d=%0d/%0d s0=%0d/%0d s1=%0d/%0d",
                     nm, uop_vd_eew, uop_vd_emul, uop_vs2_eew, uop_vs2_emul,
                     uop_vs1_eew, uop_vs1_emul);
            errors = errors + 1;
        end
    end
endtask

task chk_fp; input [255:0] nm; input [5:0] f6; input v; input [4:0] s2,s1,d;
         input [2:0] fm; input esup; input [7:0] eop;
    begin
        inst = mk(f6, v, s2, s1, d, fm); #1;
        if (supported !== esup || (esup && uop_op !== eop)) begin
            $display("FAIL %0s form=%0d f6=%h got sup=%b op=%0d exp sup=%b op=%0d",
                     nm, fm, f6, supported, uop_op, esup, eop);
            errors = errors + 1;
        end
        if (esup && (uop_scalar_en !== 1'b1 || uop_fp_scalar !== 1'b1)) begin
            $display("FAIL %0s scalar_en=%b fp_scalar=%b",
                     nm, uop_scalar_en, uop_fp_scalar);
            errors = errors + 1;
        end
        if (uop_vd_eew !== 3'd2 || uop_vd_emul !== 3'd0 ||
            uop_vs2_eew !== 3'd2 || uop_vs2_emul !== 3'd0 ||
            uop_vs1_eew !== 3'd2 || uop_vs1_emul !== 3'd0) begin
            $display("FAIL %0s metadata pass-through", nm);
            errors = errors + 1;
        end
    end
endtask

initial begin
    inst = 0; errors = 0;
    chk("vadd.vv",  6'h00,1,5'd2,5'd3,5'd1,3'b000,1,5'd0);
    chk("vsub.vv",  6'h02,1,5'd2,5'd3,5'd1,3'b000,1,5'd1);
    chk("vminu.vv", 6'h04,1,5'd2,5'd3,5'd1,3'b000,1,5'd12);
    chk("vmin.vv",  6'h05,1,5'd2,5'd3,5'd1,3'b000,1,5'd10);
    chk("vmaxu.vv", 6'h06,1,5'd2,5'd3,5'd1,3'b000,1,5'd13);
    chk("vmax.vv",  6'h07,1,5'd2,5'd3,5'd1,3'b000,1,5'd11);
    chk("vand.vv",  6'h09,1,5'd2,5'd3,5'd1,3'b000,1,5'd2);
    chk("vor.vv",   6'h0a,1,5'd2,5'd3,5'd1,3'b000,1,5'd3);
    chk("vxor.vv",  6'h0b,1,5'd2,5'd3,5'd1,3'b000,1,5'd4);
    chk("vror.vv",  6'h14,1,5'd2,5'd3,5'd1,3'b000,1,5'd17);
    chk("vrol.vv",  6'h15,1,5'd2,5'd3,5'd1,3'b000,1,5'd16);
    chk("vmv.v.v",  6'h17,1,5'd0,5'd3,5'd1,3'b000,1,5'd15);
    chk("vmv.v.x",  6'h17,1,5'd0,5'd3,5'd1,3'b100,1,5'd15);
    chk("vmv.v.i",  6'h17,1,5'd0,5'd3,5'd1,3'b011,1,5'd15);
    chk("vmerge.vvm",6'h17,0,5'd2,5'd3,5'd1,3'b000,1,`RVV_ALU_MERGE);
    chk("vmerge.vxm",6'h17,0,5'd2,5'd3,5'd1,3'b100,1,`RVV_ALU_MERGE);
    chk("vmerge.vim",6'h17,0,5'd2,5'd3,5'd1,3'b011,1,`RVV_ALU_MERGE);
    // A5 OPFVF scalar move/merge: funct3=101, FUNCT6 0x17; the guarded move
    // needs vm=1 and vs2=0, the merge needs vm=0, and both are FP-scalar forms.
    chk_fp("vfmv.v.f",   6'h17,1,5'd0,5'd3,5'd1,3'b101,1,`RVV_FPU_VFMV);
    chk_fp("vfmerge.vfm",6'h17,0,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_VFMERGE);
    chk_fp("vfmv.v.f vs2!=0",6'h17,1,5'd2,5'd3,5'd1,3'b101,0,7'd0);
    // mask logical: OPMVV funct6 0x18..0x1f, vm=1, whole-register ops
    chk("vmandn.mm",6'h18,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VMANDN);
    chk("vmand.mm", 6'h19,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VMAND);
    chk("vmor.mm",  6'h1a,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VMOR);
    chk("vmxor.mm", 6'h1b,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VMXOR);
    chk("vmorn.mm", 6'h1c,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VMORN);
    chk("vmnand.mm",6'h1d,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VMNAND);
    chk("vmnor.mm", 6'h1e,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VMNOR);
    chk("vmxnor.mm",6'h1f,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VMXNOR);
    // RVV 1.0 encodes vmsltu at 0x1a and vmslt at 0x1b, vmseq/vmsne at
    // 0x18/0x19; the form availability differs per compare and the assembler is
    // the oracle for it (see rvv_int_isa.tbl).
    chk("vmsltu.vv",6'h1a,1,5'd2,5'd3,5'd1,3'b000,1,5'd9);
    chk("vmslt.vv", 6'h1b,1,5'd2,5'd3,5'd1,3'b000,1,5'd8);
    chk("vsll.vv",  6'h25,1,5'd2,5'd3,5'd1,3'b000,1,5'd5);
    chk("vsrl.vv",  6'h28,1,5'd2,5'd3,5'd1,3'b000,1,5'd6);
    chk("vsra.vv",  6'h29,1,5'd2,5'd3,5'd1,3'b000,1,5'd7);
    chk("vmulhu.vv",6'h24,1,5'd2,5'd3,5'd1,3'b010,1,6'd33);
    chk("vmul.vv",  6'h25,1,5'd2,5'd3,5'd1,3'b010,1,6'd32);
    chk("vmulhsu.vv",6'h26,1,5'd2,5'd3,5'd1,3'b010,1,6'd35);
    chk("vmulh.vx", 6'h27,1,5'd2,5'd3,5'd1,3'b110,1,6'd34);
    chk("vmadd.vv", 6'h29,1,5'd2,5'd3,5'd1,3'b010,1,6'd38);
    chk("vnmsub.vx",6'h2b,1,5'd2,5'd3,5'd1,3'b110,1,6'd39);
    chk("vmacc.vv", 6'h2d,1,5'd2,5'd3,5'd1,3'b010,1,6'd36);
    chk("vnmsac.vx",6'h2f,1,5'd2,5'd3,5'd1,3'b110,1,6'd37);
    chk("vdivu.vv", 6'h20,1,5'd2,5'd3,5'd1,3'b010,1,6'd40);
    chk("vdiv.vx",  6'h21,1,5'd2,5'd3,5'd1,3'b110,1,6'd41);
    chk("vremu.vv", 6'h22,1,5'd2,5'd3,5'd1,3'b010,1,6'd42);
    chk("vrem.vx",  6'h23,1,5'd2,5'd3,5'd1,3'b110,1,6'd43);
    // scalar and immediate forms execute now: the ALU takes its second operand
    // from outside the vector register file for these two forms
    chk("vadd.vx",  6'h00,1,5'd2,5'd3,5'd1,3'b100,1,5'd0);
    chk("vadd.vi",  6'h00,1,5'd2,5'd3,5'd1,3'b011,1,5'd0);
    chk("vrsub.vx", 6'h03,1,5'd2,5'd3,5'd1,3'b100,1,5'd22);
    // non-engine forms / encodings
    // 2e23 beat-engine expansions: Zvbb, carry, whole-register/scalar moves,
    // and scalar-destination mask reductions.
    // 2e26 unified vector FP ADD/SUB: .vv/.vf forms and vfrsub.vf.
    chk("vfadd.vv",  6'h00,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_ADD);
    chk("vfadd.vf",  6'h00,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_ADD);
    chk("vfsub.vv",  6'h02,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_SUB);
    chk("vfsub.vf",  6'h02,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_SUB);
    chk_fp("vfsub.vf scalar",6'h02,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_SUB);
    chk_fp("vfrsub.vf",6'h27,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_RSUB);
    chk("vandn.vv", 6'h01,1,5'd2,5'd3,5'd1,3'b000,1,`RVV_ALU_ANDN);
    chk("vandn.vx", 6'h01,1,5'd2,5'd3,5'd1,3'b100,1,`RVV_ALU_ANDN);
    chk("vadc.vvm", 6'h10,0,5'd2,5'd3,5'd1,3'b000,1,`RVV_ALU_VADC);
    chk("vsbc.vxm", 6'h12,0,5'd2,5'd3,5'd1,3'b100,1,`RVV_ALU_VSBC);
    chk("vmadc.vvm",6'h11,0,5'd2,5'd3,5'd1,3'b000,1,`RVV_ALU_VMADC);
    chk("vmadc.vv", 6'h11,1,5'd2,5'd3,5'd1,3'b000,1,`RVV_ALU_VMADC);
    chk("vmsbc.vx", 6'h13,1,5'd2,5'd3,5'd1,3'b100,1,`RVV_ALU_VMSBC);
    chk("vbrev8.v", 6'h12,1,5'd2,5'd8,5'd1,3'b010,1,`RVV_ALU_VBREV8);
    chk("vrev8.v",  6'h12,1,5'd2,5'd9,5'd1,3'b010,1,`RVV_ALU_VREV8);
    chk("vbrev.v",  6'h12,1,5'd2,5'd10,5'd1,3'b010,1,`RVV_ALU_VBREV);
    chk("vclz.v",   6'h12,1,5'd2,5'd12,5'd1,3'b010,1,`RVV_ALU_VCLZ);
    chk("vctz.v",   6'h12,1,5'd2,5'd13,5'd1,3'b010,1,`RVV_ALU_VCTZ);
    chk("vcpop.v",  6'h12,1,5'd2,5'd14,5'd1,3'b010,1,`RVV_ALU_VCPOPV);
    chk("vmv2r.v",  6'h27,1,5'd2,5'd1,5'd1,3'b011,1,`RVV_ALU_VMV2R);
    chk("vmv.x.s",  6'h10,1,5'd2,5'd0,5'd1,3'b010,1,`RVV_ALU_VMVXS);
    chk("vmv.s.x",  6'h10,1,5'd0,5'd3,5'd1,3'b110,1,`RVV_ALU_VMVSX);
    chk("vfmv.f.s", 6'h10,1,5'd2,5'd0,5'd1,3'b001,1,`RVV_FPU_VFMVFS);
    chk("vfmv.s.f", 6'h10,1,5'd0,5'd3,5'd1,3'b101,1,`RVV_FPU_VFMVSF);
    chk("vcpop.m",  6'h10,1,5'd2,5'd16,5'd1,3'b010,1,`RVV_ALU_VCPOPM);
    chk("vfirst.m", 6'h10,1,5'd2,5'd17,5'd1,3'b010,1,`RVV_ALU_VFIRSTM);
    chk("vredsum.vs",6'h00,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VREDSUM);
    chk("vredand.vs",6'h01,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VREDAND);
    chk("vredor.vs", 6'h02,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VREDOR);
    chk("vredxor.vs",6'h03,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VREDXOR);
    chk("vredminu.vs",6'h04,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VREDMINU);
    chk("vredmin.vs",6'h05,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VREDMIN);
    chk("vredmaxu.vs",6'h06,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VREDMAXU);
    chk("vredmax.vs",6'h07,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VREDMAX);
    chk("vwredsumu.vs",6'h30,1,5'd2,5'd3,5'd1,3'b000,1,`RVV_ALU_VWREDSUMU);
    chk("vwredsum.vs",6'h31,1,5'd2,5'd3,5'd1,3'b000,1,`RVV_ALU_VWREDSUM);
    chk("vmsbf.m",  6'h14,1,5'd2,5'd1,5'd3,3'b010,1,`RVV_ALU_VMSBF);
    chk("vmsof.m",  6'h14,1,5'd2,5'd2,5'd3,3'b010,1,`RVV_ALU_VMSOF);
    chk("vmsif.m",  6'h14,1,5'd2,5'd3,5'd3,3'b010,1,`RVV_ALU_VMSIF);
    chk("viota.m",  6'h14,1,5'd2,5'd16,5'd3,3'b010,1,`RVV_ALU_VIOTA);
    chk("vid.v",    6'h14,1,5'd0,5'd17,5'd3,3'b010,1,`RVV_ALU_VID);
    chk("vmv.v.v vs2!=0",6'h17,1,5'd2,5'd3,5'd1,3'b000,0,5'd0);
    chk("vmand vm=0",   6'h19,0,5'd2,5'd3,5'd1,3'b010,0,5'd0);
    // the mask compares are implemented now, so they resolve to their own uops
    chk("vmseq.vv", 6'h18,1,5'd2,5'd3,5'd1,3'b000,1,5'd23);
    chk("vmsne.vv", 6'h19,1,5'd2,5'd3,5'd1,3'b000,1,5'd24);
    chk("vmsleu.vv",6'h1c,1,5'd2,5'd3,5'd1,3'b000,1,5'd26);
    chk("vmsle.vv", 6'h1d,1,5'd2,5'd3,5'd1,3'b000,1,5'd25);
    chk("vmsgtu.vx",6'h1e,1,5'd2,5'd3,5'd1,3'b100,1,5'd28);
    chk("vmsgt.vx", 6'h1f,1,5'd2,5'd3,5'd1,3'b100,1,5'd27);
    // saturating add/sub: one opcode per instruction, shared by the operand
    // forms, with the clamp itself done in the lane
    chk("vsaddu.vv",6'h20,1,5'd2,5'd3,5'd1,3'b000,1,6'd44);
    chk("vsadd.vv", 6'h21,1,5'd2,5'd3,5'd1,3'b000,1,6'd45);
    chk("vssubu.vv",6'h22,1,5'd2,5'd3,5'd1,3'b000,1,6'd46);
    chk("vssub.vv", 6'h23,1,5'd2,5'd3,5'd1,3'b000,1,6'd47);
    chk("vsaddu.vx",6'h20,1,5'd2,5'd3,5'd1,3'b100,1,6'd44);
    chk("vsaddu.vi",6'h20,1,5'd2,5'd3,5'd1,3'b011,1,6'd44);
    chk("vssub.vx", 6'h23,1,5'd2,5'd3,5'd1,3'b100,1,6'd47);
    // fixed-point scaling shifts and averaging: the shift pair shares the
    // barrel with vsrl/vsra, the averages are the OP-MVV 0x08..0x0b group
    chk("vssrl.vv", 6'h2a,1,5'd2,5'd3,5'd1,3'b000,1,6'd48);
    chk("vssra.vv", 6'h2b,1,5'd2,5'd3,5'd1,3'b000,1,6'd49);
    chk("vssrl.vx", 6'h2a,1,5'd2,5'd3,5'd1,3'b100,1,6'd48);
    chk("vssra.vi", 6'h2b,1,5'd2,5'd3,5'd1,3'b011,1,6'd49);
    chk("vaaddu.vv",6'h08,1,5'd2,5'd3,5'd1,3'b010,1,6'd50);
    chk("vaadd.vv", 6'h09,1,5'd2,5'd3,5'd1,3'b010,1,6'd51);
    chk("vasubu.vv",6'h0a,1,5'd2,5'd3,5'd1,3'b010,1,6'd52);
    chk("vasub.vv", 6'h0b,1,5'd2,5'd3,5'd1,3'b010,1,6'd53);
    chk("vaaddu.vx",6'h08,1,5'd2,5'd3,5'd1,3'b110,1,6'd50);
    // A3 mixed-width group: widening add/sub, narrowing, vsmul, vwsll,
    // extensions, widening multiply/MAC.  The uop codes are 7-bit.
    chk("vsmul.vv", 6'h27,1,5'd2,5'd3,5'd1,3'b000,1,`RVV_ALU_VSMUL);
    chk("vsmul.vx", 6'h27,1,5'd2,5'd3,5'd1,3'b100,1,`RVV_ALU_VSMUL);
    chk("vwaddu.vv",6'h30,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_WADDU);
    chk("vwaddu.vx",6'h30,1,5'd2,5'd3,5'd1,3'b110,1,`RVV_ALU_WADDU);
    chk("vwadd.vv", 6'h31,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_WADD);
    chk("vwsubu.vv",6'h32,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_WSUBU);
    chk("vwsub.vx", 6'h33,1,5'd2,5'd3,5'd1,3'b110,1,`RVV_ALU_WSUB);
    chk("vwaddu.wv",6'h34,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_WADDUW);
    chk("vwadd.wx", 6'h35,1,5'd2,5'd3,5'd1,3'b110,1,`RVV_ALU_WADDW);
    chk("vwsubu.wv",6'h36,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_WSUBUW);
    chk("vwsub.wx", 6'h37,1,5'd2,5'd3,5'd1,3'b110,1,`RVV_ALU_WSUBW);
    chk("vwmulu.vv",6'h38,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_MDU_WMULU);
    chk("vwmulsu.vv",6'h3a,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_MDU_WMULSU);
    chk("vwmul.vv", 6'h3b,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_MDU_WMUL);
    chk("vwmaccu.vv",6'h3c,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_MDU_WMACCU);
    chk("vwmacc.vx",6'h3d,1,5'd2,5'd3,5'd1,3'b110,1,`RVV_MDU_WMACC);
    chk("vwmaccus.vx",6'h3e,1,5'd2,5'd3,5'd1,3'b110,1,`RVV_MDU_WMACCUS);
    chk("vwmaccus vv unallocated",6'h3e,1,5'd2,5'd3,5'd1,3'b010,0,7'd0);
    chk("vwmaccsu.vv",6'h3f,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_MDU_WMACCSU);
    chk("vwsll.vv", 6'h35,1,5'd2,5'd3,5'd1,3'b000,1,`RVV_ALU_VWSLL);
    chk("vwsll.vx", 6'h35,1,5'd2,5'd3,5'd1,3'b100,1,`RVV_ALU_VWSLL);
    chk("vwsll.vi", 6'h35,1,5'd2,5'd3,5'd1,3'b011,1,`RVV_ALU_VWSLL);
    // vzext/vsext selectors: vs1 2/4/6 zero, 3/5/7 sign
    chk("vzext.vf8",6'h12,1,5'd2,5'd2,5'd1,3'b010,1,`RVV_ALU_VZEXT);
    chk("vzext.vf4",6'h12,1,5'd2,5'd4,5'd1,3'b010,1,`RVV_ALU_VZEXT);
    chk("vzext.vf2",6'h12,1,5'd2,5'd6,5'd1,3'b010,1,`RVV_ALU_VZEXT);
    chk("vsext.vf8",6'h12,1,5'd2,5'd3,5'd1,3'b010,1,`RVV_ALU_VSEXT);
    chk("vsext.vf4",6'h12,1,5'd2,5'd5,5'd1,3'b010,1,`RVV_ALU_VSEXT);
    chk("vsext.vf2",6'h12,1,5'd2,5'd7,5'd1,3'b010,1,`RVV_ALU_VSEXT);
    chk("vzext selector 0",6'h12,1,5'd2,5'd0,5'd1,3'b010,0,7'd0);
    chk("vnsrl.wv", 6'h2c,1,5'd2,5'd3,5'd1,3'b000,1,`RVV_ALU_VNSRL);
    chk("vnsrl.wx", 6'h2c,1,5'd2,5'd3,5'd1,3'b100,1,`RVV_ALU_VNSRL);
    chk("vnsrl.wi", 6'h2c,1,5'd2,5'd3,5'd1,3'b011,1,`RVV_ALU_VNSRL);
    chk("vnsra.wv", 6'h2d,1,5'd2,5'd3,5'd1,3'b000,1,`RVV_ALU_VNSRA);
    chk("vnclipu.wi",6'h2e,1,5'd2,5'd3,5'd1,3'b011,1,`RVV_ALU_VNCLIPU);
    chk("vnclip.wx", 6'h2f,1,5'd2,5'd3,5'd1,3'b100,1,`RVV_ALU_VNCLIP);
    // 2e27 vector FP min/max, compares, divide/sqrt/classify, reductions.
    chk("vfmin.vv",  6'h04,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_MIN);
    chk("vfmin.vf",  6'h04,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_MIN);
    chk("vfmax.vv",  6'h06,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_MAX);
    chk("vfmax.vf",  6'h06,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_MAX);
    chk("vmfeq.vv",  6'h18,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_FEQ);
    chk("vmfeq.vf",  6'h18,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_FEQ);
    chk("vmfne.vv",  6'h1c,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_FNE);
    chk("vmfne.vf",  6'h1c,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_FNE);
    chk("vmflt.vv",  6'h1b,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_FLT);
    chk("vmflt.vf",  6'h1b,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_FLT);
    chk("vmfle.vv",  6'h19,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_FLE);
    chk("vmfle.vf",  6'h19,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_FLE);
    chk("vmfgt.vf",  6'h1d,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_FGT);
    chk("vmfge.vf",  6'h1f,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_FGE);
    chk("vfdiv.vv",  6'h20,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_DIV);
    chk("vfdiv.vf",  6'h20,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_DIV);
    chk("vfrdiv.vf", 6'h21,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_RDIV);
    chk("vfsqrt.v",  6'h13,1,5'd2,5'd0,5'd1,3'b001,1,`RVV_FPU_SQRT);
    chk("vfrsqrt7.v",6'h13,1,5'd2,5'd4,5'd1,3'b001,1,`RVV_FPU_RSQRT7);
    chk("vfrec7.v",  6'h13,1,5'd2,5'd5,5'd1,3'b001,1,`RVV_FPU_REC7);
    chk("vfclass.v", 6'h13,1,5'd2,5'd16,5'd1,3'b001,1,`RVV_FPU_CLASS);
    chk("vfredusum", 6'h01,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_REDUSUM);
    chk("vfredosum", 6'h03,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_REDOSUM);
    chk("vfredmax",  6'h07,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_REDMAX);
    chk("vfredmin",  6'h05,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_REDMIN);
    chk("vfwredusum",6'h31,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_WREDUSUM);
    chk("vfwredosum",6'h33,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_WREDOSUM);
    chk_fp("vfmin.vf scalar", 6'h04,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_MIN);
    chk_fp("vfdiv.vf scalar", 6'h20,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_DIV);
    chk_fp("vfrdiv.vf scalar",6'h21,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_RDIV);
    // 2e28 sign injection (vv/vf) and vfcvt/vfwcvt/vfncvt selectors.
    chk("vfsgnj.vv",  6'h08,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_SGNJ);
    chk("vfsgnjn.vv", 6'h09,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_SGNJN);
    chk("vfsgnjx.vv", 6'h0a,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_SGNJX);
    chk_fp("vfsgnj.vf",  6'h08,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_SGNJ);
    chk_fp("vfsgnjn.vf", 6'h09,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_SGNJN);
    chk_fp("vfsgnjx.vf", 6'h0a,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_SGNJX);
    chk("vfcvt.xu.f.v",    6'h12,1,5'd2,5'h00,5'd1,3'b001,1,`RVV_FPU_VFCVTXUFV);
    chk("vfcvt.x.f.v",     6'h12,1,5'd2,5'h01,5'd1,3'b001,1,`RVV_FPU_VFCVTXFV);
    chk("vfcvt.f.xu.v",    6'h12,1,5'd2,5'h02,5'd1,3'b001,1,`RVV_FPU_VFCVTFXUV);
    chk("vfcvt.f.x.v",     6'h12,1,5'd2,5'h03,5'd1,3'b001,1,`RVV_FPU_VFCVTFXV);
    chk("vfcvt.rtz.xu.f.v",6'h12,1,5'd2,5'h06,5'd1,3'b001,1,`RVV_FPU_VFCVTRTZXUFV);
    chk("vfcvt.rtz.x.f.v", 6'h12,1,5'd2,5'h07,5'd1,3'b001,1,`RVV_FPU_VFCVTRTZXFV);
    chk("vfwcvt.xu.f.v",   6'h12,1,5'd2,5'h08,5'd1,3'b001,1,`RVV_FPU_VFWCVTXUFV);
    chk("vfwcvt.x.f.v",    6'h12,1,5'd2,5'h09,5'd1,3'b001,1,`RVV_FPU_VFWCVTXFV);
    chk("vfwcvt.f.xu.v",   6'h12,1,5'd2,5'h0a,5'd1,3'b001,1,`RVV_FPU_VFWCVTFXUV);
    chk("vfwcvt.f.x.v",    6'h12,1,5'd2,5'h0b,5'd1,3'b001,1,`RVV_FPU_VFWCVTFXV);
    chk("vfwcvt.f.f.v",    6'h12,1,5'd2,5'h0c,5'd1,3'b001,1,`RVV_FPU_VFWCVTFFV);
    chk("vfwcvt.rtz.xu.f.v",6'h12,1,5'd2,5'h0e,5'd1,3'b001,1,`RVV_FPU_VFWCVTRTZXUFV);
    chk("vfwcvt.rtz.x.f.v",6'h12,1,5'd2,5'h0f,5'd1,3'b001,1,`RVV_FPU_VFWCVTRTZXFV);
    chk("vfncvt.xu.f.w",   6'h12,1,5'd2,5'h10,5'd1,3'b001,1,`RVV_FPU_VFNCVTXUFW);
    chk("vfncvt.x.f.w",    6'h12,1,5'd2,5'h11,5'd1,3'b001,1,`RVV_FPU_VFNCVTXFW);
    chk("vfncvt.f.xu.w",   6'h12,1,5'd2,5'h12,5'd1,3'b001,1,`RVV_FPU_VFNCVTFXUW);
    chk("vfncvt.f.x.w",    6'h12,1,5'd2,5'h13,5'd1,3'b001,1,`RVV_FPU_VFNCVTFXW);
    chk("vfncvt.f.f.w",    6'h12,1,5'd2,5'h14,5'd1,3'b001,1,`RVV_FPU_VFNCVTFFW);
    chk("vfncvt.rod.f.f.w",6'h12,1,5'd2,5'h15,5'd1,3'b001,1,`RVV_FPU_VFNCVTRODFFW);
    chk("vfncvt.rtz.xu.f.w",6'h12,1,5'd2,5'h16,5'd1,3'b001,1,`RVV_FPU_VFNCVTRTZXUFW);
    chk("vfncvt.rtz.x.f.w",6'h12,1,5'd2,5'h17,5'd1,3'b001,1,`RVV_FPU_VFNCVTRTZXFW);
    chk("vfcvt sel4 unalloc",6'h12,1,5'd2,5'h04,5'd1,3'b001,0,7'd0);
    // 2e30 widening FP add/sub: .vv/.vf and .wv/.wf forms.
    chk("vfwadd.vv",  6'h30,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_VFWADD);
    chk("vfwsub.vv",  6'h32,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_VFWSUB);
    chk("vfwadd.wv",  6'h34,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_VFWADDW);
    chk("vfwsub.wv",  6'h36,1,5'd2,5'd3,5'd1,3'b001,1,`RVV_FPU_VFWSUBW);
    chk_fp("vfwadd.vf",6'h30,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_VFWADD);
    chk_fp("vfwsub.vf",6'h32,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_VFWSUB);
    chk_fp("vfwadd.wf",6'h34,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_VFWADDW);
    chk_fp("vfwsub.wf",6'h36,1,5'd2,5'd3,5'd1,3'b101,1,`RVV_FPU_VFWSUBW);
    if (errors==0) $display("PASS: aq_rvv_uop_map (P2g-3b)");
    else $display("FAIL: aq_rvv_uop_map %0d errors", errors);
    $finish;
end
endmodule
