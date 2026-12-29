`timescale 1ns/1ps
`include "aq_rvv_cfig.h"
//------------------------------------------------------------------------------
// aq_rvv_lane / aq_rvv_alu unit test (P1 integer datapath baseline)
//
// Directed boundary cases prove that carries/borrows do not cross SEW
// element boundaries, plus shifts/compares/min/max/merge and the
// LANES=2 replication for the future 2x-throughput build.
//------------------------------------------------------------------------------
module tb_aq_rvv_alu;

reg  [2:0]  sew;
reg  [6:0]  op;
reg  [63:0] a64, b64, c64, s64;
reg  [7:0]  m64;
reg  [7:0]  sv064,sv164,sv264,be64;
reg  [1:0]  vxrm64; reg round_en64;
wire [7:0]  cy64,ov64,sv64;
wire [63:0] r64;
wire [7:0]  cm64;
wire        sat64;

reg  [127:0] a128, b128, c128, s128;
reg  [15:0]  m128;
reg  [15:0]  sv0128,sv1128,sv2128,be128;
reg  [1:0]  vxrm128; reg round_en128;
wire [15:0]  cy128,ov128,svv128;
wire [127:0] r128;
wire [15:0]  cm128;
wire [1:0]   sat128;

integer errors;

aq_rvv_alu #(.LANES(1)) u1 (
    .sew(sew), .op(op), .src0(a64), .src1(b64), .src2(c64), .slide_src(s64), .carry_in(8'b0), .mask(m64),
    .src0_vld(sv064), .src1_vld(sv164), .src2_vld(sv264), .byte_en(be64),
    .vxrm(vxrm64), .round_en(round_en64),
    .result(r64), .cmp_mask(cm64), .carry(cy64), .ovf(ov64), .sat_v(sv64), .sat(sat64)
);

aq_rvv_alu #(.LANES(2)) u2 (
    .sew(sew), .op(op), .src0(a128), .src1(b128), .src2(c128), .slide_src(s128), .carry_in(16'b0), .mask(m128),
    .src0_vld(sv0128), .src1_vld(sv1128), .src2_vld(sv2128), .byte_en(be128),
    .vxrm(vxrm128), .round_en(round_en128),
    .result(r128), .cmp_mask(cm128), .carry(cy128), .ovf(ov128), .sat_v(svv128), .sat(sat128)
);

task chk;
    input [255:0] nm;
    input [63:0] er;
    input [7:0]  ec;
    begin
        #1;
        if (r64 !== er || cm64 !== ec) begin
            $display("FAIL %0s: result=%h/%h cmp=%h/%h",
                     nm, r64, er, cm64, ec);
            errors = errors + 1;
        end
    end
endtask

task chk2;
    input [255:0] nm;
    input [127:0] er;
    input [15:0]  ec;
    begin
        #1;
        if (r128 !== er || cm128 !== ec) begin
            $display("FAIL %0s: result=%h/%h cmp=%h/%h",
                     nm, r128, er, cm128, ec);
            errors = errors + 1;
        end
    end
endtask

