`timescale 1ns/1ps
//------------------------------------------------------------------------------
// tb_aq_rvv_mem_sem -- operand-semantics oracle for the vector memory space
//
// The encoding oracle (tb_aq_rvv_mem_legal) asks "does this load/store exist".
// This asks the question the last two rounds of memory bugs actually lived in:
// given that it exists, which register groups does it touch, and how wide is
// each one?
//
// The reference model is one statement, applied per operand group:
//
//   a group is legal when its EEW is a real element width (8..64 bits), its
//   EMUL = LMUL * EEW / SEW is between mf8 and m8, it is aligned to its own
//   size, it fits under v31, and the whole multi-field span is at most 8
//   registers.
//
// The only thing that differs between families is *which* EEW sizes a group:
//
//   UNIT / FF / STRIDED  data group   EEW = the access width,  nf fields
//   INDEXED              data group   EEW = SEW                nf fields
//                        index group  EEW = the access width,  1 field
//   WHOLE                one group    EMUL = nreg = nf+1,       1 field
//   MASKMEM              one group    EMUL = m1
//
// The two bugs this catches, both of which the encoding sweep cannot see
// because every one of those encodings is perfectly legal:
//
//   - a store's data lives in the vs3 field and is sized by the memory EEW,
//     so checking it at SEW/LMUL both accepts too-wide groups (e8 with a
//     vse64.v spelling) and rejects legal ones (e64 with vse8.v);
//   - an indexed op's data is SEW wide while its index is EEW wide, so
//     sizing the data by the access width is wrong in both directions.
//
// Two ratchets: over-accept (decoder runs what the model rejects) and
// under-accept (decoder rejects what the model allows).  Both must be zero.
//------------------------------------------------------------------------------
`include "aq_rvv_cfig.h"

module tb_aq_rvv_mem_sem;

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
wire        dv, dl, de, d0, df;
wire        sv0, sv1, sv2, svm;
wire [4:0]  or0, or1, or2;
wire        a0, a1, ai, af, ld, st;

aq_rvv_decd dut (
    .inst(inst), .rvv_vill(vill), .rvv_vsew(vsew), .rvv_vlmul(vlmul),
    .rvv_vstart(vstart), .cp0_frm(frm), .cp0_fs(fs),
    .vec_vld(vld), .vec_illegal(ill), .vec_grp(grp), .vec_form(form),
    .vec_eu(eu), .vec_func(func), .vec_vset(vset), .vec_vsetvl(vsetvl),
    .vec_vset_imm(vset_imm), .vec_imm_zero(imm_zero),
    .vec_imm_kind(),
    .vec_vm(vm), .vec_vd(vd), .vec_vs1(vs1),
    .vec_vs2(vs2), .vec_width(width), .vec_nf(nf), .vec_mop(mop),
    .vec_mew(mew), .vec_ff(ff), .vec_lumop(lumop),
    .vec_dstv_vld(dv), .vec_dstv_late_vld(dl), .vec_dste_vld(de),
    .vec_dst0_vld(d0), .vec_dstf_vld(df),
    .vec_srcv0_vld(sv0), .vec_srcv1_vld(sv1), .vec_srcv2_vld(sv2),
    .vec_srcvm_vld(svm), .vec_srcv0_reg(or0), .vec_srcv1_reg(or1),
    .vec_srcv2_reg(or2), .vec_src0_vld(a0), .vec_src1_vld(a1),
    .vec_src1_imm_vld(ai), .vec_srcf1_vld(af),
    .vec_lsu_load(ld), .vec_lsu_store(st)
);

//--- generated semantics table ------------------------------------------------
reg         k_store;
reg  [1:0]  k_mop;
reg  [4:0]  k_lumop;
reg  [2:0]  k_width;
reg  [2:0]  k_nf;
reg         k_vm;
wire [3:0]  t_fam;
wire        t_known;

aq_rvv_mem_sem sem (
    .store(k_store), .mop(k_mop), .lumop(k_lumop), .width(k_width),
    .nf(k_nf), .vm(k_vm), .family(t_fam), .known(t_known)
);

