`timescale 1ns/1ps
`include "fp_fp2int_vectors_sv.h"
//======================================================================
// tb_aq_rvv_fp_fp2int_shared.v -- unit test for the shared FP->INT unit
//
// Checks aq_rvv_fp_fp2int_shared bit-for-bit (result + 5 fflags) against:
//   1) the seven golden aq_rvv_fp_fp2int instances (all format combos),
//   2) the QEMU-generated oracle vectors in fp_fp2int_vectors_sv.h,
//   3) directed specials/ties per FP format, and
//   4) a deterministic xorshift64 pseudo-random sweep.
//======================================================================
module tb_aq_rvv_fp_fp2int_shared;
    reg  [63:0] src;
    reg         is_signed;
    reg  [2:0]  rm;
    reg  [1:0]  src_sel;
    reg  [1:0]  dst_sel;
    reg  [63:0] rng_state;

    wire [63:0] s_result;
    wire [4:0]  s_fflags;

    // ---- seven golden instances ----
    wire [15:0] g_ss16, g_n32_16;
    wire [31:0] g_ss32, g_w16_32, g_n64_32;
    wire [63:0] g_ss64, g_w32_64;
    wire [4:0]  fl_ss16, fl_ss32, fl_ss64;
    wire [4:0]  fl_w16_32, fl_w32_64, fl_n32_16, fl_n64_32;

    aq_rvv_fp_fp2int #(.EXP_W(5), .FRAC_W(10), .INT_W(16)) u_ss16(
        .a_fp(src[15:0]), .is_signed(is_signed), .rm(rm),
        .result(g_ss16), .fflags(fl_ss16));
    aq_rvv_fp_fp2int #(.EXP_W(8), .FRAC_W(23), .INT_W(32)) u_ss32(
        .a_fp(src[31:0]), .is_signed(is_signed), .rm(rm),
        .result(g_ss32), .fflags(fl_ss32));
    aq_rvv_fp_fp2int #(.EXP_W(11), .FRAC_W(52), .INT_W(64)) u_ss64(
        .a_fp(src[63:0]), .is_signed(is_signed), .rm(rm),
        .result(g_ss64), .fflags(fl_ss64));
    aq_rvv_fp_fp2int #(.EXP_W(5), .FRAC_W(10), .INT_W(32)) u_w16_32(
        .a_fp(src[15:0]), .is_signed(is_signed), .rm(rm),
        .result(g_w16_32), .fflags(fl_w16_32));
    aq_rvv_fp_fp2int #(.EXP_W(8), .FRAC_W(23), .INT_W(64)) u_w32_64(
        .a_fp(src[31:0]), .is_signed(is_signed), .rm(rm),
        .result(g_w32_64), .fflags(fl_w32_64));
    aq_rvv_fp_fp2int #(.EXP_W(8), .FRAC_W(23), .INT_W(16)) u_n32_16(
        .a_fp(src[31:0]), .is_signed(is_signed), .rm(rm),
        .result(g_n32_16), .fflags(fl_n32_16));
    aq_rvv_fp_fp2int #(.EXP_W(11), .FRAC_W(52), .INT_W(32)) u_n64_32(
        .a_fp(src[63:0]), .is_signed(is_signed), .rm(rm),
        .result(g_n64_32), .fflags(fl_n64_32));

    // ---- shared DUT ----
    aq_rvv_fp_fp2int_shared u_dut(
        .src(src), .is_signed(is_signed), .rm(rm),
        .src_sel(src_sel), .dst_sel(dst_sel),
        .result(s_result), .fflags(s_fflags));

    integer n_checks, n_errors, cur_idx;

    function [63:0] rnd64;
        input dummy;
        reg [63:0] x;
        begin
            x = rng_state;
            x = x ^ (x << 13);
            x = x ^ (x >> 7);
            x = x ^ (x << 17);
            rng_state = x;
            rnd64 = x;
        end
    endfunction

    task compare;
        input [63:0] got;
        input [4:0]  gf;
        input [63:0] exp;
        input [4:0]  ef;
        input integer combo;
        input integer idx;
        input integer kind; // 0 = oracle, 1 = golden
        begin
            n_checks = n_checks + 1;
            if ((got !== exp) || (gf !== ef)) begin
                n_errors = n_errors + 1;
                if (n_errors <= 40)
                    $display("FAIL fp2int shared combo=%0d idx=%0d kind=%0d src=%016h sg=%b rm=%0d sel=%0d/%0d got=%016h/%02h exp=%016h/%02h",
                        combo, idx, kind, src, is_signed, rm, src_sel, dst_sel,
                        got, gf, exp, ef);
            end
        end
    endtask

    task set_combo;
        input integer combo;
        begin
            case (combo)
            0: begin src_sel = 2'd0; dst_sel = 2'd0; end // ss16:   FP16->16
            1: begin src_sel = 2'd1; dst_sel = 2'd1; end // ss32:   FP32->32
            2: begin src_sel = 2'd2; dst_sel = 2'd2; end // ss64:   FP64->64
            3: begin src_sel = 2'd0; dst_sel = 2'd1; end // w16_32: FP16->32
            4: begin src_sel = 2'd1; dst_sel = 2'd2; end // w32_64: FP32->64
            5: begin src_sel = 2'd1; dst_sel = 2'd0; end // n32_16: FP32->16
            6: begin src_sel = 2'd2; dst_sel = 2'd1; end // n64_32: FP64->32
            default: begin src_sel = 2'd0; dst_sel = 2'd0; end
            endcase
        end
    endtask

    task check_all_golden;
        integer c;
        begin
            for (c = 0; c < 7; c = c + 1) begin
                set_combo(c);
                #1;
                case (c)
                0: compare(s_result, s_fflags, {48'b0, g_ss16},   fl_ss16,   c, cur_idx, 1);
                1: compare(s_result, s_fflags, {32'b0, g_ss32},   fl_ss32,   c, cur_idx, 1);
                2: compare(s_result, s_fflags, g_ss64,            fl_ss64,   c, cur_idx, 1);
                3: compare(s_result, s_fflags, {32'b0, g_w16_32}, fl_w16_32, c, cur_idx, 1);
                4: compare(s_result, s_fflags, g_w32_64,          fl_w32_64, c, cur_idx, 1);
                5: compare(s_result, s_fflags, {48'b0, g_n32_16}, fl_n32_16, c, cur_idx, 1);
                6: compare(s_result, s_fflags, {32'b0, g_n64_32}, fl_n64_32, c, cur_idx, 1);
                endcase
            end
        end
    endtask

    task run_all_modes;
        integer s, r;
        begin
            for (s = 0; s < 2; s = s + 1) begin
                is_signed = s[0];
                for (r = 0; r < 5; r = r + 1) begin
                    rm = r[2:0];
                    check_all_golden;
                end
            end
        end
    endtask

    task t16;
        input [15:0] v;
        begin
            src = rnd64(1'b0);
            src[15:0] = v;
            cur_idx = cur_idx + 1;
            run_all_modes;
        end
    endtask

    task t32;
        input [31:0] v;
        begin
            src = rnd64(1'b0);
            src[31:0] = v;
            cur_idx = cur_idx + 1;
            run_all_modes;
        end
    endtask

    task t64;
        input [63:0] v;
        begin
            src = v;
            cur_idx = cur_idx + 1;
            run_all_modes;
        end
    endtask

    task run_oracle_case;
        input integer combo;
        input integer idx;
        input [63:0] exp;
        input [4:0]  ef;
        begin
            set_combo(combo);
            #1;
            compare(s_result, s_fflags, exp, ef, combo, idx, 0);
            case (combo)
            0: compare(s_result, s_fflags, {48'b0, g_ss16},   fl_ss16,   combo, idx, 1);
            1: compare(s_result, s_fflags, {32'b0, g_ss32},   fl_ss32,   combo, idx, 1);
            2: compare(s_result, s_fflags, g_ss64,            fl_ss64,   combo, idx, 1);
            3: compare(s_result, s_fflags, {32'b0, g_w16_32}, fl_w16_32, combo, idx, 1);
            4: compare(s_result, s_fflags, g_w32_64,          fl_w32_64, combo, idx, 1);
            5: compare(s_result, s_fflags, {48'b0, g_n32_16}, fl_n32_16, combo, idx, 1);
            6: compare(s_result, s_fflags, {32'b0, g_n64_32}, fl_n64_32, combo, idx, 1);
            endcase
        end
    endtask

    integer i;
    initial begin
        n_checks = 0; n_errors = 0; cur_idx = 0;
        rng_state = 64'h9E3779B97F4A7C15;
        src = 64'd0; is_signed = 1'b0; rm = 3'd0;
        src_sel = 2'd0; dst_sel = 2'd0;

        // ============================================================
        // QEMU oracle vectors from fp_fp2int_vectors_sv.h
        // ============================================================
        for (i = 0; i < IF2I0; i = i + 1) begin
            src = rnd64(1'b0); src[15:0] = F2IA0[i*16+:16];
            is_signed = F2IS0[i]; rm = F2IR0[i*3+:3];
            run_oracle_case(0, i, {48'b0, F2IE0[i*16+:16]}, F2IF0[i*5+:5]);
        end
        for (i = 0; i < IF2I1; i = i + 1) begin
            src = rnd64(1'b0); src[31:0] = F2IA1[i*32+:32];
            is_signed = F2IS1[i]; rm = F2IR1[i*3+:3];
            run_oracle_case(1, i, {32'b0, F2IE1[i*32+:32]}, F2IF1[i*5+:5]);
        end
        for (i = 0; i < IF2I2; i = i + 1) begin
            src = F2IA2[i*64+:64];
            is_signed = F2IS2[i]; rm = F2IR2[i*3+:3];
            run_oracle_case(2, i, F2IE2[i*64+:64], F2IF2[i*5+:5]);
        end
        for (i = 0; i < IF2I3; i = i + 1) begin
            src = rnd64(1'b0); src[15:0] = F2IA3[i*16+:16];
            is_signed = F2IS3[i]; rm = F2IR3[i*3+:3];
            run_oracle_case(3, i, {32'b0, F2IE3[i*32+:32]}, F2IF3[i*5+:5]);
        end
        for (i = 0; i < IF2I4; i = i + 1) begin
            src = rnd64(1'b0); src[31:0] = F2IA4[i*32+:32];
            is_signed = F2IS4[i]; rm = F2IR4[i*3+:3];
            run_oracle_case(4, i, F2IE4[i*64+:64], F2IF4[i*5+:5]);
        end
        for (i = 0; i < IF2I5; i = i + 1) begin
            src = rnd64(1'b0); src[31:0] = F2IA5[i*32+:32];
            is_signed = F2IS5[i]; rm = F2IR5[i*3+:3];
            run_oracle_case(5, i, {48'b0, F2IE5[i*16+:16]}, F2IF5[i*5+:5]);
        end
        for (i = 0; i < IF2I6; i = i + 1) begin
            src = F2IA6[i*64+:64];
            is_signed = F2IS6[i]; rm = F2IR6[i*3+:3];
            run_oracle_case(6, i, {32'b0, F2IE6[i*32+:32]}, F2IF6[i*5+:5]);
        end

        // ============================================================
        // Directed specials: FP16
        // ============================================================
        t16(16'h0000); // +0
        t16(16'h8000); // -0
        t16(16'h0001); // min subnormal
        t16(16'h8001);
        t16(16'h03FF); // max subnormal
        t16(16'h83FF);
        t16(16'h0400); // min normal
        t16(16'h8400);
        t16(16'h7BFF); // max normal
        t16(16'hFBFF);
        t16(16'h7C00); // +Inf
        t16(16'hFC00); // -Inf
        t16(16'h7E00); // qNaN
        t16(16'hFE00);
        t16(16'h7C01); // sNaN
        t16(16'h7FFF);
        t16(16'hFFFF);
        // around 2^0 = 1.0
        t16(16'h3BFF); t16(16'h3C00); t16(16'h3C01);
        t16(16'hBBFF); t16(16'hBC00); t16(16'hBC01);
        // around 2^15 = 32768
        t16(16'h77FF); t16(16'h7800); t16(16'h7801);
        t16(16'hF7FF); t16(16'hF800); t16(16'hF801);
        // exact halves and just-below/above (0.5, 1.5, 2.5, 3.5)
        t16(16'h37FF); t16(16'h3800); t16(16'h3801);
        t16(16'hB7FF); t16(16'hB800); t16(16'hB801);
        t16(16'h3DFF); t16(16'h3E00); t16(16'h3E01);
        t16(16'hBDFF); t16(16'hBE00); t16(16'hBE01);
        t16(16'h40FF); t16(16'h4100); t16(16'h4101);
        t16(16'hC0FF); t16(16'hC100); t16(16'hC101);
        t16(16'h42FF); t16(16'h4300); t16(16'h4301);
        t16(16'hC2FF); t16(16'hC300); t16(16'hC301);

        // ============================================================
        // Directed specials: FP32
        // ============================================================
        t32(32'h00000000); // +0
        t32(32'h80000000); // -0
        t32(32'h00000001); // min subnormal
        t32(32'h80000001);
        t32(32'h007FFFFF); // max subnormal
        t32(32'h807FFFFF);
        t32(32'h00800000); // min normal
        t32(32'h80800000);
        t32(32'h7F7FFFFF); // max normal
        t32(32'hFF7FFFFF);
        t32(32'h7F800000); // +Inf
        t32(32'hFF800000); // -Inf
        t32(32'h7FC00000); // qNaN
        t32(32'hFFC00000);
        t32(32'h7F800001); // sNaN
        t32(32'h7FFFFFFF);
        // around 2^0 = 1.0
        t32(32'h3F7FFFFF); t32(32'h3F800000); t32(32'h3F800001);
        t32(32'hBF7FFFFF); t32(32'hBF800000); t32(32'hBF800001);
        // around 2^15 = 32768
        t32(32'h46FFFFFF); t32(32'h47000000); t32(32'h47000001);
        t32(32'hC6FFFFFF); t32(32'hC7000000); t32(32'hC7000001);
        // around 2^31
        t32(32'h4EFFFFFF); t32(32'h4F000000); t32(32'h4F000001);
        t32(32'hCEFFFFFF); t32(32'hCF000000); t32(32'hCF000001);
        // around 2^63
        t32(32'h5EFFFFFF); t32(32'h5F000000); t32(32'h5F000001);
        t32(32'hDEFFFFFF); t32(32'hDF000000); t32(32'hDF000001);
        // exact halves and just-below/above (0.5, 1.5, 2.5, 3.5)
        t32(32'h3EFFFFFF); t32(32'h3F000000); t32(32'h3F000001);
        t32(32'hBEFFFFFF); t32(32'hBF000000); t32(32'hBF000001);
        t32(32'h3FBFFFFF); t32(32'h3FC00000); t32(32'h3FC00001);
        t32(32'hBFBFFFFF); t32(32'hBFC00000); t32(32'hBFC00001);
        t32(32'h401FFFFF); t32(32'h40200000); t32(32'h40200001);
        t32(32'hC01FFFFF); t32(32'hC0200000); t32(32'hC0200001);
        t32(32'h405FFFFF); t32(32'h40600000); t32(32'h40600001);
        t32(32'hC05FFFFF); t32(32'hC0600000); t32(32'hC0600001);

        // ============================================================
        // Directed specials: FP64
        // ============================================================
        t64(64'h0000000000000000); // +0
        t64(64'h8000000000000000); // -0
        t64(64'h0000000000000001); // min subnormal
        t64(64'h8000000000000001);
        t64(64'h000FFFFFFFFFFFFF); // max subnormal
        t64(64'h800FFFFFFFFFFFFF);
        t64(64'h0010000000000000); // min normal
        t64(64'h8010000000000000);
        t64(64'h7FEFFFFFFFFFFFFF); // max normal
        t64(64'hFFEFFFFFFFFFFFFF);
        t64(64'h7FF0000000000000); // +Inf
        t64(64'hFFF0000000000000); // -Inf
        t64(64'h7FF8000000000000); // qNaN
        t64(64'hFFF8000000000000);
        t64(64'h7FF0000000000001); // sNaN
        t64(64'h7FFFFFFFFFFFFFFF);
        // around 2^0 = 1.0
        t64(64'h3FEFFFFFFFFFFFFF); t64(64'h3FF0000000000000); t64(64'h3FF0000000000001);
        t64(64'hBFEFFFFFFFFFFFFF); t64(64'hBFF0000000000000); t64(64'hBFF0000000000001);
        // around 2^15 = 32768
        t64(64'h40DFFFFFFFFFFFFF); t64(64'h40E0000000000000); t64(64'h40E0000000000001);
        t64(64'hC0DFFFFFFFFFFFFF); t64(64'hC0E0000000000000); t64(64'hC0E0000000000001);
        // around 2^31
        t64(64'h41DFFFFFFFFFFFFF); t64(64'h41E0000000000000); t64(64'h41E0000000000001);
        t64(64'hC1DFFFFFFFFFFFFF); t64(64'hC1E0000000000000); t64(64'hC1E0000000000001);
        // around 2^63
        t64(64'h43DFFFFFFFFFFFFF); t64(64'h43E0000000000000); t64(64'h43E0000000000001);
        t64(64'hC3DFFFFFFFFFFFFF); t64(64'hC3E0000000000000); t64(64'hC3E0000000000001);
        // exact halves and just-below/above (0.5, 1.5, 2.5, 3.5)
        t64(64'h3FDFFFFFFFFFFFFF); t64(64'h3FE0000000000000); t64(64'h3FE0000000000001);
        t64(64'hBFDFFFFFFFFFFFFF); t64(64'hBFE0000000000000); t64(64'hBFE0000000000001);
        t64(64'h3FF7FFFFFFFFFFFF); t64(64'h3FF8000000000000); t64(64'h3FF8000000000001);
        t64(64'hBFF7FFFFFFFFFFFF); t64(64'hBFF8000000000000); t64(64'hBFF8000000000001);
        t64(64'h4003FFFFFFFFFFFF); t64(64'h4004000000000000); t64(64'h4004000000000001);
        t64(64'hC003FFFFFFFFFFFF); t64(64'hC004000000000000); t64(64'hC004000000000001);
        t64(64'h400BFFFFFFFFFFFF); t64(64'h400C000000000000); t64(64'h400C000000000001);
        t64(64'hC00BFFFFFFFFFFFF); t64(64'hC00C000000000000); t64(64'hC00C000000000001);

        // ============================================================
        // Deterministic pseudo-random sweep (fixed-seed xorshift64)
        // ============================================================
        for (i = 0; i < 2000; i = i + 1) begin
            src = rnd64(1'b0);
            cur_idx = cur_idx + 1;
            run_all_modes;
        end

        if (n_errors == 0)
            $display("PASS: FP fp2int shared (%0d checks)", n_checks);
        else
            $display("FAIL: FP fp2int shared (%0d errors / %0d checks)", n_errors, n_checks);
        $finish;
    end
endmodule
