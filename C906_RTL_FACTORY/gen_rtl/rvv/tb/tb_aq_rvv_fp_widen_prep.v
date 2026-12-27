`timescale 1ns/1ps
//======================================================================
// tb_aq_rvv_fp_widen_prep.v -- unit test for narrow->wide FP prepare
//
// Instances:
//   fp16 -> fp32 (EXP_W=5, FRAC_W=10, WEXP_W=8, WFRAC_W=23)
//   fp32 -> fp64 (EXP_W=8, FRAC_W=23, WEXP_W=11, WFRAC_W=52)
//
// Oracle: independent real-arithmetic reference.  Every narrow finite
// value is exactly representable as an IEEE double, so the reference
// evaluates the value with real arithmetic and converts through
// $realtobits (double) without reusing the RTL LZC/shift logic; the
// wide-format encoding is then taken from the double bit pattern.
// sig / exp_adj are checked against the wide oracle bit pattern.
//======================================================================
module tb_aq_rvv_fp_widen_prep;
    reg  [15:0] a16;
    wire [31:0] w16;
    wire [10:0] s16;
    wire signed [5:0] e16;
    wire sg16, z16, sub16, inf16, nan16, snan16;

    reg  [31:0] a32n;
    wire [63:0] w32;
    wire [23:0] s32;
    wire signed [8:0] e32;
    wire sg32, z32, sub32, inf32, nan32, snan32;

    integer errors;
    integer checks;
    integer i, j;
    integer fp16_sub_checks;
    reg [63:0] lfsr;
    reg [31:0] rv;

    aq_rvv_fp_widen_prep #(.EXP_W(5), .FRAC_W(10),
                          .WEXP_W(8), .WFRAC_W(23)) u16 (
        .a_narrow(a16), .a_wide(w16), .sig(s16), .exp_adj(e16), .sign(sg16),
        .is_zero(z16), .is_sub(sub16), .is_inf(inf16),
        .is_nan(nan16), .is_snan(snan16));

    aq_rvv_fp_widen_prep #(.EXP_W(8), .FRAC_W(23),
                          .WEXP_W(11), .WFRAC_W(52)) u32 (
        .a_narrow(a32n), .a_wide(w32), .sig(s32), .exp_adj(e32), .sign(sg32),
        .is_zero(z32), .is_sub(sub32), .is_inf(inf32),
        .is_nan(nan32), .is_snan(snan32));

    //--------------------------------------------------------------
    // Independent reference: narrow bits -> exact wide bits via real
    //--------------------------------------------------------------
    function [31:0] ref16;
        input [15:0] x;
        reg sg;
        reg [4:0] e;
        reg [9:0] f;
        real v;
        reg [63:0] db;
        reg [10:0] e64;
        reg [7:0] e32;
        begin
            sg = x[15]; e = x[14:10]; f = x[9:0];
            if (e == 5'h1f) begin
                if (f == 10'd0) ref16 = {sg, 8'hff, 23'b0};
                else            ref16 = 32'h7fc00000;
            end else if (e == 5'd0 && f == 10'd0) begin
                ref16 = {sg, 31'b0};
            end else begin
                if (e == 5'd0) v = f * (2.0 ** -24.0);
                else           v = (1024.0 + f) * (2.0 ** (e - 25.0));
                if (sg) v = -v;
                db  = $realtobits(v);
                e64 = db[62:52];
                e32 = e64 - 11'd896;
                ref16 = {db[63], e32, db[51:29]};
            end
        end
    endfunction

    function [63:0] ref32;
        input [31:0] x;
        reg sg;
        reg [7:0] e;
        reg [22:0] f;
        real v;
        begin
            sg = x[31]; e = x[30:23]; f = x[22:0];
            if (e == 8'hff) begin
                if (f == 23'd0) ref32 = {sg, 11'h7ff, 52'b0};
                else            ref32 = 64'h7ff8000000000000;
            end else if (e == 8'd0 && f == 23'd0) begin
                ref32 = {sg, 63'b0};
            end else begin
                if (e == 8'd0) v = f * (2.0 ** -149.0);
                else           v = (8388608.0 + f) * (2.0 ** (e - 150.0));
                if (sg) v = -v;
                ref32 = $realtobits(v);
            end
        end
    endfunction

    //--------------------------------------------------------------
    // Check tasks
    //--------------------------------------------------------------
    task chk16;
        input [15:0] x;
        reg [31:0] ew;
        reg [10:0] esig;
        integer eadj;
        reg ez, esub, einf, enan, esnan;
        begin
            a16 = x;
            #1;
            checks = checks + 1;
            ew = ref16(x);
            if (w16 !== ew) begin
                $display("FAIL16 wide x=%04h got=%08h exp=%08h",
                         x, w16, ew);
                errors = errors + 1;
            end
            // expected sig/exp_adj derived from the wide oracle pattern
            if (ew[30:23] == 8'hff) begin
                esig = 11'd0;
                eadj = 31;
            end else if (ew[30:23] == 8'h00) begin
                esig = 11'd0;
                eadj = 0;
            end else begin
                esig = {1'b1, ew[22:13]};
                eadj = ew[30:23] - 112;
            end
            if (s16 !== esig || e16 !== eadj[5:0]) begin
                $display("FAIL16 sig/exp x=%04h sig=%03h/%03h eadj=%0d/%0d",
                         x, s16, esig, e16, eadj);
                errors = errors + 1;
            end
            ez    = (x[14:10] == 5'd0) && (x[9:0] == 10'd0);
            esub  = (x[14:10] == 5'd0) && (x[9:0] != 10'd0);
            einf  = (x[14:10] == 5'h1f) && (x[9:0] == 10'd0);
            enan  = (x[14:10] == 5'h1f) && (x[9:0] != 10'd0);
            esnan = enan && !x[9];
            if (sg16 !== x[15] || z16 !== ez || sub16 !== esub ||
                inf16 !== einf || nan16 !== enan || snan16 !== esnan) begin
                $display("FAIL16 flags x=%04h got s/z/sub/i/n/sn=%b%b%b%b%b%b exp s/z/sub/i/n/sn=%b%b%b%b%b%b",
                         x, sg16, z16, sub16, inf16, nan16, snan16,
                         x[15], ez, esub, einf, enan, esnan);
                errors = errors + 1;
            end
            if (esub) fp16_sub_checks = fp16_sub_checks + 1;
        end
    endtask

    task chk32;
        input [31:0] x;
        reg [63:0] ew;
        reg [23:0] esig;
        integer eadj;
        reg ez, esub, einf, enan, esnan;
        begin
            a32n = x;
            #1;
            checks = checks + 1;
            ew = ref32(x);
            if (w32 !== ew) begin
                $display("FAIL32 wide x=%08h got=%016h exp=%016h",
                         x, w32, ew);
                errors = errors + 1;
            end
            if (ew[62:52] == 11'h7ff) begin
                esig = 24'd0;
                eadj = 255;
            end else if (ew[62:52] == 11'd0) begin
                esig = 24'd0;
                eadj = 0;
            end else begin
                esig = {1'b1, ew[51:29]};
                eadj = ew[62:52] - 896;
            end
            if (s32 !== esig || e32 !== eadj[8:0]) begin
                $display("FAIL32 sig/exp x=%08h sig=%06h/%06h eadj=%0d/%0d",
                         x, s32, esig, e32, eadj);
                errors = errors + 1;
            end
            ez    = (x[30:23] == 8'd0) && (x[22:0] == 23'd0);
            esub  = (x[30:23] == 8'd0) && (x[22:0] != 23'd0);
            einf  = (x[30:23] == 8'hff) && (x[22:0] == 23'd0);
            enan  = (x[30:23] == 8'hff) && (x[22:0] != 23'd0);
            esnan = enan && !x[22];
            if (sg32 !== x[31] || z32 !== ez || sub32 !== esub ||
                inf32 !== einf || nan32 !== enan || snan32 !== esnan) begin
                $display("FAIL32 flags x=%08h got s/z/sub/i/n/sn=%b%b%b%b%b%b exp s/z/sub/i/n/sn=%b%b%b%b%b%b",
                         x, sg32, z32, sub32, inf32, nan32, snan32,
                         x[31], ez, esub, einf, enan, esnan);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        errors = 0;
        checks = 0;
        fp16_sub_checks = 0;
        a16 = 0;
        a32n = 0;

        //----------------------------------------------------------
        // fp16 -> fp32: EXHAUSTIVE over all 65536 encodings.
        // Covers all 1024 subnormal fractions x 2 signs, all 30
        // normal exponents x 1024 fractions x 2 signs, +/-0, +/-inf,
        // all NaN payloads/signs (qNaN and sNaN).
        //----------------------------------------------------------
        for (i = 0; i < 65536; i = i + 1)
            chk16(i[15:0]);

        //----------------------------------------------------------
        // fp32 -> fp64
        //----------------------------------------------------------
        // zero signs
        chk32(32'h00000000);
        chk32(32'h80000000);
        // inf signs
        chk32(32'h7f800000);
        chk32(32'hff800000);
        // NaN: canonical qNaN, sNaN, payloads, signs
        chk32(32'h7fc00000);
        chk32(32'hffc00000);
        chk32(32'h7f800001);
        chk32(32'hff800001);
        chk32(32'h7fffffff);
        chk32(32'hffffffff);
        chk32(32'h7fa00000);
        // fp32 subnormals: min, max, single-bit significands, signs
        chk32(32'h00000001);
        chk32(32'h80000001);
        chk32(32'h007fffff);
        chk32(32'h807fffff);
        chk32(32'h00000003);
        chk32(32'h00000005);
        for (j = 0; j < 23; j = j + 1) begin
            chk32(32'h1 << j);
            chk32(32'h80000000 | (32'h1 << j));
        end
        // normals across full exponent range, boundary fractions, signs
        for (j = 1; j < 255; j = j + 1) begin
            chk32({1'b0, j[7:0], 23'h000000});
            chk32({1'b0, j[7:0], 23'h400000});
            chk32({1'b0, j[7:0], 23'h7fffff});
            chk32({1'b1, j[7:0], 23'h000000});
            chk32({1'b1, j[7:0], 23'h400000});
            chk32({1'b1, j[7:0], 23'h7fffff});
        end
        // boundary normals around min normal / max normal
        chk32(32'h00800000);
        chk32(32'h007fffff);
        chk32(32'h80800000);
        chk32(32'h7f7fffff);
        chk32(32'hff7fffff);

        // pseudo-random fp32 sweep (subnormals, normals, specials)
        lfsr = 64'h9e3779b97f4a7c15;
        for (j = 0; j < 20000; j = j + 1) begin
            lfsr = lfsr ^ (lfsr << 13);
            lfsr = lfsr ^ (lfsr >> 7);
            lfsr = lfsr ^ (lfsr << 17);
            rv = lfsr[31:0];
            // bias some vectors into the subnormal/small-exponent range
            if (j % 4 == 0) rv = {rv[31], 8'h00, rv[22:0]};
            chk32(rv);
        end

        if (errors == 0) begin
            $display("PASS: aq_rvv_fp_widen_prep checks=%0d fp16_subnormal_checks=%0d",
                     checks, fp16_sub_checks);
        end else begin
            $display("FAIL: %0d / %0d checks failed", errors, checks);
        end
        $finish;
    end
endmodule