//--- reference model ----------------------------------------------------------
integer errors, n_over, n_under, n_checked, n_skipped, n_keys, n_rej;
integer over_fam [0:5];
integer under_fam[0:5];
integer rej_fam  [0:5];

integer key_store [0:2047];
integer key_mop   [0:2047];
integer key_lumop [0:2047];
integer key_width [0:2047];
integer key_nf    [0:2047];
integer key_vm    [0:2047];
integer key_fam   [0:2047];

integer lumops [0:4];

integer i, sto, mp, lui, wv, nv, vmi, lmul_i, sew_i, pat, p, q;
integer lmul_l2, sew_l2, eew_l2;
integer lu_val, fld_val, nfields, d_log, i_log;
reg [4:0] rv, ri;
reg [6:0] opc;
reg       exp_ill;

function integer regs_of;
    input integer l;
    begin regs_of = (l > 0) ? (1 << l) : 1; end
endfunction

function align_ok;
    input [4:0]  r;
    input integer l;
    begin align_ok = (l <= 0) || ((r & ((1 << l) - 1)) == 0); end
endfunction

// A field span of n groups: no more than 8 registers, and no wrap past v31.
function span_ok;
    input [4:0]  r;
    input integer l;
    input integer n;
    integer span;
    begin
        span = regs_of(l) * n;
        span_ok = (span <= 8) && ((r + span) <= 32);
    end
endfunction

function nreg_ok;
    input integer n;
    begin nreg_ok = (n == 1) || (n == 2) || (n == 4) || (n == 8); end
endfunction

function integer l2_of_nreg;
    input integer n;
    begin
        l2_of_nreg = (n == 1) ? 0 : (n == 2) ? 1 : (n == 4) ? 2 : 3;
    end
endfunction