initial begin
    errors = 0;
    a64 = 0; b64 = 0; c64 = 0; s64 = 0; m64 = 0;
    sv064=8'hff; sv164=8'hff; sv264=8'hff; be64=8'hff; vxrm64=0; round_en64=0;
    a128 = 0; b128 = 0; c128 = 0; s128 = 0; m128 = 0;
    sv0128=16'hffff; sv1128=16'hffff; sv2128=16'hffff; be128=16'hffff; vxrm128=0; round_en128=0;

    //--------------------------------------------------------------
    // add: no cross-element carry
    //--------------------------------------------------------------
    sew = 3'd0; op = `RVV_ALU_ADD;
    a64 = 64'hFFFFFFFFFFFFFFFF; b64 = 64'h0101010101010101;
    chk("e8 add carry", 64'h0, 8'h0);
    a64 = 64'h0102030405060708; b64 = 64'h0101010101010101;
    chk("e8 add", 64'h0203040506070809, 8'h0);

    sew = 3'd1;
    a64 = 64'hFFFFFFFFFFFFFFFF; b64 = 64'h0001000100010001;
    chk("e16 add carry", 64'h0, 8'h0);

    sew = 3'd2;
    a64 = 64'hFFFFFFFFFFFFFFFF; b64 = 64'h0000000100000001;
    chk("e32 add carry", 64'h0, 8'h0);

    sew = 3'd3;
    a64 = 64'hFFFFFFFFFFFFFFFF; b64 = 64'h1;
    chk("e64 add carry", 64'h0, 8'h0);

    //--------------------------------------------------------------
    // sub: no cross-element borrow
    //--------------------------------------------------------------
    sew = 3'd0; op = `RVV_ALU_SUB;
    a64 = 64'h0; b64 = 64'h0101010101010101;
    chk("e8 sub borrow", 64'hFFFFFFFFFFFFFFFF, 8'h0);
    sew = 3'd1;
    a64 = 64'h0; b64 = 64'h0001000100010001;
    chk("e16 sub borrow", 64'hFFFFFFFFFFFFFFFF, 8'h0);
    sew = 3'd2;
    a64 = 64'h0; b64 = 64'h0000000100000001;
    chk("e32 sub borrow", 64'hFFFFFFFFFFFFFFFF, 8'h0);
    sew = 3'd3;
    a64 = 64'h0; b64 = 64'h1;
    chk("e64 sub borrow", 64'hFFFFFFFFFFFFFFFF, 8'h0);

    //--------------------------------------------------------------
    // logic
    //--------------------------------------------------------------
    sew = 3'd0; op = `RVV_ALU_AND;
    a64 = 64'hFF00FF00FF00FF00; b64 = 64'h0F0F0F0F0F0F0F0F;
    chk("and", 64'h0F000F000F000F00, 8'h0);
    op = `RVV_ALU_OR;
    chk("or",  64'hFF0FFF0FFF0FFF0F, 8'h0);
    op = `RVV_ALU_XOR;
    chk("xor", 64'hF00FF00FF00FF00F, 8'h0);

    //--------------------------------------------------------------
    // shifts
    //--------------------------------------------------------------
    sew = 3'd0; op = `RVV_ALU_SLL;
    a64 = 64'h0102030405060708; b64 = 64'h0101010101010101;
    chk("e8 sll", 64'h020406080A0C0E10, 8'h0);
    op = `RVV_ALU_SRL;
    a64 = 64'h020406080A0C0E10; b64 = 64'h0101010101010101;
    chk("e8 srl", 64'h0102030405060708, 8'h0);
    op = `RVV_ALU_SRA;
    a64 = 64'h80C0E0F08090A0B0; b64 = 64'h0101010101010101;
    chk("e8 sra", 64'hC0E0F0F8C0C8D0D8, 8'h0);

    // wider-element shifts
    sew = 3'd1; op = `RVV_ALU_SLL;
    a64 = 64'h0001_0002_0003_0004; b64 = 64'h0001_0001_0001_0001;
    chk("e16 sll", 64'h0002_0004_0006_0008, 8'h0);
    op = `RVV_ALU_SRA;
    a64 = 64'h8000_4000_2000_1000; b64 = 64'h0001_0001_0001_0001;
    chk("e16 sra", 64'hC000_2000_1000_0800, 8'h0);
    sew = 3'd2; op = `RVV_ALU_SRL;
    a64 = 64'h80000000_40000000; b64 = 64'h00000001_00000001;
    chk("e32 srl", 64'h40000000_20000000, 8'h0);
    sew = 3'd3; op = `RVV_ALU_SRA;
    a64 = 64'h8000000000000000; b64 = 64'h1;
    chk("e64 sra", 64'hC000000000000000, 8'h0);

    //--------------------------------------------------------------
    // P2c: rotate / byte shift / slide through aq_rvv_shifter
    //--------------------------------------------------------------
    sew = 3'd0; op = `RVV_ALU_ROL;
    a64 = 64'h0000000000000081; b64 = 64'h0101010101010101;
    chk("e8 rol", 64'h0000000000000003, 8'h0);
    op = `RVV_ALU_ROR;
    chk("e8 ror", 64'h00000000000000C0, 8'h0);

    sew = 3'd3; op = `RVV_ALU_ROL;
    a64 = 64'h8000000000000001; b64 = 64'h1;
    chk("e64 rol", 64'h0000000000000003, 8'h0);
    op = `RVV_ALU_ROR;
    chk("e64 ror", 64'hC000000000000000, 8'h0);

    sew = 3'd3; op = `RVV_ALU_BSLL;
    a64 = 64'h0123456789ABCDEF; b64 = 64'h1;
    chk("bsll 1", 64'h23456789ABCDEF00, 8'h0);
    op = `RVV_ALU_BSRL;
    chk("bsrl 1", 64'h000123456789ABCD, 8'h0);

    sew = 3'd0; op = `RVV_ALU_SLIDE1UP;
    a64 = 64'h0123456789ABCDEF; s64 = 64'hA5;
    chk("e8 slide1up", 64'h23456789ABCDEFA5, 8'h0);
    op = `RVV_ALU_SLIDE1DOWN;
    chk("e8 slide1down", 64'hA50123456789ABCD, 8'h0);

    sew = 3'd3; op = `RVV_ALU_SLIDE1UP;
    a64 = 64'h0123456789ABCDEF; s64 = 64'h1122334455667788;
    chk("e64 slide1up", 64'h1122334455667788, 8'h0);
    op = `RVV_ALU_SLIDE1DOWN;
    chk("e64 slide1down", 64'h1122334455667788, 8'h0);

    // wider-element min/max and compare
    sew = 3'd2; op = `RVV_ALU_MIN;
    a64 = 64'h80000000_7FFFFFFF; b64 = 64'h00000001_00000001;
    chk("e32 min", 64'h80000000_00000001, 8'h0);
    op = `RVV_ALU_MAX;
    chk("e32 max", 64'h00000001_7FFFFFFF, 8'h0);
    op = `RVV_ALU_SLT;
    a64 = 64'h80000000_7FFFFFFF; b64 = 64'h00000001_00000001;
    chk("e32 slt", 64'h0, 8'h02);

    //--------------------------------------------------------------
    // compares
    //--------------------------------------------------------------
    sew = 3'd0; op = `RVV_ALU_SLT;
    a64 = 64'h8080808080808080; b64 = 64'h0101010101010101;
    chk("e8 slt", 64'h0, 8'hFF);
    op = `RVV_ALU_SLTU;
    chk("e8 sltu", 64'h0, 8'h00);

    //--------------------------------------------------------------
    // min / max
    //--------------------------------------------------------------
    op = `RVV_ALU_MIN;
    a64 = 64'h8080808080808080; b64 = 64'h0101010101010101;
    chk("e8 min", 64'h8080808080808080, 8'h0);
    op = `RVV_ALU_MAX;
    chk("e8 max", 64'h0101010101010101, 8'h0);
    op = `RVV_ALU_MINU;
    chk("e8 minu", 64'h0101010101010101, 8'h0);
    op = `RVV_ALU_MAXU;
    chk("e8 maxu", 64'h8080808080808080, 8'h0);

    //--------------------------------------------------------------
    // merge / move
    //--------------------------------------------------------------
    sew = 3'd0; op = `RVV_ALU_MERGE;
    a64 = 0; b64 = 64'h1122334455667788; c64 = 64'h99AABBCCDDEEFF00;
    m64 = 8'hA5;
    chk("e8 merge", 64'h11AA33CCDD66FF88, 8'h0);
    op = `RVV_ALU_MV;
    chk("mv", 64'h1122334455667788, 8'h0);

    // wider-element merge (mask selects src1 vs src2 per element)
    sew = 3'd1; op = `RVV_ALU_MERGE; m64 = 8'h05;
    b64 = 64'h1111_2222_3333_4444; c64 = 64'hAAAA_BBBB_CCCC_DDDD;
    chk("e16 merge", 64'hAAAA_2222_CCCC_4444, 8'h0);
    sew = 3'd2; m64 = 8'h02;
    b64 = 64'h33333333_44444444; c64 = 64'hBBBBBBBB_AAAAAAAA;
    chk("e32 merge", 64'h33333333_AAAAAAAA, 8'h0);
    sew = 3'd3; m64 = 8'h01;
    b64 = 64'h12345678_9ABCDEF0; c64 = 64'h0FEDCBA9_87654321;
    chk("e64 merge m1", 64'h12345678_9ABCDEF0, 8'h0);
    m64 = 8'h00;
    chk("e64 merge m0", 64'h0FEDCBA9_87654321, 8'h0);

    // mask logical: full 64-bit truth tables independent of SEW
    a64 = 64'hF0F0F0F0_0F0F0F0F; b64 = 64'hFF00FF00_00FF00FF; m64 = 8'h0;
    sew = 3'd2;
    op = `RVV_ALU_VMAND;  chk("vmand",  64'hF000F000_000F000F, 8'h0);
    op = `RVV_ALU_VMNAND; chk("vmnand", 64'h0FFF0FFF_FFF0FFF0, 8'h0);
    op = `RVV_ALU_VMANDN; chk("vmandn", 64'h00F000F0_0F000F00, 8'h0);
    op = `RVV_ALU_VMXOR;  chk("vmxor",  64'h0FF00FF0_0FF00FF0, 8'h0);
    op = `RVV_ALU_VMOR;   chk("vmor",   64'hFFF0FFF0_0FFF0FFF, 8'h0);
    op = `RVV_ALU_VMNOR;  chk("vmnor",  64'h000F000F_F000F000, 8'h0);
    op = `RVV_ALU_VMORN;  chk("vmorn",  64'hF0FFF0FF_FF0FFF0F, 8'h0);
    op = `RVV_ALU_VMXNOR; chk("vmxnor", 64'hF00FF00F_F00FF00F, 8'h0);
    sew = 3'd3; op = `RVV_ALU_VMAND;
    chk("e64 vmand", 64'hF000F000_000F000F, 8'h0);

    // move with masked-off bytes preserves src2
    sew = 3'd0; op = `RVV_ALU_MV; be64 = 8'h0f;
    b64 = 64'h11223344_55667788; c64 = 64'h99AABBCC_DDEEFF00;
    chk("mv bytes", 64'h99AABBCC_55667788, 8'h0);
    be64 = 8'hff; sv164 = 8'h0f;
    chk("mv src1 valid", 64'h99AABBCC_55667788, 8'h0);
    sv164 = 8'hff;

    //--------------------------------------------------------------
    // LANES=2: independent lanes
    //--------------------------------------------------------------
    sew = 3'd2; op = `RVV_ALU_ADD;
    a128 = {64'hFFFFFFFFFFFFFFFF, 64'hFFFFFFFFFFFFFFFF};
    b128 = {64'h0000000100000001, 64'h0000000100000001};
    chk2("2-lane e32 add", 128'h0, 16'h0);
    a128 = {64'h0000000000000001, 64'h0000000000000002};
    b128 = {64'h0000000000000003, 64'h0000000000000004};
    chk2("2-lane e64 add", {64'h0000000000000004, 64'h0000000000000006}, 16'h0);

    sew = 3'd0; op = `RVV_ALU_SLIDE1UP;
    a128 = {64'h1111111111111111, 64'h0123456789ABCDEF};
    s128 = {64'h2222222222222222, 64'hA5};
    c128 = 0; b128 = 0; m128 = 0;
    chk2("2-lane e8 slide1up",
         {64'h1111111111111122, 64'h23456789ABCDEFA5}, 16'h0);

    sew = 3'd0; op = `RVV_ALU_MERGE;
    a128 = {64'h0, 64'h0};
    b128 = {64'h1111111111111111, 64'h2222222222222222};
    c128 = {64'hAAAAAAAAAAAAAAAA, 64'hBBBBBBBBBBBBBBBB};
    m128 = 16'hFF00;
    chk2("2-lane merge", {64'h1111111111111111, 64'hBBBBBBBBBBBBBBBB}, 16'h0);

    sew = 3'd2; op = `RVV_ALU_VMOR;
    a128 = {64'hF0F0F0F0_0F0F0F0F, 64'hFF00FF00_00FF00FF};
    b128 = {64'hFF00FF00_00FF00FF, 64'hF0F0F0F0_0F0F0F0F};
    c128 = 0; m128 = 0;
    chk2("2-lane masklog vmor",
         128'hFFF0FFF0_0FFF0FFF_FFF0FFF0_0FFF0FFF, 16'h0);

    if (errors == 0) $display("PASS: aq_rvv_alu (1 lane + 2 lane replication)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

endmodule
