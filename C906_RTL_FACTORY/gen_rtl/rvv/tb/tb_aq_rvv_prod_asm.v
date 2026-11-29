`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_rvv_prod_asm unit test
//
// Reference: the direct 128-bit sum P00 + (P01+P10)<<32 + P11<<64.
// Covers unsigned and signed 64x64 products (signed cross terms use
// sign-extended partial products and s01/s10).
//------------------------------------------------------------------------------
module tb_aq_rvv_prod_asm;

reg  [63:0] p00, p01, p10, p11;
reg         s01, s10;
wire [127:0] prod;
integer errors;
integer i;
reg [63:0] a, b;
reg [31:0] al, ah, bl, bh;
reg [63:0] ahs, bhs;
reg [127:0] exp_prod;

aq_rvv_prod_asm dut(.p00(p00),.p01(p01),.p10(p10),.p11(p11),
                    .s01(s01),.s10(s10),.prod(prod));

task check;
    input [255:0] nm;
    input [127:0] exp;
    begin
        #1;
        if (prod !== exp) begin
            $display("FAIL %0s: prod=%h exp=%h", nm, prod, exp);
            $display("      p00=%h p01=%h p10=%h p11=%h s=%b%b",
                     p00,p01,p10,p11,s01,s10);
            errors = errors + 1;
        end
    end
endtask

initial begin
    errors = 0;
    p00=0; p01=0; p10=0; p11=0; s01=0; s10=0;

    //--------------------------------------------------------------
    // directed: all-ones unsigned and signed
    //--------------------------------------------------------------
    a = 64'hFFFFFFFFFFFFFFFF; b = 64'hFFFFFFFFFFFFFFFF;
    al=a[31:0]; ah=a[63:32]; bl=b[31:0]; bh=b[63:32];
    p00=al*bl; p01=al*bh; p10=ah*bl; p11=ah*bh; s01=0; s10=0;
    exp_prod = {64'b0,p00} + ({64'b0,p01}<<32) + ({64'b0,p10}<<32) + ({64'b0,p11}<<64);
    check("unsigned -1*-1", exp_prod);

    ahs = {{32{a[63]}}, a[63:32]};
    bhs = {{32{b[63]}}, b[63:32]};
    p00 = a[31:0]*b[31:0];
    p01 = a[31:0]*bhs;
    p10 = ahs*b[31:0];
    p11 = ahs*bhs;
    s01 = p01[63]; s10 = p10[63];
    exp_prod = {64'b0,p00} + ({{64{p01[63]}},p01}<<32) +
               ({{64{p10[63]}},p10}<<32) + ({{64{p11[63]}},p11}<<64);
    check("signed -1*-1", exp_prod);

    //--------------------------------------------------------------
    // random unsigned and signed
    //--------------------------------------------------------------
    for (i = 0; i < 5000; i = i + 1) begin
        a = {$random, $random};
        b = {$random, $random};
        al=a[31:0]; ah=a[63:32]; bl=b[31:0]; bh=b[63:32];

        // unsigned
        p00 = al*bl; p01 = al*bh; p10 = ah*bl; p11 = ah*bh;
        s01 = 0; s10 = 0;
        exp_prod = {64'b0,p00} + ({64'b0,p01}<<32) + ({64'b0,p10}<<32) + ({64'b0,p11}<<64);
        check("rand unsigned", exp_prod);

        // signed: hi halves sign-extended; cross terms signed
        ahs = {{32{a[63]}}, a[63:32]};
        bhs = {{32{b[63]}}, b[63:32]};
        p00 = a[31:0]*b[31:0];
        p01 = a[31:0]*bhs;
        p10 = ahs*b[31:0];
        p11 = ahs*bhs;
        s01 = p01[63]; s10 = p10[63];
        exp_prod = {64'b0,p00} + ({{64{p01[63]}},p01}<<32) +
                   ({{64{p10[63]}},p10}<<32) + ({{64{p11[63]}},p11}<<64);
        check("rand signed", exp_prod);
    end

    if (errors == 0) $display("PASS: aq_rvv_prod_asm (sparse 64x64 assembly)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

endmodule