// Expected verdict of the operand rules for one (key, vtype, registers).
function expected_ill;
    input integer fam;
    input integer sew_l2_i;         // log2(SEW) = 3 + vsew
    input integer eew_l2_i;         // log2(access EEW) = 3 + width_l2
    input integer lmul_l2_i;
    input integer nfv;              // the nf field, 0..7
    input [4:0]   rv_i;             // the data register (vd field)
    input [4:0]   ri_i;             // the vs2 field  (index for INDEXED)
    input         vm_i;
    input         store_i;
    integer d_log, i_log, nfields, d_end, i_end;
    reg ok;
    begin
        ok = 1'b1;
        nfields = nfv + 1;
        if (fam == 3)                       d_log = lmul_l2_i;
        else if (fam == 4) begin            d_log = l2_of_nreg(nfv + 1); nfields = 1; end
        else if (fam == 5) begin            d_log = 0;                  nfields = 1; end
        else                                d_log = lmul_l2_i + eew_l2_i - sew_l2_i;

        ok = ok && (d_log >= -3) && (d_log <= 3);
        ok = ok && align_ok(rv_i, d_log);
        ok = ok && span_ok(rv_i, d_log, nfields);
        if (fam == 4) ok = ok && nreg_ok(nfv + 1);

        if (fam == 3) begin
            i_log = lmul_l2_i + eew_l2_i - sew_l2_i;
            ok = ok && (i_log >= -3) && (i_log <= 3);
            ok = ok && align_ok(ri_i, i_log);
            ok = ok && span_ok(ri_i, i_log, 1);
            // The index group may overlap the destination group at one slot
            // only: at vd when the index is at least as wide, otherwise at the
            // top of the destination.  A narrower index group with a fractional
            // EMUL has no slot and may not overlap, nor may a multi-field
            // destination.  A store is exempt because both of its operands are
            // read.  Checked against spike and qemu on every case.
            if (!store_i) begin
                d_end = rv_i + regs_of(d_log) * nfields - 1;
                i_end = ri_i + regs_of(i_log) - 1;
                if ((rv_i <= i_end) && (ri_i <= d_end)) begin
                    if (nfields != 1)
                        ok = 1'b0;
                    else if ((i_log < d_log) && (i_log < 0))
                        ok = 1'b0;
                    else if (i_log >= d_log)
                        ok = ok && (ri_i == rv_i);
                    else
                        ok = ok && (ri_i == (rv_i + regs_of(d_log) - regs_of(i_log)));
                end
            end
        end

        // a masked load may not write v0
        if (!vm_i && !store_i && (rv_i == 5'd0)) ok = 1'b0;

        expected_ill = !ok;
    end
endfunction

//--- stimulus -----------------------------------------------------------------
initial begin
    lumops[0] = 0;      // unit-stride
    lumops[1] = 1;      // no such lumop: must be absent from the table
    lumops[2] = 8;      // whole register
    lumops[3] = 11;     // mask
    lumops[4] = 16;     // fault-only-first (load only)

    vill   = 1'b0;
    vstart = 7'd0;
    frm    = 3'd0;
    fs     = 2'b11;

    errors = 0; n_over = 0; n_under = 0; n_checked = 0; n_skipped = 0;
    n_rej = 0;
    for (p = 0; p < 6; p = p + 1) begin
        over_fam[p] = 0; under_fam[p] = 0; rej_fam[p] = 0;
    end

    //---- collect the keys the table claims ----------------------------------
    n_keys = 0;
    for (sto = 0; sto < 2; sto = sto + 1)
    for (mp  = 0; mp  < 4; mp  = mp  + 1)
    for (lui = 0; lui < 5; lui = lui + 1)
    for (wv  = 0; wv  < 8; wv  = wv  + 1)
    for (nv  = 0; nv  < 8; nv  = nv  + 1)
    for (vmi = 0; vmi < 2; vmi = vmi + 1) begin
        lu_val = (mp == 0) ? lumops[lui] : 0;      // folded for strided/indexed
        if (mp == 0 || lumops[lui] == 0) begin
            k_store = sto[0]; k_mop = mp[1:0]; k_lumop = lu_val[4:0];
            k_width = wv[2:0]; k_nf = nv[2:0]; k_vm = vmi[0];
            #1;
            if (t_known) begin
                key_store[n_keys] = sto;
                key_mop  [n_keys] = mp;
                key_lumop[n_keys] = lu_val;
                key_width[n_keys] = wv;
                key_nf   [n_keys] = nv;
                key_vm   [n_keys] = vmi;
                key_fam  [n_keys] = t_fam;
                n_keys = n_keys + 1;
                if (n_keys > 2048) begin
                    $display("FAIL tb_aq_rvv_mem_sem: key table overflow");
                    $finish;
                end
            end
        end
    end

    //---- sweep keys x vtype x register patterns -----------------------------
    for (i = 0; i < n_keys; i = i + 1) begin
        if (key_fam[i] == 6) begin
            n_skipped = n_skipped + 1;
        end
        else begin
        for (lmul_i = 0; lmul_i < 8; lmul_i = lmul_i + 1) begin
            if (lmul_i != 4) begin            // 100 is the reserved LMUL
            for (sew_i = 0; sew_i < 4; sew_i = sew_i + 1) begin
                for (pat = 0; pat < 4; pat = pat + 1) begin
                    case (pat)
                    0: begin rv = 5'd0;  ri = 5'd0;  end
                    1: begin rv = 5'd1;  ri = 5'd3;  end
                    2: begin rv = 5'd24; ri = 5'd28; end
                    default: begin rv = 5'd31; ri = 5'd30; end
                    endcase

                    lmul_l2 = (lmul_i >= 4) ? (lmul_i - 8) : lmul_i;
                    sew_l2  = 3 + sew_i;
                    eew_l2  = 3 + ((key_width[i] == 0) ? 0 :
                                   (key_width[i] == 5) ? 1 :
                                   (key_width[i] == 6) ? 2 : 3);
                    fld_val = (key_mop[i] == 0) ? key_lumop[i] : ri;

                    vsew  = sew_i[2:0];
                    vlmul = lmul_i[2:0];
                    opc   = key_store[i] ? 7'b0100111 : 7'b0000111;
                    inst  = {key_nf[i][2:0], 1'b0, key_mop[i][1:0],
                             key_vm[i][0], fld_val[4:0], 5'b01010,
                             key_width[i][2:0], rv, opc};
                    #1;

                    exp_ill = expected_ill(key_fam[i], sew_l2, eew_l2, lmul_l2,
                                           key_nf[i], rv,
                                           (key_mop[i] == 0) ? 5'd0 : ri,
                                           key_vm[i][0], key_store[i]);
                    // 2dw: the fork's segment trap -- aq_rvv_decd makes nf>0
                    // illegal outside the WHOLE family (fam 4, where nf is
                    // the register count).  The model above stays the ISA
                    // semantics; this overlay mirrors the trap so both
                    // ratchets stay zero and the trap stays pinned.
                    if (key_nf[i] != 0 && key_fam[i] != 4)
                        exp_ill = 1'b1;

                    // M1 (2e0): the 2dx EEW==SEW overlay for the whole
                    // family (fam 4) is deleted.  2dz closed the AG's
                    // live SEW read (the seq's seq_sew export,
                    // aq_core.v:2936), so the walk, the split and the
                    // merge run at the captured EEW and the decoder no
                    // longer traps EEW != SEW; the model above -- the
                    // family's register-count group, SEW-independent by
                    // construction -- stands alone for fam 4 again.

                    n_checked = n_checked + 1;
                    if (exp_ill) begin
                        n_rej = n_rej + 1;
                        rej_fam[key_fam[i]] = rej_fam[key_fam[i]] + 1;
                    end
                    if (!vld) begin
                        n_under = n_under + 1;
                        under_fam[key_fam[i]] = under_fam[key_fam[i]] + 1;
                        if (n_under <= 12)
                            $display("NOCLAIM st=%0d mop=%0d lumop=%0d w=%0d nf=%0d vm=%0d fam=%0d sew=%0d lmul=%0d vd=%0d vs2=%0d",
                                     key_store[i], key_mop[i], key_lumop[i],
                                     key_width[i], key_nf[i], key_vm[i],
                                     key_fam[i], sew_i, lmul_i, rv, ri);
                    end
                    else if (!ill && exp_ill) begin
                        n_over = n_over + 1;
                        over_fam[key_fam[i]] = over_fam[key_fam[i]] + 1;
                        if (n_over <= 12)
                            $display("OVER  st=%0d mop=%0d lumop=%0d w=%0d nf=%0d vm=%0d fam=%0d sew=%0d lmul=%0d vd=%0d vs2=%0d | dstv=%b srcv0=%b srcv1=%b",
                                     key_store[i], key_mop[i], key_lumop[i],
                                     key_width[i], key_nf[i], key_vm[i],
                                     key_fam[i], sew_i, lmul_i, rv, ri,
                                     dv, sv0, sv1);
                    end
                    else if (ill && !exp_ill) begin
                        n_under = n_under + 1;
                        under_fam[key_fam[i]] = under_fam[key_fam[i]] + 1;
                        if (n_under <= 12)
                            $display("UNDER st=%0d mop=%0d lumop=%0d w=%0d nf=%0d vm=%0d fam=%0d sew=%0d lmul=%0d vd=%0d vs2=%0d | dstv=%b srcv0=%b srcv1=%b",
                                     key_store[i], key_mop[i], key_lumop[i],
                                     key_width[i], key_nf[i], key_vm[i],
                                     key_fam[i], sew_i, lmul_i, rv, ri,
                                     dv, sv0, sv1);
                    end
                end
            end
            end
        end
        end
    end

    $display("tb_aq_rvv_mem_sem: %0d keys, %0d checks, %0d families",
             n_keys, n_checked, n_skipped);
    $display("tb_aq_rvv_mem_sem: %0d over-accept, %0d under-accept", n_over, n_under);
    $display("  %0d of %0d checks expect a rejection", n_rej, n_checked);
    $display("  family   over  under  model-rejects   (0 UNIT 1 FF 2 STRIDED 3 INDEXED 4 WHOLE 5 MASKMEM)");
    for (q = 0; q < 6; q = q + 1)
        $display("  %0d      %6d %6d %6d", q, over_fam[q], under_fam[q], rej_fam[q]);
    if (n_over == 0 && n_under == 0 && n_rej > 0)
        $display("PASS tb_aq_rvv_mem_sem");
    else if (n_over == 0 && n_under == 0)
        $display("FAIL: the model never rejected anything, this sweep is vacuous");
    else                             $display("FAIL: %0d + %0d operand mismatches", n_over, n_under);
    $finish;
end

endmodule
