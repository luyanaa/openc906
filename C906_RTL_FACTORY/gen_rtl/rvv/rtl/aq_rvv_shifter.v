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
    output reg [63:0] result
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
