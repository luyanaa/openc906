//======================================================================
// aq_rvv_lzc.v -- P2v-2 shared leading zero/one count
//
// Per-element leading count for SEW 8/16/32/64 (Zvbb vclz/vcpop domain
// and FP normalization), plus a full 64-bit count for FP significands.
// mode=0 counts leading zeros, mode=1 counts leading ones.
//======================================================================
module aq_rvv_lzc(
    input  [63:0] src,
    input  [2:0]  sew,
    input         mode,
    output reg [63:0] counts,
    output reg [6:0]  count64
);
    integer i;
    reg found;

    function [3:0] cnt8;
        input [7:0] x;
        input       m;
        integer j;
        reg f;
        begin
            cnt8 = 4'd0; f = 1'b0;
            for (j = 7; j >= 0; j = j - 1)
                if (!f) begin
                    if (x[j] == m) cnt8 = cnt8 + 4'd1;
                    else f = 1'b1;
                end
        end
    endfunction

    function [4:0] cnt16;
        input [15:0] x;
        input        m;
        integer j;
        reg f;
        begin
            cnt16 = 5'd0; f = 1'b0;
            for (j = 15; j >= 0; j = j - 1)
                if (!f) begin
                    if (x[j] == m) cnt16 = cnt16 + 5'd1;
                    else f = 1'b1;
                end
        end
    endfunction

    function [5:0] cnt32;
        input [31:0] x;
        input        m;
        integer j;
        reg f;
        begin
            cnt32 = 6'd0; f = 1'b0;
            for (j = 31; j >= 0; j = j - 1)
                if (!f) begin
                    if (x[j] == m) cnt32 = cnt32 + 6'd1;
                    else f = 1'b1;
                end
        end
    endfunction

    function [6:0] cnt64;
        input [63:0] x;
        input        m;
        integer j;
        reg f;
        begin
            cnt64 = 7'd0; f = 1'b0;
            for (j = 63; j >= 0; j = j - 1)
                if (!f) begin
                    if (x[j] == m) cnt64 = cnt64 + 7'd1;
                    else f = 1'b1;
                end
        end
    endfunction

    always @(*) begin
        counts = 64'b0;
        case (sew)
        3'd0: for (i = 0; i < 8; i = i + 1)
            counts[8*i +: 8] = {4'b0, cnt8(src[8*i +: 8], mode)};
        3'd1: for (i = 0; i < 4; i = i + 1)
            counts[16*i +: 16] = {11'b0, cnt16(src[16*i +: 16], mode)};
        3'd2: for (i = 0; i < 2; i = i + 1)
            counts[32*i +: 32] = {26'b0, cnt32(src[32*i +: 32], mode)};
        default:
            counts[63:0] = {57'b0, cnt64(src, mode)};
        endcase
        count64 = cnt64(src, mode);
    end
endmodule
