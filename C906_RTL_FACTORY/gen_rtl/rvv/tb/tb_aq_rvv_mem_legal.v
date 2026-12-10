//======================================================================
// tb_aq_rvv_mem_legal.v -- aq_rvv_decd's vector load/store legality vs the ISA
//
// The vector load/store opcodes are decoded by hand in aq_rvv_decd, over
// (is_store, mop, sumop/lumop, width) plus the nf, mew and vm bits.  The rules
// are not obvious -- whole-register forms restrict nf to 1/2/4/8, mask forms
// forbid vm=1, and 0x3e-style mistakes are possible in any of them -- so they
// are compared against a table read out of a disassembler.
//
// Key space: 2 stores x 4 mop x 5 lumop samples x 8 width x 8 nf x 2 mew x
// 2 vm = 5120 encodings.
//
// Scope note: where the disassembly is a scalar FP load/store (width 010/011
// with nf=0, mop=0) the oracle records nothing, and the vector decoder claims
// nothing, so those keys agree at "illegal" for the vector side.  That is the
// intended meaning -- they belong to the scalar decoder.
//======================================================================
`timescale 1ns/1ps
module tb_aq_rvv_mem_legal;

    localparam integer MAX_OVER  = 0;
    localparam integer MAX_UNDER = 0;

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
        .vec_lsu_load(ld), .vec_lsu_store(st)
    );

    reg  [0:0] o_st;
    reg  [1:0] o_mop;
    reg  [4:0] o_lu;
    reg  [2:0] o_wd, o_nf;
    reg        o_mew, o_vm;
    wire       legal;

    // 2dw: the fork's segment trap.  aq_rvv_decd makes every non-whole-
    // register form with nf>0 illegal (the sequencer, the only vector
    // memory engine, has no nf handling; a dispatched segment would
    // silently execute as nf=0).  The oracle above stays the ISA truth;
    // this overlay applies the fork's rule before comparing, so the
    // ratchets also pin the trap itself -- a decoder that re-accepts
    // segments turns them back into over-accepts.
    wire legal_fork = legal && ((o_nf == 3'd0) ||
                                (o_mop == 2'b00 && o_lu == 5'd8))
                      // 2dx: the whole walk runs at the form's own EEW
                      // while the AG's splitter steps vtype's SEW, so the
                      // beat counts agree only while EEW == SEW; the
                      // decoder traps the mismatch.  The sweep pins
                      // vsew=e32, so the whole keys that stay legal are
                      // the e32 loads (vl1re32/vl2re32/vl4re32/vl8re32,
                      // width 110); every whole store traps (width 000:
                      // EEW 8 != SEW 32).
                      && ((o_mop != 2'b00 || o_lu != 5'd8) ||
                          (o_wd[1:0] == vsew[1:0]));

    aq_rvv_mem_legal u_oracle (
        .store(o_st), .mop(o_mop), .lumop(o_lu), .width(o_wd),
        .nf(o_nf), .mew(o_mew), .vm(o_vm), .legal(legal)
    );

    function [31:0] mk;
        input       store;
        input [1:0] mp;
        input [4:0] lu;
        input [2:0] wd;
        input [2:0] nfx;
        input       mewx;
        input       vmx;
        begin
            mk = {nfx, mewx, mp, vmx, lu, 5'd10, wd, 5'd8,
                  store ? 7'b0100111 : 7'b0000111};
        end
    endfunction

    integer sti, mopi, lui, wdi, nfi, mewi, vmi;
    integer lu_val;
    integer n_over, n_under, nsp_over, nsp_under;
    reg [31:0] over_rows  [0:1023];
    reg [31:0] under_rows [0:1023];

    initial begin
        vill = 1'b0; vsew = 3'd2; vlmul = 3'd0; vstart = 7'd0;
        frm = 3'd0; fs = 2'b11;
        n_over = 0; n_under = 0; nsp_over = 0; nsp_under = 0;

        for (sti = 0; sti < 2; sti = sti + 1)
        for (mopi = 0; mopi < 4; mopi = mopi + 1)
        for (lui = 0; lui < 5; lui = lui + 1)
        for (wdi = 0; wdi < 8; wdi = wdi + 1)
        for (nfi = 0; nfi < 8; nfi = nfi + 1)
        for (mewi = 0; mewi < 2; mewi = mewi + 1)
        for (vmi = 0; vmi < 2; vmi = vmi + 1) begin
            // lumop samples: unit-stride, whole-register, mask, fault-only-first,
            // and one unallocated value (1)
            case (lui)
            0: lu_val = 0;   1: lu_val = 8;   2: lu_val = 11;
            3: lu_val = 16;  default: lu_val = 1;
            endcase
            inst = mk(sti[0], mopi[1:0], lu_val[4:0],
                      wdi[2:0], nfi[2:0], mewi[0], vmi[0]);
            o_st = sti[0]; o_mop = mopi[1:0];
            o_lu = lu_val[4:0];
            o_wd = wdi[2:0]; o_nf = nfi[2:0]; o_mew = mewi[0]; o_vm = vmi[0];
            #1;

            if (opl && !legal_fork) begin
                if (n_over < 1024)
                    over_rows[n_over] = {sti[0], mopi[1:0], o_lu, wdi[2:0],
                                         nfi[2:0], mewi[0], vmi[0]};
                n_over = n_over + 1;
            end else if (!opl && legal_fork) begin
                if (n_under < 1024)
                    under_rows[n_under] = {sti[0], mopi[1:0], o_lu, wdi[2:0],
                                           nfi[2:0], mewi[0], vmi[0]};
                n_under = n_under + 1;
            end
        end

        for (mopi = 0; mopi < n_over && mopi < 40; mopi = mopi + 1)
            $display("  over-accept : st=%0d mop=%0d lumop=%0d width=%0d nf=%0d mew=%0d vm=%0d",
                     over_rows[mopi][15], over_rows[mopi][14:13], over_rows[mopi][12:8],
                     over_rows[mopi][7:5], over_rows[mopi][4:2], over_rows[mopi][1],
                     over_rows[mopi][0]);
        for (mopi = 0; mopi < n_under && mopi < 40; mopi = mopi + 1)
            $display("  under-accept: st=%0d mop=%0d lumop=%0d width=%0d nf=%0d mew=%0d vm=%0d",
                     under_rows[mopi][15], under_rows[mopi][14:13], under_rows[mopi][12:8],
                     under_rows[mopi][7:5], under_rows[mopi][4:2], under_rows[mopi][1],
                     under_rows[mopi][0]);

        $display("tb_aq_rvv_mem_legal: 5120 keys, %0d over-accept, %0d under-accept",
                 n_over, n_under);
        if (n_over > MAX_OVER)
            $display("FAIL tb_aq_rvv_mem_legal: over-accept grew past %0d", MAX_OVER);
        else if (n_under > MAX_UNDER)
            $display("FAIL tb_aq_rvv_mem_legal: under-accept grew past %0d", MAX_UNDER);
        else
            $display("PASS tb_aq_rvv_mem_legal");
        $finish;
    end

endmodule
