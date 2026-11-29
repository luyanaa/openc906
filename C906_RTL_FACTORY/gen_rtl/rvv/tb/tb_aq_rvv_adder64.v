`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_rvv_adder64 unit test (P2a)
//
//  - SEW 8/16/32/64 segmentation; per-element add/sub/adc/sbc
//  - carry/borrow containment at the 7 internal boundaries + bit0 seed
//  - per-element carry-out (compare/min/max/saturation/madc/msbc source)
//  - directed boundary cases + random reference
//------------------------------------------------------------------------------
module tb_aq_rvv_adder64;

reg  [63:0] a, b;
reg  [2:0]  sew;
reg         sub;
reg  [7:0]  seed;
wire [63:0] sum;
wire [7:0]  elem_cout;
wire [7:0]  slice_cout;

integer errors;
integer i, e;
reg [63:0] ra, rb, rs;
reg [2:0]  rsew;
reg        rsub;
reg [7:0]  rseed;
reg [63:0] ref_sum;
reg [7:0]  ref_cout;

aq_rvv_adder64 dut (
    .a(a), .b(b), .sew(sew), .sub(sub), .seed(seed),
    .sum(sum), .elem_cout(elem_cout), .slice_cout(slice_cout)
);

task ref_add;
    input  [2:0]  s;
    input         sb;
    input  [63:0] aa, bb;
    input  [7:0]  sd;
    output [63:0] sref;
    output [7:0]  cref;
    integer k, w;
    reg [64:0] t;
    reg [63:0] wmask, ae, be, bo;
    begin
        sref = 64'b0;
        cref = 8'b0;
        w = 8 << s;
        for (k = 0; k < (8 >> s); k = k + 1) begin
            wmask = (w == 64) ? 64'hFFFFFFFFFFFFFFFF : ((64'd1 << w) - 64'd1);
            ae = (aa >> (k*w)) & wmask;
            be = (bb >> (k*w)) & wmask;
            bo = sb ? (~be & wmask) : be;
            t  = ae + bo + ((sd >> k) & 1'b1);
            sref = sref | ((t & wmask) << (k*w));
            cref[k] = t[w];
        end
    end
endtask

task check;
    input [255:0] nm;
    begin
        ref_add(sew, sub, a, b, seed, ref_sum, ref_cout);
        #1;
        if (sum !== ref_sum || elem_cout !== ref_cout) begin
            $display("FAIL %0s: sew=%0d sub=%b seed=%h a=%h b=%h",
                     nm, sew, sub, seed, a, b);
            $display("      sum=%h exp=%h cout=%h exp=%h",
                     sum, ref_sum, elem_cout, ref_cout);
            errors = errors + 1;
        end
    end
endtask

initial begin
    errors = 0;
    a = 0; b = 0; sew = 0; sub = 0; seed = 0;

    //--------------------------------------------------------------
    // e8: every byte boundary carries independently
    //--------------------------------------------------------------
    sew = 0; sub = 0; seed = 0;
    a = 64'hFFFFFFFFFFFFFFFF; b = 64'h0101010101010101;
    check("e8 add carry");
    a = 64'h0; b = 64'h0101010101010101; sub = 1; seed = 8'hFF;
    check("e8 sub borrow");
    a = 64'h0011223344556677; b = 64'h0; sub = 0; seed = 8'hA5;
    check("e8 adc");
    a = 64'h0; b = 64'h0; sub = 1; seed = 8'h5A;
    check("e8 sbc");

    //--------------------------------------------------------------
    // e16: bit 16/32/48 boundaries
    //--------------------------------------------------------------
    sew = 1; sub = 0; seed = 0;
    a = 64'hFFFFFFFFFFFFFFFF; b = 64'h0001000100010001;
    check("e16 add carry");
    a = 64'h0; b = 64'h0001000100010001; sub = 1; seed = 8'h0F;
    check("e16 sub borrow");
    a = 64'h0000000000000001; b = 64'h0000000000000003; sub = 0; seed = 8'h01;
    check("e16 adc");

    //--------------------------------------------------------------
    // e32: bit 32 boundary
    //--------------------------------------------------------------
    sew = 2; sub = 0; seed = 0;
    a = 64'hFFFFFFFFFFFFFFFF; b = 64'h0000000100000001;
    check("e32 add carry");
    a = 64'h0; b = 64'h0000000100000001; sub = 1; seed = 8'h03;
    check("e32 sub borrow");
    a = 64'h00000000FFFFFFFF; b = 64'h0; sub = 0; seed = 8'h03;
    check("e32 adc both");

    //--------------------------------------------------------------
    // e64: full 64-bit
    //--------------------------------------------------------------
    sew = 3; sub = 0; seed = 0;
    a = 64'hFFFFFFFFFFFFFFFF; b = 64'h1;
    check("e64 add carry");
    a = 64'h0; b = 64'h1; sub = 1; seed = 8'h01;
    check("e64 sub borrow");
    a = 64'h8000000000000000; b = 64'h8000000000000000; sub = 0; seed = 8'h00;
    check("e64 add 0x80+0x80");

    //--------------------------------------------------------------
    // random reference, all SEWs and sub/adc
    //--------------------------------------------------------------
    for (i = 0; i < 2000; i = i + 1) begin
        rsew  = {$random} % 4;
        rsub  = {$random} % 2;
        rseed = {$random};
        ra    = {$random, $random};
        rb    = {$random, $random};
        sew = rsew; sub = rsub; seed = rseed; a = ra; b = rb;
        check("random");
    end

    if (errors == 0) $display("PASS: aq_rvv_adder64 (segmented add/sub/adc/sbc)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

endmodule
