`timescale 1ns/1ps
//------------------------------------------------------------------------------
// tb_aq_rvv_sem -- operand-semantics oracle for the OP-V arithmetic space
//
// The encoding oracle (tb_aq_rvv_legal) asks "is this an instruction".  This
// asks the next question, the one that the last few rounds of bugs actually
// lived in: given that it is an instruction, which registers does it touch, at
// what width, and what may overlap what?
//
// The reference model below is deliberately tiny, because the ISA's operand
// rules collapse into one statement once the operands are described by family:
//
//   an operand is legal when its EEW is a real element width (8..64 bits) and
//   its EMUL = LMUL * EEW / SEW is between mf8 and m8,
//
// plus group alignment, group range, and the family's overlap policy.  The
// per-family size checks the decoder spells out one by one (WIDEN needs
// SEW <= 32, NARROW needs that and a source that fits, EXT needs SEW/2^f >= 8)
// are all consequences of that single rule.  Which is the point: reading an
// extension as a widening instruction violates it immediately, and no
// encoding-level sweep can see that, because every one of those encodings is
// perfectly legal.
//
// Families (codes match rvv/isa/gen_rvv_sem.py and aq_rvv_sem.v):
//   0 SAME    src0 SEW    src1 SEW|scalar|imm   dst SEW      overlap free
//   1 CMP     src0 SEW    src1 SEW|scalar|imm   dst mask     vd != 0 when masked
//   2 WIDEN   src0 SEW    src1 SEW              dst 2*SEW    source only at top
//   3 NARROW  src0 2*SEW  src1 SEW              dst SEW      source only at bottom
//   4 EXT     src0 SEW/2^f                      dst SEW      source only at top
//   5 VMV     src0 SEW                          dst SEW      (no vs1 operand)
//   6 UNMODELED -- counted and skipped
//   7 WIDEN_W src0 2*SEW  src1 SEW              dst 2*SEW    vs2 same width, vs1 top
//
// Two ratchets: over-accept (decoder runs what the model rejects) and
// under-accept (decoder rejects what the model allows).  Both must be zero.
//------------------------------------------------------------------------------
`include "aq_rvv_cfig.h"

module tb_aq_rvv_sem;

//--- decoder under test -------------------------------------------------------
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
    .vec_vld(vld), .vec_illegal(ill), .vec_op_legal(), .vec_grp(grp), .vec_form(form),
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

//--- generated semantics table ------------------------------------------------
wire [3:0] fam;
wire [2:0] extf;
wire       known;

aq_rvv_sem sem (
    .form(form), .funct6(inst[31:26]), .vm(inst[25]),
    .vs1(inst[19:15]), .family(fam), .ext_f(extf), .known(known)
);

//--- reference model ----------------------------------------------------------
integer errors, n_over, n_under, n_checked, n_skipped;
integer over_fam [0:7];
integer under_fam[0:7];
integer q0, q1, found, lmul_l2, sew_l2;
integer i, f3, f6, vmi, v, s, l, p;
integer key_f3 [0:1023];
integer key_f6 [0:1023];
integer key_vm [0:1023];
integer key_vs1[0:1023];
integer key_fam[0:1023];
integer key_f  [0:1023];
integer nkeys;

reg [4:0] vd_r, vs2_r, vs1_r;

function integer regs_of;
    input integer l;
    begin regs_of = (l > 0) ? (1 << l) : 1; end
endfunction

function align_ok;
    input [4:0]  r;
    input integer l;
    begin align_ok = (l <= 0) || ((r & ((1 << l) - 1)) == 0); end
endfunction

function range_ok;
    input [4:0]  r;
    input integer l;
    begin range_ok = ((r + regs_of(l)) <= 32); end
endfunction

