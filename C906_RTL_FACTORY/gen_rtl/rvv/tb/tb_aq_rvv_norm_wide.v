`timescale 1ns/1ps
module tb_aq_rvv_norm_wide;
localparam W64 = 162, P64 = 53;
localparam W32 = 72,  P32 = 24;
localparam CW = 8, SHW = 8;

reg [W64-1:0] s64;
reg [W32-1:0] s32;
reg m64, m32;
wire [P64:0] n64;
wire g64, r64, st64, z64;
wire [CW-1:0] e64;
wire [P32:0] n32;
wire g32, r32, st32, z32;
wire [CW-1:0] e32;

integer errors, n, mode_i;
reg [CW-1:0] lz;
reg [W64-1:0] a64, e64a;
reg [W32-1:0] a32, e32a;
reg exp_z;
reg [CW-1:0] exp_e;
reg [P64:0] exp_n64;
reg exp_g64, exp_r64, exp_s64;
reg [P32:0] exp_n32;
reg exp_g32, exp_r32, exp_s32;

aq_rvv_norm_wide #(.W(W64), .P(P64), .CW(CW), .SHW(SHW)) dut64(
    .sig(s64), .mode(m64), .sig_norm(n64), .guard(g64), .round_bit(r64),
    .sticky(st64), .zero(z64), .exp_adj(e64));
aq_rvv_norm_wide #(.W(W32), .P(P32), .CW(CW), .SHW(SHW)) dut32(
    .sig(s32), .mode(m32), .sig_norm(n32), .guard(g32), .round_bit(r32),
    .sticky(st32), .zero(z32), .exp_adj(e32));

function [CW-1:0] lzc64;
    input [W64-1:0] x; input m; integer j; reg f;
    begin
        lzc64 = 0; f = 0;
        for (j = W64-1; j >= 0; j = j - 1)
            if (!f) begin if (x[j] === m) lzc64 = lzc64 + 1; else f = 1; end
    end
endfunction
function [CW-1:0] lzc32;
    input [W32-1:0] x; input m; integer j; reg f;
    begin
        lzc32 = 0; f = 0;
        for (j = W32-1; j >= 0; j = j - 1)
            if (!f) begin if (x[j] === m) lzc32 = lzc32 + 1; else f = 1; end
    end
endfunction

task check64;
    input [127:0] nm;
    begin
        lz = lzc64(s64, m64);
        a64 = (lz >= W64) ? {W64{1'b0}} : (s64 << lz);
        exp_n64 = a64[W64-1 -: P64+1];
        exp_g64 = a64[W64-P64-2];
        exp_r64 = a64[W64-P64-3];
        exp_s64 = |a64[W64-P64-4:0];
        exp_z = (lz == W64);
        exp_e = lz;
        #1;
        if (n64 !== exp_n64 || g64 !== exp_g64 || r64 !== exp_r64 ||
            st64 !== exp_s64 || z64 !== exp_z || e64 !== exp_e) begin
            $display("FAIL64 %0s s=%h m=%b n=%h/%h g=%b/%b r=%b/%b st=%b/%b z=%b/%b e=%0d/%0d",
                     nm, s64, m64, n64, exp_n64, g64, exp_g64, r64, exp_r64,
                     st64, exp_s64, z64, exp_z, e64, exp_e);
            errors = errors + 1;
        end
    end
endtask

task check32;
    input [127:0] nm;
    begin
        lz = lzc32(s32, m32);
        a32 = (lz >= W32) ? {W32{1'b0}} : (s32 << lz);
        exp_n32 = a32[W32-1 -: P32+1];
        exp_g32 = a32[W32-P32-2];
        exp_r32 = a32[W32-P32-3];
        exp_s32 = |a32[W32-P32-4:0];
        exp_z = (lz == W32);
        exp_e = lz;
        #1;
        if (n32 !== exp_n32 || g32 !== exp_g32 || r32 !== exp_r32 ||
            st32 !== exp_s32 || z32 !== exp_z || e32 !== exp_e) begin
            $display("FAIL32 %0s s=%h m=%b n=%h/%h g=%b/%b r=%b/%b st=%b/%b z=%b/%b e=%0d/%0d",
                     nm, s32, m32, n32, exp_n32, g32, exp_g32, r32, exp_r32,
                     st32, exp_s32, z32, exp_z, e32, exp_e);
            errors = errors + 1;
        end
    end
endtask

initial begin
    errors = 0; s64 = 0; s32 = 0; m64 = 0; m32 = 0;
    // all zero / all one
    s64 = 0; m64 = 0; check64("zero");
    s64 = {W64{1'b1}}; m64 = 1; check64("ones");
    s64 = 0; s64[W64-1] = 1; m64 = 0; check64("top");
    s64 = 0; s64[0] = 1; m64 = 0; check64("lsb");
    s32 = 0; m32 = 0; check32("zero32");
    s32 = {W32{1'b1}}; m32 = 1; check32("ones32");
    s32 = 0; s32[W32-1] = 1; m32 = 0; check32("top32");

    for (n = 0; n < 100; n = n + 1) begin
        s64 = {$random, $random, $random, $random, $random, $random};
        m64 = n[0];
        check64("random64");
        s32 = {$random, $random, $random};
        m32 = n[0];
        check32("random32");
    end
    if (errors == 0) $display("PASS: aq_rvv_norm_wide (P2v-3b)");
    else $display("FAIL: %0d checks failed", errors);
    $finish;
end
endmodule
