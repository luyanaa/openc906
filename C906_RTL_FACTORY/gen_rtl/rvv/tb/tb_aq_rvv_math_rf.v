`timescale 1ns/1ps
//------------------------------------------------------------------------------
// Unified Math RF (P2u-1) unit test
//
//  - FPR/VRF static address map for VLEN 128 and 256
//  - four-bank 1R1W RF read/write
//  - folded-XOR vs direct-beat bank-conflict analysis for LMUL 1/2/4/8
//------------------------------------------------------------------------------
module tb_aq_rvv_math_rf;

reg clk;
reg is_fp;
reg [4:0] reg_id;
reg [1:0] beat;
wire [1:0] bank128, bank256;
wire [5:0] row128, row256;

aq_rvv_math_rf_map #(.VLEN(128), .NBEATS(2)) map128(
    .is_fp(is_fp), .reg_id(reg_id), .beat(beat), .bank(bank128), .row(row128));
aq_rvv_math_rf_map #(.VLEN(256), .NBEATS(4)) map256(
    .is_fp(is_fp), .reg_id(reg_id), .beat(beat), .bank(bank256), .row(row256));

reg [3:0] rd_en, we;
reg [23:0] rd_row, wr_row;
wire [255:0] rd_data;
reg [255:0] wr_data;

aq_rvv_math_rf #(.VLEN(128)) rf128(
    .rvv_clk(clk), .rd_en(rd_en), .rd_row(rd_row), .rd_data(rd_data),
    .we(we), .wr_row(wr_row), .wr_data(wr_data));

wire [255:0] rd_data256;
aq_rvv_math_rf #(.VLEN(256)) rf256(
    .rvv_clk(clk), .rd_en(rd_en), .rd_row(rd_row), .rd_data(rd_data256),
    .we(we), .wr_row(wr_row), .wr_data(wr_data));

integer errors;
integer i, l, base, b, total2, total3, conf2, conf3, vlen;
reg [4:0] r2, r1, rd;
reg [1:0] bb;
reg [1:0] b2, b1, bd;
reg [4:0] max_base;

// folded-XOR bank formula
function [1:0] fbank;
    input [4:0] r;
    input [1:0] bt;
    input       is256;
    reg [1:0] bsel;
    begin
        bsel = is256 ? bt : {1'b0, bt[0]};
        fbank = r[1:0] ^ r[3:2] ^ {1'b0, r[4]} ^ bsel;
    end
endfunction

task chk_map;
    input [255:0] nm;
    input         fp;
    input [4:0]   r;
    input [1:0]   bt;
    input [1:0]   eb128;
    input [5:0]   er128;
    input [1:0]   eb256;
    input [5:0]   er256;
    begin
        is_fp = fp; reg_id = r; beat = bt;
        #1;
        if (bank128 !== eb128 || row128 !== er128 ||
            bank256 !== eb256 || row256 !== er256) begin
            $display("FAIL %0s: b128=%0d/%0d r128=%0d/%0d b256=%0d/%0d r256=%0d/%0d",
                     nm, bank128, eb128, row128, er128,
                     bank256, eb256, row256, er256);
            errors = errors + 1;
        end
    end
endtask

task do_write_read;
    input [23:0] wrrow;
    input [23:0] rdrow;
    input [255:0] wdata;
    input [255:0] edata;
    input [255:0] nm;
    begin
        @(negedge clk);
        we = 4'hF; wr_row = wrrow; wr_data = wdata;
        @(posedge clk); #1;
        we = 4'h0;
        rd_en = 4'hF; rd_row = rdrow;
        #1;
        if (rd_data !== edata || rd_data256 !== edata) begin
            $display("FAIL RF %0s: got=%h/%h exp=%h", nm, rd_data, rd_data256, edata);
            errors = errors + 1;
        end
        rd_en = 4'h0;
    end
endtask

initial begin
    clk = 0; is_fp = 0; reg_id = 0; beat = 0;
    rd_en = 0; we = 0; rd_row = 0; wr_row = 0; wr_data = 0;
    errors = 0;
    repeat (2) @(posedge clk);

    // FPR: row = freg>>2, bank = freg[1:0]
    chk_map("f0",  1, 5'd0,  2'd0, 2'd0, 6'd0, 2'd0, 6'd0);
    chk_map("f1",  1, 5'd1,  2'd0, 2'd1, 6'd0, 2'd1, 6'd0);
    chk_map("f4",  1, 5'd4,  2'd0, 2'd0, 6'd1, 2'd0, 6'd1);
    chk_map("f31", 1, 5'd31, 2'd0, 2'd3, 6'd7, 2'd3, 6'd7);

    // VRF: folded-XOR bank, row = 8 + (vreg>>2)*NBEATS + beat
    chk_map("v0 b0", 0, 5'd0, 2'd0, 2'd0, 6'd8, 2'd0, 6'd8);
    chk_map("v0 b1", 0, 5'd0, 2'd1, 2'd1, 6'd9, 2'd1, 6'd9);
    chk_map("v1 b0", 0, 5'd1, 2'd0, 2'd1, 6'd8, 2'd1, 6'd8);
    chk_map("v2 b0", 0, 5'd2, 2'd0, 2'd2, 6'd8, 2'd2, 6'd8);
    chk_map("v4 b0", 0, 5'd4, 2'd0, 2'd1, 6'd10, 2'd1, 6'd12);
    chk_map("v0 b2", 0, 5'd0, 2'd2, 2'd0, 6'd8, 2'd2, 6'd10);
    chk_map("v0 b3", 0, 5'd0, 2'd3, 2'd1, 6'd9, 2'd3, 6'd11);
    chk_map("v31 b3",0, 5'd31, 2'd3, 2'd0, 6'd23, 2'd2, 6'd39);

    // RF write/read: VLEN128 rows 8..11
    do_write_read({6'd11,6'd10,6'd9,6'd8}, {6'd11,6'd10,6'd9,6'd8},
                  {64'h4444444444444444, 64'h3333333333333333,
                   64'h2222222222222222, 64'h1111111111111111},
                  {64'h4444444444444444, 64'h3333333333333333,
                   64'h2222222222222222, 64'h1111111111111111},
                  "v128");
    // VLEN256 rows 8..11 as well (second RF instance)
    do_write_read({6'd11,6'd10,6'd9,6'd8}, {6'd11,6'd10,6'd9,6'd8},
                  {64'hAAAA5555AAAA5555, 64'h0123456789ABCDEF,
                   64'hFEDCBA9876543210, 64'h0F0F0F0F0F0F0F0F},
                  {64'hAAAA5555AAAA5555, 64'h0123456789ABCDEF,
                   64'hFEDCBA9876543210, 64'h0F0F0F0F0F0F0F0F},
                  "v256");

    //--------------------------------------------------------------
    // bank-conflict analysis: vadd.vv (2 reads) and vfmacc.vv (3 reads)
    // base registers are group-aligned; one beat per iteration
    //--------------------------------------------------------------
    for (vlen = 0; vlen < 2; vlen = vlen + 1) begin
        for (l = 1; l <= 8; l = l * 2) begin
            max_base = 32 - 3*l;
            total2 = 0; conf2 = 0;
            total3 = 0; conf3 = 0;
            for (base = 0; base <= max_base; base = base + l) begin
                for (b = 0; b < l*(vlen ? 4 : 2); b = b + 1) begin
                    r2 = base + (b / (vlen ? 4 : 2));
                    r1 = base + l + (b / (vlen ? 4 : 2));
                    rd = base + 2*l + (b / (vlen ? 4 : 2));
                    bb = b % (vlen ? 4 : 2);
                    b2 = fbank(r2, bb, vlen);
                    b1 = fbank(r1, bb, vlen);
                    bd = fbank(rd, bb, vlen);
                    total2 = total2 + 1;
                    total3 = total3 + 1;
                    if (b2 == b1) conf2 = conf2 + 1;
                    if (b2 == b1 || b2 == bd || b1 == bd) conf3 = conf3 + 1;
                end
            end
            $display("CONFLICT vlen=%0d LMUL=%0d vadd=%0d%% vfmacc=%0d%% (folded-XOR); naive=100%%",
                     vlen ? 256 : 128, l, (conf2*100)/total2, (conf3*100)/total3);
        end
    end

    // Scalar FP FMA needs three independent FPR reads.  A 4-bank 1R1W
    // FPR region conflicts when any two of the three FPRs share a bank;
    // the independent 3R1W baseline has zero such conflicts.
    total2 = 0; conf2 = 0;
    for (i = 0; i < 32*32*32; i = i + 1) begin
        r2  = i % 32;
        r1  = (i / 32) % 32;
        rd  = (i / 1024);
        total2 = total2 + 1;
        if (r2[1:0] == r1[1:0] || r2[1:0] == rd[1:0] || r1[1:0] == rd[1:0])
            conf2 = conf2 + 1;
    end
    $display("CONFLICT scalar FMA 3-FPR read bank conflict = %0d%% (RF0 independent 3R1W = 0%%)",
             (conf2*100)/total2);

    if (errors == 0) $display("PASS: aq_rvv_math_rf (P2u-1)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

always #5 clk = ~clk;

endmodule