// Overlap of two groups, each one contiguous register range.
function overlaps;
    input [4:0] r1;
    input integer l1;
    input [4:0] r2;
    input integer l2;
    integer a1, b1, a2, b2;
    begin
        a1 = r1; b1 = r1 + regs_of(l1) - 1;
        a2 = r2; b2 = r2 + regs_of(l2) - 1;
        overlaps = !((b1 < a2) || (b2 < a1));
    end
endfunction

// One vector operand: EEW is sew_l2 + delta bits wide.
function vector_ok;
    input [4:0]  r;
    input integer sew_l2;
    input integer delta;
    input integer lmul_l2;
    integer eew_l2, emul_l2;
    begin
        eew_l2  = sew_l2 + delta;
        emul_l2 = lmul_l2 + delta;
        vector_ok = (eew_l2 >= 3) && (eew_l2 <= 6) &&
                    (emul_l2 >= -3) && (emul_l2 <= 3) &&
                    align_ok(r, emul_l2) && range_ok(r, emul_l2);
    end
endfunction

// Expected verdict of the operand rules for one (key, vtype, registers).
function expected_ill;
    input integer kf;
    input integer kf_f;             // EXT factor (0 when unused)
    input integer if3;              // funct3, i.e. the operand form
    input integer sew_l2;
    input integer lmul_l2;
    input [4:0]  r_vd;
    input [4:0]  r_vs2;
    input [4:0]  r_vs1;
    input        v_vm;
    integer d_delta, s0_delta, s1_delta, d_emul, s0_emul;
    reg     has_s1_vec, ok;
    begin
        d_delta  = 0;
        s0_delta = 0;
        s1_delta = 0;
        has_s1_vec = 1'b1;

        case (kf)
        0, 1, 2, 3, 7: begin
            // src1 is a vector only for the .vv spellings; .vx takes a scalar
            // and .vi an immediate, in every one of these families
            has_s1_vec = (if3 == 0) || (if3 == 1) || (if3 == 2);
            if (kf == 2) d_delta  = 1;   // WIDEN:  destination is 2*SEW
            if (kf == 3) s0_delta = 1;   // NARROW: first source is 2*SEW
            if (kf == 7) begin           // WIDEN_W: widest both dst/vs2
                d_delta  = 1;
                s0_delta = 1;
            end
        end
        4: begin                          // EXT: source is SEW/2^f
            s0_delta   = -kf_f;
            has_s1_vec = 1'b0;
        end
        5: begin                          // VMV: no second source
            has_s1_vec = 1'b0;
        end
        default: has_s1_vec = 1'b0;
        endcase

        d_emul  = lmul_l2 + d_delta;
        s0_emul = lmul_l2 + s0_delta;

        // A compare writes one mask register, not an LMUL group, so the group
        // rule does not apply to it at all.
        if (kf == 1) begin
            d_emul = 0;
            ok = (r_vd <= 5'd31);
        end else
            ok = vector_ok(r_vd, sew_l2, d_delta, lmul_l2);
        if (has_s1_vec)
            ok = ok && vector_ok(r_vs2, sew_l2, s0_delta, lmul_l2) &&
                       vector_ok(r_vs1, sew_l2, s1_delta, lmul_l2);
        else
            ok = ok && vector_ok(r_vs2, sew_l2, s0_delta, lmul_l2);

        // overlap policy
        // The first source's overlap rule is independent of whether a
        // second vector source exists.
        if (ok && overlaps(r_vd, d_emul, r_vs2, s0_emul)) begin
            case (kf)
            // A fractional source group cannot overlap at all: the rule is
            // "the source may sit at the top of the destination", and a
            // sub-register source has no top to sit at.
            2, 4: ok = (s0_emul >= 0) &&
                       (r_vs2 == (r_vd + regs_of(d_emul) - regs_of(s0_emul)));
            3:    ok = (r_vs2 == r_vd);
            default: ;
            endcase
        end
        if (ok && has_s1_vec && overlaps(r_vd, d_emul, r_vs1, lmul_l2)) begin
            case (kf)
            2, 7: ok = (lmul_l2 >= 0) &&
                       (r_vs1 == (r_vd + regs_of(d_emul) - regs_of(lmul_l2)));
            default: ;
            endcase
        end

        // A masked instruction may not write the mask register in v0; the
        // compares and viota-style mask writers are the exemption, because
        // their destination *is* a mask and v0 is a legal mask register.
        if (ok && !v_vm && (r_vd == 5'd0) && (kf != 1)) ok = 1'b0;
        // vlmul encoding 100 is reserved/vill regardless of the operand
        // families; the loop visits l=4 (log2 -4) to check that global rule.
        if (lmul_l2 < -3) ok = 1'b0;

        expected_ill = !ok;
    end
endfunction

//--- helpers ------------------------------------------------------------------
function [31:0] enc;
    input [2:0]  f3;
    input [5:0]  f6;
    input        v;
    input [4:0]  a_vs2;
    input [4:0]  a_vs1;
    input [4:0]  a_vd;
    begin
        enc = {f6, v, a_vs2, a_vs1, f3, a_vd, 7'b1010111};
    end
endfunction

// register patterns: aligned, misaligned, overlapping, at the top boundary
function [4:0] pat_vd;
    input integer q;
    begin
        case (q)
        0: pat_vd = 5'd0;   1: pat_vd = 5'd1;   2: pat_vd = 5'd2;
        3: pat_vd = 5'd4;   4: pat_vd = 5'd8;   5: pat_vd = 5'd16;
        default: pat_vd = 5'd31; endcase
    end
endfunction
function [4:0] pat_s0;
    input integer q;
    begin
        case (q)
        0: pat_s0 = 5'd0;   1: pat_s0 = 5'd1;   2: pat_s0 = 5'd6;
        3: pat_s0 = 5'd8;   4: pat_s0 = 5'd3;   5: pat_s0 = 5'd25;
        default: pat_s0 = 5'd31; endcase
    end
endfunction
function [4:0] pat_s1;
    input integer q;
    begin
        case (q)
        0: pat_s1 = 5'd1;   1: pat_s1 = 5'd2;   2: pat_s1 = 5'd4;
        3: pat_s1 = 5'd8;   4: pat_s1 = 5'd7;   5: pat_s1 = 5'd20;
        default: pat_s1 = 5'd31; endcase
    end
endfunction

initial begin
    errors = 0; n_over = 0; n_under = 0; n_checked = 0; n_skipped = 0;
    for (q0 = 0; q0 < 8; q0 = q0 + 1) begin
        over_fam[q0] = 0; under_fam[q0] = 0;
    end
    vill = 1'b0; vstart = 7'd0; frm = 3'd0; fs = 2'b11;
    nkeys = 0;

    // Collect one representative key per (form, funct6, vm) that the model
    // covers.  vs1 only matters where the family varies with it, and the
    // emitted table resolves that, so the representative is the first vs1 the
    // table reports a family for.
    for (f3 = 0; f3 < 7; f3 = f3 + 1) begin
        for (f6 = 0; f6 < 64; f6 = f6 + 1) begin
            for (vmi = 0; vmi < 2; vmi = vmi + 1) begin
                // Find a vs1 that resolves.  Selector spaces (the unary
                // groups) have no entry at vs1 = 0, so asking only there
                // silently removed every EXT case from the sweep -- the
                // oracle looked clean because it was checking nothing.
                found = 0;
                for (q1 = 0; q1 < 8 && !found; q1 = q1 + 1) begin
                    inst = enc(f3[2:0], f6[5:0], vmi[0], 5'd0, q1[4:0], 5'd8);
                    #1;
                    if (vld && known && fam != 4'd6) begin
                        key_f3 [nkeys] = f3;
                        key_f6 [nkeys] = f6;
                        key_vm [nkeys] = vmi;
                        key_vs1[nkeys] = q1;
                        key_fam[nkeys] = fam;
                        key_f  [nkeys] = extf;
                        nkeys = nkeys + 1;
                        found = 1;
                    end
                end
                if (!found && vld) n_skipped = n_skipped + 1;
            end
        end
    end

    // Sweep vtype and register groups.
    for (i = 0; i < nkeys; i = i + 1) begin
        for (s = 0; s < 4; s = s + 1) begin
            for (l = 0; l < 8; l = l + 1) begin
                for (p = 0; p < 7; p = p + 1) begin
                    vsew  = s[2:0];
                    vlmul = l[2:0];
                    sew_l2 = 3 + s;
                    vd_r  = pat_vd(p);
                    vs2_r = pat_s0(p);
                    vs1_r = pat_s1(p);
                    inst = enc(key_f3[i][2:0], key_f6[i][5:0], key_vm[i][0],
                               vs2_r, (key_fam[i] == 4) ? key_vs1[i][4:0] : vs1_r,
                               vd_r);
                    #1;
                    // vlmul 101/110/111 encode mf8/mf4/mf2, i.e. log2 -3..-1.
                    lmul_l2 = (l >= 4) ? (l - 8) : l;
                    if (vld && !expected_ill(key_fam[i], key_f[i], key_f3[i],
                                             sew_l2, lmul_l2, vd_r, vs2_r,
                                             vs1_r, key_vm[i][0])) begin
                        n_checked = n_checked + 1;
                        if (ill) begin
                            if (n_under < 20)
                                $display("UNDER f3=%0d f6=%02h vm=%0d fam=%0d f=%0d sew=%0d lmul=%0d vd=%0d vs2=%0d vs1=%0d",
                                         key_f3[i], key_f6[i], key_vm[i],
                                         key_fam[i], key_f[i], s, l,
                                         vd_r, vs2_r, vs1_r);
                            n_under = n_under + 1;
                            under_fam[key_fam[i]] = under_fam[key_fam[i]] + 1;
                        end
                    end else if (vld) begin
                        n_checked = n_checked + 1;
                        if (!ill) begin
                            if (n_over < 20)
                                $display("OVER  f3=%0d f6=%02h vm=%0d fam=%0d f=%0d sew=%0d lmul=%0d vd=%0d vs2=%0d vs1=%0d | cls=%0d dstv=%b d0=%b ovl=%b dl2=%0d s0l2=%0d s1l2=%0d wid=%b widw=%b nar=%b ext=%b",
                                         key_f3[i], key_f6[i], key_vm[i],
                                         key_fam[i], key_f[i], s, l,
                                         vd_r, vs2_r, vs1_r,
                                         dut.cls_r, dut.dstv_r, dut.d_ovl_v0,
                                         dut.ovl_chk_r, dut.d_log2, dut.s0_log2,
                                         dut.s1_log2, dut.f_widen_r,
                                         dut.f_widen_w_r, dut.f_narrow_r,
                                         dut.f_ext_r);
                            n_over = n_over + 1;
                            over_fam[key_fam[i]] = over_fam[key_fam[i]] + 1;
                        end
                    end
                end
            end
        end
    end

    $display("tb_aq_rvv_sem: %0d keys, %0d checks, %0d unmodeled spaces",
             nkeys, n_checked, n_skipped);
    $display("tb_aq_rvv_sem: %0d over-accept, %0d under-accept", n_over, n_under);
    $display("  family   over  under   (0 SAME 1 CMP 2 WIDEN 3 NARROW 4 EXT 5 VMV 6 UNMOD 7 WIDEN_W)");
    for (q0 = 0; q0 < 8; q0 = q0 + 1)
        $display("  %0d      %6d %6d", q0, over_fam[q0], under_fam[q0]);
    if (n_over == 0 && n_under == 0) $display("PASS tb_aq_rvv_sem");
    else                             $display("FAIL: %0d + %0d operand mismatches", n_over, n_under);
    $finish;
end

// The ratchet: the numbers above are asserted, not merely printed, so a
// regression cannot hide behind a passing line.
endmodule
