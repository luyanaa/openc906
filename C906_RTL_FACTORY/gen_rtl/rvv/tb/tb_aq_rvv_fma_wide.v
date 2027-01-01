`timescale 1ns/1ps
module tb_aq_rvv_fma_wide;
// 2e35: the core registers its adder output internally; checks sample one
// clock after the inputs settle.
reg clk = 0;
always #5 clk = ~clk;
localparam W64 = 162, P64 = 53;
localparam W32 = 75,  P32 = 24;
localparam CW = 8, SHW = 8;

reg  [2*P64-1:0] prod64;
reg  [P64:0]     add64;
reg  [SHW-1:0]   shift64;
reg              left64, use64, ps64, as64;
wire [P64:0]     sig64;
wire             g64, r64, st64, z64;
wire [CW-1:0]    e64;
wire             sgn64, sext64;

reg  [2*P32-1:0] prod32;
reg  [P32:0]     add32;
reg  [SHW-1:0]   shift32;
reg              left32, use32, ps32, as32;
wire [P32:0]     sig32;
wire             g32, r32, st32, z32;
wire [CW-1:0]    e32;
wire             sgn32, sext32;

integer errors, n;
reg [W64-1:0] pe64, ce64, sum64, al64;
reg [W64-1:0] mask64;
reg [W32-1:0] pe32, ce32, sum32, al32;
reg [W32-1:0] mask32;
reg [CW-1:0] lz;
reg exp_z;
reg [CW-1:0] exp_e;
reg [P64:0] exp_sig64;
reg exp_g64, exp_r64, exp_st64, exp_sgn64, exp_sext64;
reg [P32:0] exp_sig32;
reg exp_g32, exp_r32, exp_st32, exp_sgn32, exp_sext32;
reg exp_stk;

aq_rvv_fma_wide #(.W(W64), .P(P64), .CW(CW), .SHW(SHW)) dut64(
    .clk(clk),
    .prod(prod64), .addend(add64), .shift(shift64), .addend_left(left64),
    .use_addend(use64), .prod_sign(ps64), .addend_sign(as64),
    .sig_norm(sig64), .guard(g64), .round_bit(r64), .sticky(st64),
    .zero(z64), .exp_adj(e64), .sign(sgn64), .sticky_ext(sext64));
aq_rvv_fma_wide #(.W(W32), .P(P32), .CW(CW), .SHW(SHW)) dut32(
    .clk(clk),
    .prod(prod32), .addend(add32), .shift(shift32), .addend_left(left32),
    .use_addend(use32), .prod_sign(ps32), .addend_sign(as32),
    .sig_norm(sig32), .guard(g32), .round_bit(r32), .sticky(st32),
    .zero(z32), .exp_adj(e32), .sign(sgn32), .sticky_ext(sext32));

function [CW-1:0] lzc64;
    input [W64-1:0] x; integer j; reg f; begin
        lzc64 = 0; f = 0;
        for (j = W64-1; j >= 0; j = j - 1)
            if (!f) begin if (x[j] === 1'b0) lzc64 = lzc64 + 1; else f = 1; end
    end
endfunction
function [CW-1:0] lzc32;
    input [W32-1:0] x; integer j; reg f; begin
        lzc32 = 0; f = 0;
        for (j = W32-1; j >= 0; j = j - 1)
            if (!f) begin if (x[j] === 1'b0) lzc32 = lzc32 + 1; else f = 1; end
    end
endfunction

task check64;
    input [127:0] nm;
    begin
        pe64 = {{(W64-2*P64){1'b0}}, prod64};
        ce64 = {{(W64-(P64+1)){1'b0}}, add64};
        exp_stk = 0;
        if (!use64) begin
            ce64 = 0;
        end
        else if (left64) begin
            ce64 = ce64 << shift64;
        end
        else if (shift64 == 0) begin
            ce64 = ce64;
        end
        else begin
            mask64 = ({{(W64-1){1'b0}},1'b1} << shift64) - 1;
            exp_stk = |(ce64 & mask64);
            ce64 = ce64 >> shift64;
        end
        if (!use64) begin
            sum64 = pe64; exp_sgn64 = ps64;
        end
        else if (ps64 == as64) begin
            sum64 = pe64 + ce64; exp_sgn64 = ps64;
        end
        else if (pe64 >= ce64) begin
            sum64 = pe64 - ce64; exp_sgn64 = ps64;
        end
        else begin
            sum64 = ce64 - pe64; exp_sgn64 = as64;
        end
        lz = lzc64(sum64);
        al64 = (lz >= W64) ? 0 : (sum64 << lz);
        exp_sig64 = al64[W64-1 -: P64+1];
        exp_g64 = al64[W64-P64-2];
        exp_r64 = al64[W64-P64-3];
        exp_st64 = |al64[W64-P64-4:0] | exp_stk;
        exp_z = (lz == W64) && !exp_stk;
        exp_e = lz;
        exp_sext64 = exp_stk;
        @(posedge clk); #1;
        if (sig64 !== exp_sig64 || g64 !== exp_g64 || r64 !== exp_r64 ||
            st64 !== exp_st64 || z64 !== exp_z || e64 !== exp_e ||
            sgn64 !== exp_sgn64 || sext64 !== exp_sext64) begin
            $display("FAIL64 %0s p=%h a=%h sh=%0d L=%b u=%b ps=%b as=%b got=%h/%b%b%b/%b/%0d/%b/%b exp=%h/%b%b%b/%b/%0d/%b/%b",
                     nm, prod64, add64, shift64, left64, use64, ps64, as64,
                     sig64,g64,r64,st64,z64,e64,sgn64,sext64,
                     exp_sig64,exp_g64,exp_r64,exp_st64,exp_z,exp_e,exp_sgn64,exp_sext64);
            errors = errors + 1;
        end
    end
endtask

task check32;
    input [127:0] nm;
    begin
        pe32 = {{(W32-2*P32){1'b0}}, prod32};
        ce32 = {{(W32-(P32+1)){1'b0}}, add32};
        exp_stk = 0;
        if (!use32) begin
            ce32 = 0;
        end
        else if (left32) begin
            ce32 = ce32 << shift32;
        end
        else if (shift32 == 0) begin
            ce32 = ce32;
        end
        else begin
            mask32 = ({{(W32-1){1'b0}},1'b1} << shift32) - 1;
            exp_stk = |(ce32 & mask32);
            ce32 = ce32 >> shift32;
        end
        if (!use32) begin
            sum32 = pe32; exp_sgn32 = ps32;
        end
        else if (ps32 == as32) begin
            sum32 = pe32 + ce32; exp_sgn32 = ps32;
        end
        else if (pe32 >= ce32) begin
            sum32 = pe32 - ce32; exp_sgn32 = ps32;
        end
        else begin
            sum32 = ce32 - pe32; exp_sgn32 = as32;
        end
        lz = lzc32(sum32);
        al32 = (lz >= W32) ? 0 : (sum32 << lz);
        exp_sig32 = al32[W32-1 -: P32+1];
        exp_g32 = al32[W32-P32-2];
        exp_r32 = al32[W32-P32-3];
        exp_st32 = |al32[W32-P32-4:0] | exp_stk;
        exp_z = (lz == W32) && !exp_stk;
        exp_e = lz;
        exp_sext32 = exp_stk;
        @(posedge clk); #1;
        if (sig32 !== exp_sig32 || g32 !== exp_g32 || r32 !== exp_r32 ||
            st32 !== exp_st32 || z32 !== exp_z || e32 !== exp_e ||
            sgn32 !== exp_sgn32 || sext32 !== exp_sext32) begin
            $display("FAIL32 %0s p=%h a=%h sh=%0d L=%b u=%b ps=%b as=%b got=%h/%b%b%b/%b/%0d/%b/%b exp=%h/%b%b%b/%b/%0d/%b/%b",
                     nm, prod32, add32, shift32, left32, use32, ps32, as32,
                     sig32,g32,r32,st32,z32,e32,sgn32,sext32,
                     exp_sig32,exp_g32,exp_r32,exp_st32,exp_z,exp_e,exp_sgn32,exp_sext32);
            errors = errors + 1;
        end
    end
endtask

initial begin
    errors = 0; prod64 = 0; add64 = 0; shift64 = 0; left64 = 0; use64 = 0; ps64 = 0; as64 = 0;
    prod32 = 0; add32 = 0; shift32 = 0; left32 = 0; use32 = 0; ps32 = 0; as32 = 0;

    // product only / same-sign add / cancellation / right-shift sticky
    use64 = 0; ps64 = 1; prod64 = 106'h0FFFFFFFFFFFFFFFFFFFFFFFFF;
    check64("mul only");
    use64 = 1; ps64 = 0; as64 = 0; left64 = 0; shift64 = 0;
    prod64 = 106'h000000000000000000000001; add64 = 54'h1; check64("same add");
    ps64 = 0; as64 = 1; prod64 = 106'h000000000000000000001000; add64 = 54'h100;
    shift64 = 4; left64 = 1; check64("cancel left");
    ps64 = 0; as64 = 1; prod64 = 106'h000000000000000000001000; add64 = 54'h1;
    shift64 = 12; left64 = 0; check64("cancel right sticky");

    // FP32 directed
    use32 = 0; ps32 = 1; prod32 = 48'hFFFFFFFFFFFF; check32("mul only 32");
    use32 = 1; ps32 = 0; as32 = 0; left32 = 0; shift32 = 0;
    prod32 = 48'h1; add32 = 25'h1; check32("same add 32");
    ps32 = 0; as32 = 1; prod32 = 48'h1000; add32 = 25'h100;
    shift32 = 4; left32 = 1; check32("cancel 32");

    // random
    for (n = 0; n < 100; n = n + 1) begin
        prod64 = {$random, $random, $random, $random};
        add64 = {$random, $random};
        add64[P64] = 1;
        shift64 = $random % 81;
        left64 = n[0]; use64 = n[1];
        ps64 = $random; as64 = $random;
        check64("random64");
    end
    for (n = 0; n < 100; n = n + 1) begin
        prod32 = {$random, $random};
        add32 = {$random};
        add32[P32] = 1;
        shift32 = $random % 41;
        left32 = n[0]; use32 = n[1];
        ps32 = $random; as32 = $random;
        check32("random32");
    end

    if (errors == 0) $display("PASS: aq_rvv_fma_wide (P2v-3b-2)");
    else $display("FAIL: %0d checks failed", errors);
    $finish;
end
endmodule
