`timescale 1ns/1ps
`include "fp_int2fp_vectors_sv.h"
module tb_aq_rvv_fp_int2fp_shared;

integer errors, checks, vecs;
integer i, k, swi, sw, pi, p, ni, pli, si, mi;
integer last_pair;
reg [63:0] last_v;
reg        last_sg;
reg [2:0]  last_rm;
reg [63:0] rng, v, base, mask, topP;
reg        sg;
reg [2:0]  mode;

// shared module inputs
reg  [63:0] src;
reg         is_signed;
reg  [2:0]  rm;
reg  [1:0]  src_sel;
reg  [1:0]  dst_sel;
wire [63:0] sh_res;
wire [4:0]  sh_fl;

aq_rvv_fp_int2fp_shared u_dut(
    .src(src), .is_signed(is_signed), .rm(rm),
    .src_sel(src_sel), .dst_sel(dst_sel),
    .result(sh_res), .fflags(sh_fl));

// seven golden per-format instances (order matches the oracle header:
// 0 ss16, 1 ss32, 2 ss64, 3 w16_32, 4 w32_64, 5 n32_16, 6 n64_32)
wire [15:0] o_ss16;   wire [4:0] o_ss16_fl;
wire [31:0] o_ss32;   wire [4:0] o_ss32_fl;
wire [63:0] o_ss64;   wire [4:0] o_ss64_fl;
wire [31:0] o_w16_32; wire [4:0] o_w16_32_fl;
wire [63:0] o_w32_64; wire [4:0] o_w32_64_fl;
wire [15:0] o_n32_16; wire [4:0] o_n32_16_fl;
wire [31:0] o_n64_32; wire [4:0] o_n64_32_fl;

aq_rvv_fp_int2fp #(.SW(16), .EXP_W(5),  .FRAC_W(10)) u_ss16(
    .x(src[15:0]), .is_signed(is_signed), .rm(rm),
    .result(o_ss16), .fflags(o_ss16_fl));
aq_rvv_fp_int2fp #(.SW(32), .EXP_W(8),  .FRAC_W(23)) u_ss32(
    .x(src[31:0]), .is_signed(is_signed), .rm(rm),
    .result(o_ss32), .fflags(o_ss32_fl));
aq_rvv_fp_int2fp #(.SW(64), .EXP_W(11), .FRAC_W(52)) u_ss64(
    .x(src[63:0]), .is_signed(is_signed), .rm(rm),
    .result(o_ss64), .fflags(o_ss64_fl));
aq_rvv_fp_int2fp #(.SW(16), .EXP_W(8),  .FRAC_W(23)) u_w16_32(
    .x(src[15:0]), .is_signed(is_signed), .rm(rm),
    .result(o_w16_32), .fflags(o_w16_32_fl));
aq_rvv_fp_int2fp #(.SW(32), .EXP_W(11), .FRAC_W(52)) u_w32_64(
    .x(src[31:0]), .is_signed(is_signed), .rm(rm),
    .result(o_w32_64), .fflags(o_w32_64_fl));
aq_rvv_fp_int2fp #(.SW(32), .EXP_W(5),  .FRAC_W(10)) u_n32_16(
    .x(src[31:0]), .is_signed(is_signed), .rm(rm),
    .result(o_n32_16), .fflags(o_n32_16_fl));
aq_rvv_fp_int2fp #(.SW(64), .EXP_W(8),  .FRAC_W(23)) u_n64_32(
    .x(src[63:0]), .is_signed(is_signed), .rm(rm),
    .result(o_n64_32), .fflags(o_n64_32_fl));

