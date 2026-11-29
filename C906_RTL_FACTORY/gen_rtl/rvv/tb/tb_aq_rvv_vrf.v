`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_rvv_vrf unit test
//
//  - 64-bit / 2-bank configuration (LANES=1, the P0 baseline)
//  - 128-bit / 1-bank configuration (LANES=2, the 2x-throughput variant)
//  - three normal read ports, v0 as a normal register, dedicated mask read
//  - all 32 architectural registers, both banks
//------------------------------------------------------------------------------
module tb_aq_rvv_vrf;

reg clk;
integer errors;

//--------------------------------------------------------------
// 64-bit / 2-bank DUT
//--------------------------------------------------------------
reg         we64;
reg  [4:0]  wa64;
reg  [1:0]  wb64;
reg  [63:0] wd64;
reg  [4:0]  ra0_64, ra1_64, ra2_64;
reg  [1:0]  rb0_64, rb1_64, rb2_64, mb64;
wire [63:0] rd0_64, rd1_64, rd2_64, md64;
reg  [63:0] m64_0 [0:31];
reg  [63:0] m64_1 [0:31];
reg  [63:0] mv0_0, mv0_1;

aq_rvv_vrf #(.LANES(1)) dut64 (
    .rvv_clk(clk), .we(we64), .waddr(wa64), .wbank(wb64), .wdata(wd64),
    .raddr0(ra0_64), .raddr1(ra1_64), .raddr2(ra2_64),
    .rbank0(rb0_64), .rbank1(rb1_64), .rbank2(rb2_64),
    .rdata0(rd0_64), .rdata1(rd1_64), .rdata2(rd2_64),
    .mbank(mb64), .mdata(md64)
);

//--------------------------------------------------------------
// 128-bit / 1-bank DUT
//--------------------------------------------------------------
reg          we128;
reg  [4:0]   wa128;
reg  [1:0]   wb128;
reg  [127:0] wd128;
reg  [4:0]   ra0_128, ra1_128, ra2_128;
reg  [1:0]   rb0_128, rb1_128, rb2_128, mb128;
wire [127:0] rd0_128, rd1_128, rd2_128, md128;
reg  [127:0] m128 [0:31];
reg  [127:0] mv0_128;

aq_rvv_vrf #(.LANES(2)) dut128 (
    .rvv_clk(clk), .we(we128), .waddr(wa128), .wbank(wb128), .wdata(wd128),
    .raddr0(ra0_128), .raddr1(ra1_128), .raddr2(ra2_128),
    .rbank0(rb0_128), .rbank1(rb1_128), .rbank2(rb2_128),
    .rdata0(rd0_128), .rdata1(rd1_128), .rdata2(rd2_128),
    .mbank(mb128), .mdata(md128)
);

function [63:0] exp64;
    input [4:0] a;
    input       b;
    begin
        if (a == 5'd0) exp64 = b ? mv0_1 : mv0_0;
        else           exp64 = b ? m64_1[a] : m64_0[a];
    end
endfunction

function [127:0] exp128;
    input [4:0] a;
    begin
        exp128 = (a == 5'd0) ? mv0_128 : m128[a];
    end
endfunction

task wr64;
    input [4:0]  a;
    input        b;
    input [63:0] d;
    begin
        @(negedge clk);
        we64 = 1'b1; wa64 = a; wb64 = {1'b0, b}; wd64 = d;
        @(posedge clk); #1;
        we64 = 1'b0;
        if (a == 5'd0) begin
            if (b) mv0_1 = d; else mv0_0 = d;
        end
        else begin
            if (b) m64_1[a] = d; else m64_0[a] = d;
        end
    end
endtask

task rd64;
    input [4:0]  a0, a1, a2;
    input        b0, b1, b2;
    begin
        ra0_64 = a0; ra1_64 = a1; ra2_64 = a2;
        rb0_64 = {1'b0, b0}; rb1_64 = {1'b0, b1}; rb2_64 = {1'b0, b2};
        #1;
        if (rd0_64 !== exp64(a0, b0) ||
            rd1_64 !== exp64(a1, b1) ||
            rd2_64 !== exp64(a2, b2)) begin
            $display("FAIL vrf64 rd a=%0d/%0d/%0d b=%b/%b/%b: %h %h %h exp %h %h %h",
                     a0,a1,a2,b0,b1,b2,rd0_64,rd1_64,rd2_64,
                     exp64(a0,b0),exp64(a1,b1),exp64(a2,b2));
            errors = errors + 1;
        end
    end
endtask

task wr128;
    input [4:0]   a;
    input [127:0] d;
    begin
        @(negedge clk);
        we128 = 1'b1; wa128 = a; wb128 = 2'b0; wd128 = d;
        @(posedge clk); #1;
        we128 = 1'b0;
        if (a == 5'd0) mv0_128 = d; else m128[a] = d;
    end
endtask

task rd128;
    input [4:0] a0, a1, a2;
    begin
        ra0_128 = a0; ra1_128 = a1; ra2_128 = a2;
        rb0_128 = 2'b0; rb1_128 = 2'b0; rb2_128 = 2'b0;
        #1;
        if (rd0_128 !== exp128(a0) ||
            rd1_128 !== exp128(a1) ||
            rd2_128 !== exp128(a2)) begin
            $display("FAIL vrf128 rd a=%0d/%0d/%0d: %h %h %h exp %h %h %h",
                     a0,a1,a2,rd0_128,rd1_128,rd2_128,
                     exp128(a0),exp128(a1),exp128(a2));
            errors = errors + 1;
        end
    end
endtask

integer a, b, i;

initial begin
    clk = 1'b0;
    errors = 0;
    we64 = 0; wa64 = 0; wb64 = 0; wd64 = 0;
    ra0_64 = 0; ra1_64 = 0; ra2_64 = 0;
    rb0_64 = 0; rb1_64 = 0; rb2_64 = 0; mb64 = 0;
    we128 = 0; wa128 = 0; wb128 = 0; wd128 = 0;
    ra0_128 = 0; ra1_128 = 0; ra2_128 = 0;
    rb0_128 = 0; rb1_128 = 0; rb2_128 = 0; mb128 = 0;

    //----------------------------------------------------------
    // 64-bit: write every register / bank
    //----------------------------------------------------------
    for (a = 0; a < 32; a = a + 1) begin
        wr64(a[4:0], 1'b0, {32'hA5A5_0000 | a[31:0], 32'h5A5A_0000 | a[31:0]});
        wr64(a[4:0], 1'b1, {32'hC3C3_0000 | a[31:0], 32'h3C3C_0000 | a[31:0]});
    end

    // three ports at once, all 32 registers and both banks
    for (a = 0; a < 32; a = a + 1) begin
        rd64(a[4:0], (a + 7) % 32, (a + 17) % 32,
             1'b0, 1'b1, 1'b0);
    end
    for (a = 0; a < 32; a = a + 1) begin
        rd64(a[4:0], (a + 11) % 32, (a + 23) % 32,
             1'b1, 1'b0, 1'b1);
    end

    // v0 mask read
    for (a = 0; a < 2; a = a + 1) begin
        mb64 = a[1:0];
        #1;
        if (md64 !== exp64(5'd0, a[0])) begin
            $display("FAIL vrf64 mask b=%0d: %h exp %h", a, md64, exp64(5'd0, a[0]));
            errors = errors + 1;
        end
    end

    // overwrite v0 through the normal write port and read it back
    wr64(5'd0, 1'b0, 64'h0123_4567_89AB_CDEF);
    wr64(5'd0, 1'b1, 64'hFEDC_BA98_7654_3210);
    rd64(5'd0, 5'd0, 5'd0, 1'b0, 1'b1, 1'b0);
    mb64 = 2'd1; #1;
    if (md64 !== 64'hFEDC_BA98_7654_3210) begin
        $display("FAIL vrf64 v0 mask after overwrite: %h", md64);
        errors = errors + 1;
    end

    //----------------------------------------------------------
    // 128-bit: write every register, three ports, v0 mask
    //----------------------------------------------------------
    for (a = 0; a < 32; a = a + 1) begin
        wr128(a[4:0], {64'h1122_3344_5566_7788 | a[63:0],
                       64'h8877_6655_4433_2211 | a[63:0]});
    end
    for (a = 0; a < 32; a = a + 1) begin
        rd128(a[4:0], (a + 5) % 32, (a + 19) % 32);
    end
    mb128 = 2'd0; #1;
    if (md128 !== exp128(5'd0)) begin
        $display("FAIL vrf128 mask: %h exp %h", md128, exp128(5'd0));
        errors = errors + 1;
    end
    wr128(5'd0, {64'hDEAD_BEEF_0123_4567, 64'h89AB_CDEF_FEDC_BA98});
    rd128(5'd0, 5'd0, 5'd0);
    mb128 = 2'd0; #1;
    if (md128 !== 128'hDEAD_BEEF_0123_4567_89AB_CDEF_FEDC_BA98) begin
        $display("FAIL vrf128 v0 mask after overwrite: %h", md128);
        errors = errors + 1;
    end

    //----------------------------------------------------------
    // random read/write traffic against the model
    //----------------------------------------------------------
    for (i = 0; i < 300; i = i + 1) begin
        a = {$random} % 32;
        b = {$random} % 2;
        wr64(a[4:0], b[0], {$random, $random});
        rd64(({$random} % 32), ({$random} % 32), ({$random} % 32),
             b[0], ~b[0], b[0]);
    end
    for (i = 0; i < 300; i = i + 1) begin
        a = {$random} % 32;
        wr128(a[4:0], {$random, $random, $random, $random});
        rd128(({$random} % 32), ({$random} % 32), ({$random} % 32));
    end

    if (errors == 0) $display("PASS: aq_rvv_vrf (64-bit 2-bank + 128-bit 1-bank)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

always #5 clk = ~clk;

endmodule
