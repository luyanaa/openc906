//======================================================================
// aq_rvv_shifter.v -- P2b segmented barrel shifter
//
// One 64-bit right barrel (six 1/2/4/8/16/32 stages) is shared by all
// element widths.  Left shifts and rotates are the same right barrel run
// on per-element bit-reversed data, then reversed back:
//
//   SLL(x,n) = rev(SRL(rev(x),n))
//   ROL(x,n) = rev(ROR(rev(x),n))
//
// SRA uses the per-element sign fill.  ROR wraps the low S bits of each
// stage.  BSLL/BSRL are whole-vector byte-granular shifts (zero fill).
//
// Physical widths are 8x8, 4x16, 2x32, 1x64 for the 64-bit lane; the
// per-element shift amount is the low log2(SEW) bits of each element in
// src1.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_shifter(
    input  [2:0]  sew,       // 0=e8, 1=e16, 2=e32, 3=e64
    input  [4:0]  op,        // SLL/SRL/SRA/ROL/ROR/BSLL/BSRL
    input  [63:0] src,
    input  [63:0] src1,      // per-element shift amounts
    input  [63:0] slide_src, // neighbor element for slide1up/down
    output reg [63:0] result,
    // Discarded field of a right shift, one bit per element.  The shifter is
    // the only block that knows which bits a shift threw away, so it also owns
    // the guard and sticky bits the rounding decision needs; rebuilding that
    // selection in the lane duplicated the shifter's work with a second set of
    // variable bit selects.
    output reg [7:0]  guard,  // X[d-1]
    output reg [7:0]  sticky  // |X[d-2:0]
);

    function [7:0] rev8;
        input [7:0] x;
        integer i;
        begin
            for (i = 0; i < 8; i = i + 1) rev8[i] = x[7-i];
        end
    endfunction

    function [15:0] rev16;
        input [15:0] x;
        integer i;
        begin
            for (i = 0; i < 16; i = i + 1) rev16[i] = x[15-i];
        end
    endfunction

    function [31:0] rev32;
        input [31:0] x;
        integer i;
        begin
            for (i = 0; i < 32; i = i + 1) rev32[i] = x[31-i];
        end
    endfunction

    function [63:0] rev64;
        input [63:0] x;
        integer i;
        begin
            for (i = 0; i < 64; i = i + 1) rev64[i] = x[63-i];
        end
    endfunction

    function [63:0] rev_elem;
        input [63:0] x;
        input [2:0]  s;
        integer e;
        begin
            rev_elem = 64'b0;
            case (s)
            3'd0: for (e = 0; e < 8; e = e + 1) rev_elem[e*8  +: 8]  = rev8 (x[e*8  +: 8]);
            3'd1: for (e = 0; e < 4; e = e + 1) rev_elem[e*16 +: 16] = rev16(x[e*16 +: 16]);
            3'd2: for (e = 0; e < 2; e = e + 1) rev_elem[e*32 +: 32] = rev32(x[e*32 +: 32]);
            default: rev_elem = rev64(x);
            endcase
        end
    endfunction

    wire is_byte = (op == `RVV_ALU_BSLL) || (op == `RVV_ALU_BSRL);
    wire is_rev  = (op == `RVV_ALU_SLL)  || (op == `RVV_ALU_ROL)  ||
                   (op == `RVV_ALU_BSLL);

    wire [63:0] rev_in  = is_byte ? rev64(src) : rev_elem(src, sew);
    wire [63:0] core_in = is_rev ? rev_in : src;

    wire [2:0] core_sew = is_byte ? 3'd3 : sew;

    // A byte shift amount is in bytes; convert it to a bit position.
    wire [63:0] core_shamt = is_byte ? {58'b0, src1[2:0], 3'b0} : src1;

    wire [1:0] core_mode = (op == `RVV_ALU_SRA) ? 2'd1 :
                           ((op == `RVV_ALU_ROL) || (op == `RVV_ALU_ROR)) ? 2'd2 :
                           2'd0;

    wire [63:0] s0, s1, s2, s3, s4, s5;
    aq_rvv_sh_stage #(.K(0)) u_stage0(.data(core_in), .shamt(core_shamt), .sew(core_sew), .mode(core_mode), .out(s0));
    aq_rvv_sh_stage #(.K(1)) u_stage1(.data(s0),      .shamt(core_shamt), .sew(core_sew), .mode(core_mode), .out(s1));
    aq_rvv_sh_stage #(.K(2)) u_stage2(.data(s1),      .shamt(core_shamt), .sew(core_sew), .mode(core_mode), .out(s2));
    aq_rvv_sh_stage #(.K(3)) u_stage3(.data(s2),      .shamt(core_shamt), .sew(core_sew), .mode(core_mode), .out(s3));
    aq_rvv_sh_stage #(.K(4)) u_stage4(.data(s3),      .shamt(core_shamt), .sew(core_sew), .mode(core_mode), .out(s4));
    aq_rvv_sh_stage #(.K(5)) u_stage5(.data(s4),      .shamt(core_shamt), .sew(core_sew), .mode(core_mode), .out(s5));

    wire [63:0] rev_out = is_byte ? rev64(s5) : rev_elem(s5, sew);

    //------------------------------------------------------------------
    // Discarded bits of a right shift: G = X[d-1], S = |X[d-2:0]
    //
    // The shifter is the only block that knows which bits a shift threw
    // away, so it also owns the guard and sticky the rounding decision
    // needs; the lane no longer rebuilds that selection a second time.
    //
    // The direct formulation is kept on purpose.  A one-hot decode of the
    // guard position, which looks tidier, measured 441 LUT4 here against
    // about a third of that for this form, because the dynamic index and the
    // short compare-and-OR chains are cheaper than 64 decoders plus a
    // subtract plus two reduction trees.
    //------------------------------------------------------------------
    integer ge, gi;
    reg [6:0] gd;
    wire is_rshift = (op == `RVV_ALU_SRL) || (op == `RVV_ALU_SRA);

    always @(*) begin
        guard  = 8'b0;
        sticky = 8'b0;
        if (is_rshift) begin
            case (sew)
            3'd0: for (ge = 0; ge < 8; ge = ge + 1) begin
                gd = {4'b0, src1[ge*8 +: 8] & 8'h07};
                if (gd != 0) begin
                    guard[ge] = src[ge*8 + gd - 1];
                    for (gi = 0; gi < 7; gi = gi + 1)
                        if (gi < gd - 1) sticky[ge] = sticky[ge] | src[ge*8 + gi];
                end
            end
            3'd1: for (ge = 0; ge < 4; ge = ge + 1) begin
                gd = {3'b0, src1[ge*16 +: 16] & 16'h000f};
                if (gd != 0) begin
                    guard[ge] = src[ge*16 + gd - 1];
                    for (gi = 0; gi < 15; gi = gi + 1)
                        if (gi < gd - 1) sticky[ge] = sticky[ge] | src[ge*16 + gi];
                end
            end
            3'd2: for (ge = 0; ge < 2; ge = ge + 1) begin
                gd = {2'b0, src1[ge*32 +: 32] & 32'h0000001f};
                if (gd != 0) begin
                    guard[ge] = src[ge*32 + gd - 1];
                    for (gi = 0; gi < 31; gi = gi + 1)
                        if (gi < gd - 1) sticky[ge] = sticky[ge] | src[ge*32 + gi];
                end
            end
            default: begin
                gd = src1[5:0] & 6'h3f;
                if (gd != 0) begin
                    guard[0] = src[gd - 1];
                    for (gi = 0; gi < 63; gi = gi + 1)
                        if (gi < gd - 1) sticky[0] = sticky[0] | src[gi];
                end
            end
            endcase
        end
    end

    always @* begin
        case (op)
        `RVV_ALU_SLL, `RVV_ALU_ROL, `RVV_ALU_BSLL: result = rev_out;
        `RVV_ALU_SRL, `RVV_ALU_SRA, `RVV_ALU_ROR,
        `RVV_ALU_BSRL:                             result = s5;
        `RVV_ALU_SLIDE1UP: begin
            case (sew)
            3'd0: result = {src[55:0], slide_src[7:0]};
            3'd1: result = {src[47:0], slide_src[15:0]};
            3'd2: result = {src[31:0], slide_src[31:0]};
            default: result = slide_src;
            endcase
        end
        `RVV_ALU_SLIDE1DOWN: begin
            case (sew)
            3'd0: result = {slide_src[7:0], src[63:8]};
            3'd1: result = {slide_src[15:0], src[63:16]};
            3'd2: result = {slide_src[31:0], src[63:32]};
            default: result = slide_src;
            endcase
        end
        default:                                   result = src;
        endcase
    end
endmodule
