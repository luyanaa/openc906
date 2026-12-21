//======================================================================
// tb_aq_rvv_legal.v -- aq_rvv_decd's encoding table vs the ISA
//
// aq_rvv_decd decides "is this encoding an instruction" with a hand-written
// case over (operand form, funct6, and for five spaces a vs1 selector).  That
// table has been wrong before, and a second hand-written table cannot police
// it -- the review that produced the vmseq defect could not see the defect.
//
// aq_rvv_legal is the same decision, generated from a RISC-V disassembler.  It
// covers every key the decoder decides over: 7 operand forms x 64 funct6 x
// both vm values x all 32 vs1 field values, 28672 keys.
//
// Two mismatch classes, counted separately because they mean different things:
//
//   over-accept   the decoder claims an encoding the ISA does not define.  It
//                 decodes as legal and then traps at the execution table, so
//                 the architectural effect is the same as rejecting it -- but
//                 it is a statement about the ISA that is simply false.
//   under-accept  the decoder rejects an encoding the ISA does define, so a
//                 valid instruction takes an illegal-instruction trap.  Most
//                 of these are instructions this engine does not implement;
//                 the decoder is the wrong place to say so.
//
// Both are ratchets: the counts below are today's, and the test fails when
// either grows.  Shrinking them as instructions get implemented is the point.
//======================================================================
`timescale 1ns/1ps
module tb_aq_rvv_legal;

    // Both ratchets are at zero, so the decoder's verdict now agrees with the
    // disassembler everywhere in this space.  over-accept was the harder half:
    // claiming an encoding the ISA does not define is a false statement about
    // the ISA.  under-accept was the cost of the decoder refusing instructions
    // the engine does not implement; that refusal has moved to the execution
    // table, which is where "not implemented" belongs.
    localparam integer MAX_OVER  = 0;
    localparam integer MAX_UNDER = 0;

    // canonical vtype: e32/m1, vstart 0, FP enabled, default rounding
    localparam [2:0] SEW_E32 = 3'd2, LMUL_M1 = 3'd0;

    reg  [31:0] inst;
    reg         vill;
    reg  [2:0]  vsew, vlmul;
    reg  [6:0]  vstart;
    reg  [2:0]  frm;
    reg  [1:0]  fs;

    wire        vld, ill, opl;
    wire [3:0]  grp;
    wire [2:0]  form;
    wire [9:0]  eu;
    wire [19:0] func;
    wire        vset, vsetvl, vset_imm, imm_zero, vm;
    wire [4:0]  vd, vs1, vs2;
    wire [2:0]  width, nf;
    wire [1:0]  mop;
    wire        mew, ff;
    wire [4:0]  lumop;
    wire        dv, dl, de, d0, df, s0, s1, s2, sm;
    wire [4:0]  r0, r1, r2;
    wire        a0, a1, ai, af, ld, st;

    aq_rvv_decd dut (
        .inst(inst), .rvv_vill(vill), .rvv_vsew(vsew), .rvv_vlmul(vlmul),
        .rvv_vstart(vstart), .cp0_frm(frm), .cp0_fs(fs),
        .vec_vld(vld), .vec_illegal(ill), .vec_op_legal(opl),
        .vec_grp(grp), .vec_form(form),
        .vec_eu(eu), .vec_func(func), .vec_vset(vset), .vec_vsetvl(vsetvl),
        .vec_vset_imm(vset_imm), .vec_imm_zero(imm_zero),
    .vec_imm_kind(),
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
        .vec_dst_eew(), .vec_dst_emul(), .vec_s0_eew(), .vec_s0_emul(),
        .vec_s1_eew(), .vec_s1_emul()
    );

    reg  [2:0] o_form;
    reg  [5:0] o_f6;
    reg        o_vm;
    reg  [4:0] o_vs1;
    wire       legal;

    aq_rvv_legal u_oracle (
        .form(o_form), .funct6(o_f6), .vm(o_vm), .vs1(o_vs1), .legal(legal)
    );

    // vs2 is held at 0 and vd at 8, the same canonical values the oracle
    // samples: several unary instructions require the bits they do not use to
    // be zero, and a non-zero vs2 makes them look unallocated.  What happens
    // for other vs2 values is pinned by directed tests, not by this sweep.
    function [31:0] mk;
        input [2:0] f3;
        input [5:0] f6;
        input       v;
        input [4:0] a1;
        begin
            mk = {f6, v, 5'd0, a1, f3, 5'd8, 7'b1010111};
        end
    endfunction

    integer f3, f6, vmi, a1i;
    integer n_over, n_under;

    // one bitmask per (form, funct6, vm) space: which vs1 values disagree.
    // A per-key listing is unreadable and gets truncated; the space summary is
    // what tells you which table entry to open.
    reg [31:0] over_mask  [0:7*64*2-1];
    reg [31:0] under_mask [0:7*64*2-1];
    reg [5:0]  f6v;                      // typed funct6 for display
    integer sp, si, nsp_over, nsp_under;

    initial begin
        vill = 1'b0; vsew = SEW_E32; vlmul = LMUL_M1; vstart = 7'd0;
        frm = 3'd0; fs = 2'b11;

        n_over = 0; n_under = 0;
        for (sp = 0; sp < 7*64*2; sp = sp + 1) begin
            over_mask[sp] = 32'd0;
            under_mask[sp] = 32'd0;
        end

        for (f3 = 0; f3 < 7; f3 = f3 + 1) begin
            for (f6 = 0; f6 < 64; f6 = f6 + 1) begin
                for (vmi = 0; vmi < 2; vmi = vmi + 1) begin
                    for (a1i = 0; a1i < 32; a1i = a1i + 1) begin
                        inst  = mk(f3[2:0], f6[5:0], vmi[0], a1i[4:0]);
                        o_form = f3[2:0];
                        o_f6   = f6[5:0];
                        o_vm   = vmi[0];
                        o_vs1  = a1i[4:0];
                        #1;

                        si = (f3 * 128) + (f6 * 2) + vmi;
                        if (opl && !legal) begin
                            n_over = n_over + 1;
                            over_mask[si] = over_mask[si] | (32'd1 << a1i);
                        end else if (!opl && legal) begin
                            n_under = n_under + 1;
                            under_mask[si] = under_mask[si] | (32'd1 << a1i);
                        end
                    end
                end
            end
        end

        // per-space summary: which table entries disagree, and over how much of
        // the vs1 field
        nsp_over = 0; nsp_under = 0;
        $display("  over-accept spaces (decoder claims an encoding the ISA does not define):");
        for (sp = 0; sp < 7*64*2; sp = sp + 1) begin
            if (over_mask[sp] !== 32'd0) begin
                nsp_over = nsp_over + 1;
                f6v = ((sp % 128) / 2);
                $display("    form=%0d funct6=%02h vm=%0d vs1 mask=%08h",
                         (sp / 128), f6v, (sp % 2), over_mask[sp]);
            end
        end
        $display("  under-accept spaces (ISA defines an encoding the decoder rejects):");
        for (sp = 0; sp < 7*64*2; sp = sp + 1) begin
            if (under_mask[sp] !== 32'd0) begin
                nsp_under = nsp_under + 1;
                f6v = ((sp % 128) / 2);
                $display("    form=%0d funct6=%02h vm=%0d vs1 mask=%08h",
                         (sp / 128), f6v, (sp % 2), under_mask[sp]);
            end
        end
        $display("tb_aq_rvv_legal: 28672 keys, %0d over-accept in %0d spaces, %0d under-accept in %0d spaces",
                 n_over, nsp_over, n_under, nsp_under);

        // form is the funct3 field: 0 OPIVV, 1 OPFVV, 2 OPMVV, 3 OPIVI,
        // 4 OPIVX, 5 OPFVF, 6 OPMVX
        if (n_over > MAX_OVER) begin
            $display("FAIL tb_aq_rvv_legal: over-accept grew past %0d", MAX_OVER);
        end else if (n_under > MAX_UNDER) begin
            $display("FAIL tb_aq_rvv_legal: under-accept grew past %0d", MAX_UNDER);
        end else begin
            $display("PASS tb_aq_rvv_legal");
        end
        $finish;
    end

endmodule
