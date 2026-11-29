`timescale 1ns/1ps
module tb_aq_rvv_fp_unpack;
reg [31:0] fp32;
reg [63:0] fp64;
wire s32, s64;
wire [7:0] e32; wire [10:0] e64;
wire [22:0] f32; wire [51:0] f64;
wire [23:0] m32; wire [52:0] m64;
wire [2:0] c32, c64;
wire z32,sub32,nrm32,inf32,nan32;
wire z64,sub64,nrm64,inf64,nan64;
integer errors, n;
reg [2:0] ec;
reg [23:0] em32;
reg [52:0] em64;

aq_rvv_fp_unpack #(.EXP_W(8), .FRAC_W(23)) u32(
    .fp(fp32), .sign(s32), .exp(e32), .frac(f32), .sig(m32), .cls(c32),
    .is_zero(z32), .is_sub(sub32), .is_norm(nrm32), .is_inf(inf32), .is_nan(nan32));
aq_rvv_fp_unpack #(.EXP_W(11), .FRAC_W(52)) u64(
    .fp(fp64), .sign(s64), .exp(e64), .frac(f64), .sig(m64), .cls(c64),
    .is_zero(z64), .is_sub(sub64), .is_norm(nrm64), .is_inf(inf64), .is_nan(nan64));

task chk32;
    input [127:0] nm;
    input [7:0] ex; input [22:0] ef; input [2:0] ec; input [23:0] es;
    begin
        #1;
        if (e32 !== ex || f32 !== ef || c32 !== ec || m32 !== es) begin
            $display("FAIL32 %0s fp=%h e=%h/%h f=%h/%h c=%0d/%0d s=%h/%h", nm, fp32, e32,ex, f32,ef, c32,ec, m32,es);
            errors = errors + 1;
        end
    end
endtask
task chk64;
    input [127:0] nm;
    input [10:0] ex; input [51:0] ef; input [2:0] ec; input [52:0] es;
    begin
        #1;
        if (e64 !== ex || f64 !== ef || c64 !== ec || m64 !== es) begin
            $display("FAIL64 %0s fp=%h e=%h/%h f=%h/%h c=%0d/%0d s=%h/%h", nm, fp64, e64,ex, f64,ef, c64,ec, m64,es);
            errors = errors + 1;
        end
    end
endtask

initial begin
    errors = 0; fp32 = 0; fp64 = 0;
    fp32 = 32'h00000000; chk32("zero", 8'h0, 23'h0, 3'd0, 24'h0);
    fp32 = 32'h80000001; chk32("sub", 8'h0, 23'h1, 3'd1, 24'h1);
    fp32 = 32'h3F800000; chk32("one", 8'h7F, 23'h0, 3'd2, 24'h800000);
    fp32 = 32'h7F800000; chk32("inf", 8'hFF, 23'h0, 3'd3, 24'h0);
    fp32 = 32'h7FC00000; chk32("nan", 8'hFF, 23'h400000, 3'd4, 24'h400000);
    fp64 = 64'h0000000000000000; chk64("zero64", 11'h0, 52'h0, 3'd0, 53'h0);
    fp64 = 64'h8000000000000001; chk64("sub64", 11'h0, 52'h1, 3'd1, 53'h1);
    fp64 = 64'h3FF0000000000000; chk64("one64", 11'h3FF, 52'h0, 3'd2, 53'h10000000000000);
    fp64 = 64'h7FF0000000000000; chk64("inf64", 11'h7FF, 52'h0, 3'd3, 53'h0);
    fp64 = 64'h7FF8000000000000; chk64("nan64", 11'h7FF, 52'h8000000000000, 3'd4, 53'h08000000000000);
    for (n = 0; n < 200; n = n + 1) begin
        fp32 = {$random};
        if (fp32[30:23] == 8'hFF) fp32[30:23] = 8'hFE;
        if (fp32[30:23] == 8'h0 && fp32[22:0] == 0) fp32[0] = 1;
        if (fp32[30:23] == 0) begin ec = 3'd1; em32 = {1'b0, fp32[22:0]}; end
        else begin ec = 3'd2; em32 = {1'b1, fp32[22:0]}; end
        #1;
        if (c32 !== ec || m32 !== em32) begin
            $display("FAIL32 random fp=%h c=%0d/%0d s=%h/%h", fp32, c32,ec,m32,em32);
            errors = errors + 1;
        end
        fp64 = {$random, $random};
        if (fp64[62:52] == 11'h7FF) fp64[62:52] = 11'h7FE;
        if (fp64[62:52] == 0 && fp64[51:0] == 0) fp64[0] = 1;
        if (fp64[62:52] == 0) begin ec = 3'd1; em64 = {1'b0, fp64[51:0]}; end
        else begin ec = 3'd2; em64 = {1'b1, fp64[51:0]}; end
        #1;
        if (c64 !== ec || m64 !== em64) begin
            $display("FAIL64 random fp=%h c=%0d/%0d s=%h/%h", fp64, c64,ec,m64,em64);
            errors = errors + 1;
        end
    end
    if (errors == 0) $display("PASS: aq_rvv_fp_unpack (P2v-3b-2b)");
    else $display("FAIL: %0d checks failed", errors);
    $finish;
end
endmodule