// compare the shared result against the matching golden instance.
// pair -> (src_sel,dst_sel):
//   0 ss16=(0,0)   1 ss32=(1,1)   2 ss64=(2,2)
//   3 w16_32=(0,1) 4 w32_64=(1,2) 5 n32_16=(1,0) 6 n64_32=(2,1)
task check_pair;
    input integer pair;
    input [63:0]  val;
    input         sgn;
    input [2:0]   rmode;
    reg [63:0] exp_r;
    reg [4:0]  exp_f;
    begin
        src = val; is_signed = sgn; rm = rmode;
        case (pair)
        0: begin src_sel = 2'd0; dst_sel = 2'd0; end
        1: begin src_sel = 2'd1; dst_sel = 2'd1; end
        2: begin src_sel = 2'd2; dst_sel = 2'd2; end
        3: begin src_sel = 2'd0; dst_sel = 2'd1; end
        4: begin src_sel = 2'd1; dst_sel = 2'd2; end
        5: begin src_sel = 2'd1; dst_sel = 2'd0; end
        6: begin src_sel = 2'd2; dst_sel = 2'd1; end
        default: begin src_sel = 2'd0; dst_sel = 2'd0; end
        endcase
        #1;
        case (pair)
        0: begin exp_r = {48'd0, o_ss16};   exp_f = o_ss16_fl;   end
        1: begin exp_r = {32'd0, o_ss32};   exp_f = o_ss32_fl;   end
        2: begin exp_r = o_ss64;            exp_f = o_ss64_fl;   end
        3: begin exp_r = {32'd0, o_w16_32}; exp_f = o_w16_32_fl; end
        4: begin exp_r = o_w32_64;          exp_f = o_w32_64_fl; end
        5: begin exp_r = {48'd0, o_n32_16}; exp_f = o_n32_16_fl; end
        6: begin exp_r = {32'd0, o_n64_32}; exp_f = o_n64_32_fl; end
        default: begin exp_r = 64'd0;       exp_f = 5'd0;        end
        endcase
        checks = checks + 1;
        if (sh_res !== exp_r || sh_fl !== exp_f) begin
            errors = errors + 1;
            last_pair = pair; last_v = val; last_sg = sgn; last_rm = rmode;
            if (errors <= 20)
                $display("MISMATCH pair=%0d src=%h signed=%b rm=%0d got=%h/%b exp=%h/%b",
                         pair, val, sgn, rmode, sh_res, sh_fl, exp_r, exp_f);
        end
    end
endtask

// compare the shared result against the oracle expectation (and golden)
task check_oracle;
    input integer pair;
    input [63:0]  val;
    input         sgn;
    input [2:0]   rmode;
    input [63:0]  exp_r;
    input [4:0]   exp_f;
    input integer idx;
    begin
        check_pair(pair, val, sgn, rmode);
        checks = checks + 1;
        if (sh_res !== exp_r || sh_fl !== exp_f) begin
            errors = errors + 1;
            last_pair = pair; last_v = val; last_sg = sgn; last_rm = rmode;
            if (errors <= 20)
                $display("MISMATCH oracle idx=%0d pair=%0d src=%h signed=%b rm=%0d got=%h/%b exp=%h/%b",
                         idx, pair, val, sgn, rmode, sh_res, sh_fl, exp_r, exp_f);
        end
    end
endtask

task check_all_pairs;
    input [63:0] val;
    input        sgn;
    input [2:0]  rmode;
    begin
        check_pair(0, val, sgn, rmode);
        check_pair(1, val, sgn, rmode);
        check_pair(2, val, sgn, rmode);
        check_pair(3, val, sgn, rmode);
        check_pair(4, val, sgn, rmode);
        check_pair(5, val, sgn, rmode);
        check_pair(6, val, sgn, rmode);
    end
endtask

// check only the engine pairs that use source width sw
task check_width_pairs;
    input integer w;
    input [63:0]  val;
    input         sgn;
    input [2:0]   rmode;
    begin
        if (w == 16) begin
            check_pair(0, val, sgn, rmode);   // SW16 -> FP16
            check_pair(3, val, sgn, rmode);   // SW16 -> FP32
        end else if (w == 32) begin
            check_pair(1, val, sgn, rmode);   // SW32 -> FP32
            check_pair(4, val, sgn, rmode);   // SW32 -> FP64
            check_pair(5, val, sgn, rmode);   // SW32 -> FP16
        end else begin
            check_pair(2, val, sgn, rmode);   // SW64 -> FP64
            check_pair(6, val, sgn, rmode);   // SW64 -> FP32
        end
    end
endtask

initial begin
    errors = 0; checks = 0; vecs = 0;
    last_pair = 0; last_v = 64'd0; last_sg = 1'b0; last_rm = 3'd0;
    src = 64'd0; is_signed = 1'b0; rm = 3'd0; src_sel = 2'd0; dst_sel = 2'd0;

    //--------------------------------------------------------------------
    // Oracle vectors from fp_int2fp_vectors_sv.h (all seven formats)
    //--------------------------------------------------------------------
    for (i = 0; i < NI2F0; i = i + 1) begin
        check_oracle(0, {48'd0, I2FA0[i*16+:16]}, I2FS0[i], I2FR0[i*3+:3],
                     {48'd0, I2FE0[i*16+:16]}, I2FF0[i*5+:5], i);
        vecs = vecs + 1;
    end
    for (i = 0; i < NI2F1; i = i + 1) begin
        check_oracle(1, {32'd0, I2FA1[i*32+:32]}, I2FS1[i], I2FR1[i*3+:3],
                     {32'd0, I2FE1[i*32+:32]}, I2FF1[i*5+:5], i);
        vecs = vecs + 1;
    end
    for (i = 0; i < NI2F2; i = i + 1) begin
        check_oracle(2, I2FA2[i*64+:64], I2FS2[i], I2FR2[i*3+:3],
                     I2FE2[i*64+:64], I2FF2[i*5+:5], i);
        vecs = vecs + 1;
    end
    for (i = 0; i < NI2F3; i = i + 1) begin
        check_oracle(3, {48'd0, I2FA3[i*16+:16]}, I2FS3[i], I2FR3[i*3+:3],
                     {32'd0, I2FE3[i*32+:32]}, I2FF3[i*5+:5], i);
        vecs = vecs + 1;
    end
    for (i = 0; i < NI2F4; i = i + 1) begin
        check_oracle(4, {32'd0, I2FA4[i*32+:32]}, I2FS4[i], I2FR4[i*3+:3],
                     I2FE4[i*64+:64], I2FF4[i*5+:5], i);
        vecs = vecs + 1;
    end
    for (i = 0; i < NI2F5; i = i + 1) begin
        check_oracle(5, {32'd0, I2FA5[i*32+:32]}, I2FS5[i], I2FR5[i*3+:3],
                     {48'd0, I2FE5[i*16+:16]}, I2FF5[i*5+:5], i);
        vecs = vecs + 1;
    end
    for (i = 0; i < NI2F6; i = i + 1) begin
        check_oracle(6, I2FA6[i*64+:64], I2FS6[i], I2FR6[i*3+:3],
                     {32'd0, I2FE6[i*32+:32]}, I2FF6[i*5+:5], i);
        vecs = vecs + 1;
    end

    //--------------------------------------------------------------------
    // Directed specials per source width: 0, 1, 2
    //--------------------------------------------------------------------
    for (swi = 0; swi < 3; swi = swi + 1) begin
        sw = (swi == 0) ? 16 : (swi == 1) ? 32 : 64;
        for (si = 0; si < 2; si = si + 1)
            for (mi = 0; mi < 5; mi = mi + 1) begin
                check_width_pairs(sw, 64'd0, si[0], mi[2:0]);
                check_width_pairs(sw, 64'd1, si[0], mi[2:0]);
                check_width_pairs(sw, 64'd2, si[0], mi[2:0]);
            end
    end

    // 2^k-1, 2^k, 2^k+1 for every k in 0..SW-1
    for (swi = 0; swi < 3; swi = swi + 1) begin
        sw = (swi == 0) ? 16 : (swi == 1) ? 32 : 64;
        for (k = 0; k < sw; k = k + 1) begin
            base = 64'd1 << k;
            for (si = 0; si < 2; si = si + 1)
                for (mi = 0; mi < 5; mi = mi + 1) begin
                    check_width_pairs(sw, base - 64'd1, si[0], mi[2:0]);
                    check_width_pairs(sw, base,        si[0], mi[2:0]);
                    check_width_pairs(sw, base + 64'd1, si[0], mi[2:0]);
                end
        end
    end

    // Most negative signed value, max signed, unsigned all-ones per width
    for (swi = 0; swi < 3; swi = swi + 1) begin
        sw = (swi == 0) ? 16 : (swi == 1) ? 32 : 64;
        if (sw == 16) begin
            mask = 64'h0000_0000_0000_FFFF;
            v    = 64'h0000_0000_0000_8000;
        end else if (sw == 32) begin
            mask = 64'h0000_0000_FFFF_FFFF;
            v    = 64'h0000_0000_8000_0000;
        end else begin
            mask = 64'hFFFF_FFFF_FFFF_FFFF;
            v    = 64'h8000_0000_0000_0000;
        end
        for (si = 0; si < 2; si = si + 1)
            for (mi = 0; mi < 5; mi = mi + 1) begin
                check_width_pairs(sw, v,                 si[0], mi[2:0]);
                check_width_pairs(sw, (~v) & mask,       si[0], mi[2:0]);
                check_width_pairs(sw, mask,              si[0], mi[2:0]);
            end
    end

    // explicit INT64_MIN / INT64_MAX / unsigned all-ones across all pairs
    for (si = 0; si < 2; si = si + 1)
        for (mi = 0; mi < 5; mi = mi + 1) begin
            check_all_pairs(64'h8000_0000_0000_0000, si[0], mi[2:0]);
            check_all_pairs(64'h7FFF_FFFF_FFFF_FFFF, si[0], mi[2:0]);
            check_all_pairs(64'hFFFF_FFFF_FFFF_FFFF, si[0], mi[2:0]);
        end

    //--------------------------------------------------------------------
    // Exact ties for each destination precision P (11, 24, 53) and
    // rounding modes 0..4, with odd/even kept significand LSB
    //--------------------------------------------------------------------
    for (swi = 0; swi < 3; swi = swi + 1) begin
        sw = (swi == 0) ? 16 : (swi == 1) ? 32 : 64;
        for (pi = 0; pi < 3; pi = pi + 1) begin
            p = (pi == 0) ? 11 : (pi == 1) ? 24 : 53;
            if (p < sw) begin
                for (ni = 0; ni < 3; ni = ni + 1) begin
                    if (ni == 0)      k = p;
                    else if (ni == 1) k = (p + sw - 1) / 2;
                    else              k = sw - 1;
                    for (pli = 0; pli < 2; pli = pli + 1) begin
                        topP = (64'd1 << (p - 1)) | (pli ? 64'd1 : 64'd0);
                        v    = (topP << (k - p + 1)) | (64'd1 << (k - p));
                        for (si = 0; si < 2; si = si + 1)
                            for (mi = 0; mi < 5; mi = mi + 1)
                                check_width_pairs(sw, v, si[0], mi[2:0]);
                    end
                end
            end
        end
    end

    //--------------------------------------------------------------------
    // Deterministic pseudo-random sweep (fixed-seed xorshift64)
    //--------------------------------------------------------------------
    rng = 64'h1234_5678_9ABC_DEF1;
    for (i = 0; i < 1024; i = i + 1) begin
        rng = rng ^ (rng << 13);
        rng = rng ^ (rng >> 7);
        rng = rng ^ (rng << 17);
        if (i % 5 == 0)      v = {48'd0, rng[15:0]};
        else if (i % 5 == 1) v = {32'd0, rng[31:0]};
        else                 v = rng;
        sg   = rng[3];
        mode = rng[6:4] % 5;
        check_all_pairs(v, sg, mode);
        vecs = vecs + 1;
    end

    if (errors == 0)
        $display("PASS: FP int2fp shared (%0d checks)", checks);
    else
        $display("FAIL: FP int2fp shared (%0d errors / %0d checks) last pair=%0d src=%h signed=%b rm=%0d",
                 errors, checks, last_pair, last_v, last_sg, last_rm);
    $finish;
end
endmodule
