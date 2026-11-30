`timescale 1ns/1ps
`include "aq_rvv_cfig.h"
//------------------------------------------------------------------------------
// aq_rvv_shifter unit test (P2b)
//
//  - 8x8, 4x16, 2x32, 1x64 per-element shifts
//  - SLL/SRL/SRA/ROL/ROR plus whole-vector byte BSLL/BSRL
//  - 0 and maximum shift amounts, sign-edge patterns, random vectors
//------------------------------------------------------------------------------
module tb_aq_rvv_shifter;

reg  [2:0]  sew;
reg  [4:0]  op;
reg  [63:0] src, src1, slide_src;
wire [63:0] result;
wire [7:0]  guard, sticky;

aq_rvv_shifter dut(.sew(sew), .op(op), .src(src), .src1(src1), .slide_src(slide_src),
                   .result(result), .guard(guard), .sticky(sticky));

integer errors;
integer n, s, o;
reg [4:0] opv;
reg [63:0] exp;

function [63:0] ref_shift;
    input [2:0]  rs;
    input [4:0]  ro;
    input [63:0] rx;
    input [63:0] ra;
    integer i;
    reg [5:0]  sh;
    reg [7:0]  x8, y8;
    reg [15:0] x16, y16;
    reg [31:0] x32, y32;
    reg [63:0] x64, y64;
    begin
        ref_shift = 64'b0;
        if (ro == `RVV_ALU_SLIDE1UP || ro == `RVV_ALU_SLIDE1DOWN) begin
            case (rs)
            3'd0: ref_shift = (ro == `RVV_ALU_SLIDE1UP) ? {rx[55:0], slide_src[7:0]}
                                                         : {slide_src[7:0], rx[63:8]};
            3'd1: ref_shift = (ro == `RVV_ALU_SLIDE1UP) ? {rx[47:0], slide_src[15:0]}
                                                         : {slide_src[15:0], rx[63:16]};
            3'd2: ref_shift = (ro == `RVV_ALU_SLIDE1UP) ? {rx[31:0], slide_src[31:0]}
                                                         : {slide_src[31:0], rx[63:32]};
            default: ref_shift = slide_src;
            endcase
        end else if (ro == `RVV_ALU_BSLL || ro == `RVV_ALU_BSRL) begin
            sh = ra[2:0] * 8;
            if (ro == `RVV_ALU_BSLL) ref_shift = rx << sh;
            else                    ref_shift = rx >> sh;
        end else begin
            case (rs)
            3'd0: for (i = 0; i < 8; i = i + 1) begin
                x8 = rx[i*8 +: 8];
                sh = ra[i*8 +: 3];
                case (ro)
                `RVV_ALU_SLL: y8 = x8 << sh;
                `RVV_ALU_SRL: y8 = x8 >> sh;
                `RVV_ALU_SRA: y8 = $signed(x8) >>> sh;
                `RVV_ALU_ROL: y8 = (x8 << sh) | (x8 >> (8 - sh));
                `RVV_ALU_ROR: y8 = (x8 >> sh) | (x8 << (8 - sh));
                default:      y8 = x8;
                endcase
                ref_shift[i*8 +: 8] = y8;
            end
            3'd1: for (i = 0; i < 4; i = i + 1) begin
                x16 = rx[i*16 +: 16];
                sh  = ra[i*16 +: 4];
                case (ro)
                `RVV_ALU_SLL: y16 = x16 << sh;
                `RVV_ALU_SRL: y16 = x16 >> sh;
                `RVV_ALU_SRA: y16 = $signed(x16) >>> sh;
                `RVV_ALU_ROL: y16 = (x16 << sh) | (x16 >> (16 - sh));
                `RVV_ALU_ROR: y16 = (x16 >> sh) | (x16 << (16 - sh));
                default:      y16 = x16;
                endcase
                ref_shift[i*16 +: 16] = y16;
            end
            3'd2: for (i = 0; i < 2; i = i + 1) begin
                x32 = rx[i*32 +: 32];
                sh  = ra[i*32 +: 5];
                case (ro)
                `RVV_ALU_SLL: y32 = x32 << sh;
                `RVV_ALU_SRL: y32 = x32 >> sh;
                `RVV_ALU_SRA: y32 = $signed(x32) >>> sh;
                `RVV_ALU_ROL: y32 = (x32 << sh) | (x32 >> (32 - sh));
                `RVV_ALU_ROR: y32 = (x32 >> sh) | (x32 << (32 - sh));
                default:      y32 = x32;
                endcase
                ref_shift[i*32 +: 32] = y32;
            end
            default: begin
                x64 = rx;
                sh  = ra[5:0];
                case (ro)
                `RVV_ALU_SLL: y64 = x64 << sh;
                `RVV_ALU_SRL: y64 = x64 >> sh;
                `RVV_ALU_SRA: y64 = $signed(x64) >>> sh;
                `RVV_ALU_ROL: y64 = (x64 << sh) | (x64 >> (64 - sh));
                `RVV_ALU_ROR: y64 = (x64 >> sh) | (x64 << (64 - sh));
                default:      y64 = x64;
                endcase
                ref_shift = y64;
            end
            endcase
        end
    end
endfunction

task check;
    input [127:0] nm;
    begin
        #1;
        if (result !== exp) begin
            $display("FAIL %0s sew=%0d op=%0d src=%h src1=%h got=%h exp=%h",
                     nm, sew, op, src, src1, result, exp);
            errors = errors + 1;
        end
    end
endtask


task check_gs;
    input [127:0] nm;
    integer te, ti;
    integer tw, td;
    reg tg, ts;
    reg [63:0] tb_bits;
    begin
        #1;
        case (sew)
        3'd0: tw = 8;
        3'd1: tw = 16;
        3'd2: tw = 32;
        default: tw = 64;
        endcase
        tb_bits = 64'b0;
        for (te = 0; te < 64 / tw; te = te + 1) begin
            case (tw)
            8:  td = src1[te*8  +: 8]  & 8'h07;
            16: td = src1[te*16 +: 16] & 16'h000f;
            32: td = src1[te*32 +: 32] & 32'h0000_001f;
            default: td = src1[5:0] & 6'h3f;
            endcase
            tg = 1'b0;
            ts = 1'b0;
            for (ti = 0; ti < tw; ti = ti + 1) begin
                if (td != 0 && ti == td - 1) tg = tg | src[te*tw + ti];
                if (td > 1 && ti < td - 1)   ts = ts | src[te*tw + ti];
            end
            tb_bits[te] = tg;
            tb_bits[8 + te] = ts;
        end
        if (guard !== tb_bits[7:0] || sticky !== tb_bits[15:8]) begin
            $display("FAIL %0s guard/sticky sew=%0d op=%0d src=%h shamt=%h got %b/%b exp %b/%b",
                     nm, sew, op, src, src1, guard, sticky,
                     tb_bits[7:0], tb_bits[15:8]);
            errors = errors + 1;
        end
    end
endtask

initial begin
    errors = 0;
    sew = 0; op = `RVV_ALU_SRL; src = 0; src1 = 0; slide_src = 0;

    // directed: zero shift and maximum shift, signed edge values
    for (s = 0; s < 4; s = s + 1) begin
        for (o = 0; o < 5; o = o + 1) begin
            sew = s[2:0];
            op  = (o == 0) ? `RVV_ALU_SLL :
                  (o == 1) ? `RVV_ALU_SRL :
                  (o == 2) ? `RVV_ALU_SRA :
                  (o == 3) ? `RVV_ALU_ROL : `RVV_ALU_ROR;
            src = 64'h8000000000000000;
            src1 = 64'h0;
            exp = ref_shift(sew, op, src, src1);
            check("directed sh=0");
            src1 = (s == 0) ? 64'h0707070707070707 :
                   (s == 1) ? 64'h0F0F0F0F0F0F0F0F :
                   (s == 2) ? 64'h1F1F1F1F1F1F1F1F : 64'h3F3F3F3F3F3F3F3F;
            exp = ref_shift(sew, op, src, src1);
            check("directed sh=max");
        end
    end

    // slide1up/down for each element width
    for (s = 0; s < 4; s = s + 1) begin
        sew = s[2:0];
        src = 64'h0123456789ABCDEF;
        slide_src = 64'hFEDCBA9876543210;
        op = `RVV_ALU_SLIDE1UP;
        exp = ref_shift(sew, op, src, src1);
        check("slide1up");
        op = `RVV_ALU_SLIDE1DOWN;
        exp = ref_shift(sew, op, src, src1);
        check("slide1down");
    end

    // byte shifts, zero and maximum byte count
    sew = 3;
    for (o = 0; o < 2; o = o + 1) begin
        op = o ? `RVV_ALU_BSLL : `RVV_ALU_BSRL;
        src = 64'h0123456789ABCDEF; src1 = 64'h0;
        exp = ref_shift(sew, op, src, src1);
        check("byte sh=0");
        src1 = 64'h7;
        exp = ref_shift(sew, op, src, src1);
        check("byte sh=7");
    end

    // random, all widths and shift ops
    for (s = 0; s < 4; s = s + 1) begin
        for (o = 0; o < 9; o = o + 1) begin
            sew = s[2:0];
            op  = (o == 0) ? `RVV_ALU_SLL :
                  (o == 1) ? `RVV_ALU_SRL :
                  (o == 2) ? `RVV_ALU_SRA :
                  (o == 3) ? `RVV_ALU_ROL :
                  (o == 4) ? `RVV_ALU_ROR :
                  (o == 5) ? `RVV_ALU_BSLL :
                  (o == 6) ? `RVV_ALU_BSRL :
                  (o == 7) ? `RVV_ALU_SLIDE1UP : `RVV_ALU_SLIDE1DOWN;
            for (n = 0; n < 300; n = n + 1) begin
                src  = {$random, $random};
                src1 = {$random, $random};
                slide_src = {$random, $random};
                exp = ref_shift(sew, op, src, src1);
                check("random");
            end
        end
    end

    //------------------------------------------------------------------
    // guard / sticky of the discarded field
    //
    // Independent reference: walk the bits and compare each one against the
    // shift amount directly, rather than reproducing the one-hot mask the
    // RTL builds.  If the RTL's packed sub or its element gating is wrong,
    // these disagree.
    //------------------------------------------------------------------
    for (s = 0; s < 4; s = s + 1) begin
        for (o = 0; o < 2; o = o + 1) begin
            sew = s[2:0];
            op  = (o == 0) ? `RVV_ALU_SRL : `RVV_ALU_SRA;

            // every shift amount, on a pattern with all three cases of a
            // discarded field: no ones, some ones, all ones
            for (n = 0; n < 64; n = n + 1) begin
                case (sew)
                3'd0: src1 = {8{n[2:0]}};
                3'd1: src1 = {4{n[3:0]}};
                3'd2: src1 = {2{n[4:0]}};
                default: src1 = {64{n[5:0]}};
                endcase
                // amount above the element width must not reach the guard
                case (sew)
                3'd0: src = 64'hA5A5_5A5A_0F0F_F0F0;
                3'd1: src = 64'h8001_7FFE_00FF_FF00;
                3'd2: src = 64'h8000_0001_7FFF_FFFE;
                default: src = 64'h8000_0000_0000_0001;
                endcase
                check_gs("directed");
                src = 64'hFFFF_FFFF_FFFF_FFFF;
                check_gs("all ones");
                src = 64'h0000_0000_0000_0000;
                check_gs("all zeros");
            end

            for (n = 0; n < 2000; n = n + 1) begin
                src    = {$random, $random};
                src1   = {$random, $random};
                check_gs("random");
            end
        end
    end

    // A left shift or an unrelated op must not claim any discarded bits.
    sew = 3'd2; op = `RVV_ALU_SLL; src = 64'hFFFF_FFFF_FFFF_FFFF; src1 = 64'h2;
    #1;
    if (guard !== 8'b0 || sticky !== 8'b0) begin
        $display("FAIL left shift reported discarded bits g=%b s=%b", guard, sticky);
        errors = errors + 1;
    end

    if (errors == 0) $display("PASS: aq_rvv_shifter (P2b segmented barrel)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

endmodule
