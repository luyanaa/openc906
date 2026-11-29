//======================================================================
// aq_rvv_lane.v -- one 64-bit RVV integer lane
//
// The lane performs the element-wise operation for SEW = 8/16/32/64.
// A 64-bit lane holds 8/4/2/1 elements; carries/borrows are contained
// inside each element (the per-SEW split adders), so e8/e16/e32
// arithmetic never leaks into the next element.
//
// The module is combinational and contains no vector state.  To build a
// 2x/4x-throughput datapath, instantiate LANES copies through
// aq_rvv_alu; the operation encoding and SEW semantics are unchanged.
//
// P1 covers add/sub/logic/compare/min/max/merge/move/shifts.  Saturating
// arithmetic, multiply/divide and narrowing are P2 and will extend the
// op code without changing this interface.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_lane(
    input  [2:0]  sew,          // 0=e8, 1=e16, 2=e32, 3=e64
    input  [4:0]  op,
    input  [63:0] src0,
    input  [63:0] src1,
    input  [63:0] src2,         // vd: merge/accumulator input
    input  [7:0]  mask,         // one active bit per element
    output reg [63:0] result,
    output reg [7:0]  cmp_mask, // compare result, one bit per element
    output reg        sat       // reserved for P2 saturating ops
);
    integer i;
    // Element-width temporaries: an assignment to a narrow part-select of
    // a 64-bit reg is context-expanded by some simulators/synthesizers, so
    // force the per-element arithmetic through a true element-width reg.
    reg [7:0]  t8;
    reg [15:0] t16;
    reg [31:0] t32;

    always @(*) begin
        result   = 64'b0;
        cmp_mask = 8'b0;
        sat      = 1'b0;

        case (op)
        //--------------------------------------------------------------
        // add / subtract: one adder per element, no inter-element carry
        //--------------------------------------------------------------
        `RVV_ALU_ADD: begin
            case (sew)
            3'd0: for (i = 0; i < 8; i = i + 1) begin
                t8 = src0[i*8 +: 8] + src1[i*8 +: 8];
                result[i*8 +: 8] = t8;
            end
            3'd1: for (i = 0; i < 4; i = i + 1) begin
                t16 = src0[i*16 +: 16] + src1[i*16 +: 16];
                result[i*16 +: 16] = t16;
            end
            3'd2: for (i = 0; i < 2; i = i + 1) begin
                t32 = src0[i*32 +: 32] + src1[i*32 +: 32];
                result[i*32 +: 32] = t32;
            end
            default:
                result = src0 + src1;
            endcase
        end
        `RVV_ALU_SUB: begin
            case (sew)
            3'd0: for (i = 0; i < 8; i = i + 1) begin
                t8 = src0[i*8 +: 8] - src1[i*8 +: 8];
                result[i*8 +: 8] = t8;
            end
            3'd1: for (i = 0; i < 4; i = i + 1) begin
                t16 = src0[i*16 +: 16] - src1[i*16 +: 16];
                result[i*16 +: 16] = t16;
            end
            3'd2: for (i = 0; i < 2; i = i + 1) begin
                t32 = src0[i*32 +: 32] - src1[i*32 +: 32];
                result[i*32 +: 32] = t32;
            end
            default:
                result = src0 - src1;
            endcase
        end
        //--------------------------------------------------------------
        // bitwise
        //--------------------------------------------------------------
        `RVV_ALU_AND: result = src0 & src1;
        `RVV_ALU_OR:  result = src0 | src1;
        `RVV_ALU_XOR: result = src0 ^ src1;
        //--------------------------------------------------------------
        // shifts: the amount is the low bits of each element
        //--------------------------------------------------------------
        `RVV_ALU_SLL: begin
            case (sew)
            3'd0: for (i = 0; i < 8; i = i + 1) begin
                t8 = src0[i*8 +: 8] << src1[i*8 +: 3];
                result[i*8 +: 8] = t8;
            end
            3'd1: for (i = 0; i < 4; i = i + 1) begin
                t16 = src0[i*16 +: 16] << src1[i*16 +: 4];
                result[i*16 +: 16] = t16;
            end
            3'd2: for (i = 0; i < 2; i = i + 1) begin
                t32 = src0[i*32 +: 32] << src1[i*32 +: 5];
                result[i*32 +: 32] = t32;
            end
            default:
                result = src0 << src1[5:0];
            endcase
        end
        `RVV_ALU_SRL: begin
            case (sew)
            3'd0: for (i = 0; i < 8; i = i + 1) begin
                t8 = src0[i*8 +: 8] >> src1[i*8 +: 3];
                result[i*8 +: 8] = t8;
            end
            3'd1: for (i = 0; i < 4; i = i + 1) begin
                t16 = src0[i*16 +: 16] >> src1[i*16 +: 4];
                result[i*16 +: 16] = t16;
            end
            3'd2: for (i = 0; i < 2; i = i + 1) begin
                t32 = src0[i*32 +: 32] >> src1[i*32 +: 5];
                result[i*32 +: 32] = t32;
            end
            default:
                result = src0 >> src1[5:0];
            endcase
        end
        `RVV_ALU_SRA: begin
            case (sew)
            3'd0: for (i = 0; i < 8; i = i + 1) begin
                t8 = $signed(src0[i*8 +: 8]) >>> src1[i*8 +: 3];
                result[i*8 +: 8] = t8;
            end
            3'd1: for (i = 0; i < 4; i = i + 1) begin
                t16 = $signed(src0[i*16 +: 16]) >>> src1[i*16 +: 4];
                result[i*16 +: 16] = t16;
            end
            3'd2: for (i = 0; i < 2; i = i + 1) begin
                t32 = $signed(src0[i*32 +: 32]) >>> src1[i*32 +: 5];
                result[i*32 +: 32] = t32;
            end
            default:
                result = $signed(src0) >>> src1[5:0];
            endcase
        end
        //--------------------------------------------------------------
        // compares: result mask bit per element
        //--------------------------------------------------------------
        `RVV_ALU_SLT: begin
            case (sew)
            3'd0: for (i = 0; i < 8; i = i + 1)
                cmp_mask[i] = $signed(src0[i*8 +: 8]) < $signed(src1[i*8 +: 8]);
            3'd1: for (i = 0; i < 4; i = i + 1)
                cmp_mask[i] = $signed(src0[i*16 +: 16]) < $signed(src1[i*16 +: 16]);
            3'd2: for (i = 0; i < 2; i = i + 1)
                cmp_mask[i] = $signed(src0[i*32 +: 32]) < $signed(src1[i*32 +: 32]);
            default:
                cmp_mask[0] = $signed(src0) < $signed(src1);
            endcase
        end
        `RVV_ALU_SLTU: begin
            case (sew)
            3'd0: for (i = 0; i < 8; i = i + 1)
                cmp_mask[i] = src0[i*8 +: 8] < src1[i*8 +: 8];
            3'd1: for (i = 0; i < 4; i = i + 1)
                cmp_mask[i] = src0[i*16 +: 16] < src1[i*16 +: 16];
            3'd2: for (i = 0; i < 2; i = i + 1)
                cmp_mask[i] = src0[i*32 +: 32] < src1[i*32 +: 32];
            default:
                cmp_mask[0] = src0 < src1;
            endcase
        end
        //--------------------------------------------------------------
        // min / max
        //--------------------------------------------------------------
        `RVV_ALU_MIN, `RVV_ALU_MAX: begin
            case (sew)
            3'd0: for (i = 0; i < 8; i = i + 1)
                result[i*8 +: 8] = (($signed(src0[i*8 +: 8]) < $signed(src1[i*8 +: 8]))
                                     == (op == `RVV_ALU_MIN))
                                   ? src0[i*8 +: 8] : src1[i*8 +: 8];
            3'd1: for (i = 0; i < 4; i = i + 1)
                result[i*16 +: 16] = (($signed(src0[i*16 +: 16]) < $signed(src1[i*16 +: 16]))
                                      == (op == `RVV_ALU_MIN))
                                    ? src0[i*16 +: 16] : src1[i*16 +: 16];
            3'd2: for (i = 0; i < 2; i = i + 1)
                result[i*32 +: 32] = (($signed(src0[i*32 +: 32]) < $signed(src1[i*32 +: 32]))
                                      == (op == `RVV_ALU_MIN))
                                    ? src0[i*32 +: 32] : src1[i*32 +: 32];
            default:
                result = (($signed(src0) < $signed(src1)) == (op == `RVV_ALU_MIN))
                         ? src0 : src1;
            endcase
        end
        `RVV_ALU_MINU, `RVV_ALU_MAXU: begin
            case (sew)
            3'd0: for (i = 0; i < 8; i = i + 1)
                result[i*8 +: 8] = ((src0[i*8 +: 8] < src1[i*8 +: 8])
                                     == (op == `RVV_ALU_MINU))
                                   ? src0[i*8 +: 8] : src1[i*8 +: 8];
            3'd1: for (i = 0; i < 4; i = i + 1)
                result[i*16 +: 16] = ((src0[i*16 +: 16] < src1[i*16 +: 16])
                                      == (op == `RVV_ALU_MINU))
                                    ? src0[i*16 +: 16] : src1[i*16 +: 16];
            3'd2: for (i = 0; i < 2; i = i + 1)
                result[i*32 +: 32] = ((src0[i*32 +: 32] < src1[i*32 +: 32])
                                      == (op == `RVV_ALU_MINU))
                                    ? src0[i*32 +: 32] : src1[i*32 +: 32];
            default:
                result = ((src0 < src1) == (op == `RVV_ALU_MINU)) ? src0 : src1;
            endcase
        end
        //--------------------------------------------------------------
        // merge / move
        //--------------------------------------------------------------
        `RVV_ALU_MERGE: begin
            case (sew)
            3'd0: for (i = 0; i < 8; i = i + 1)
                result[i*8 +: 8] = mask[i] ? src1[i*8 +: 8] : src2[i*8 +: 8];
            3'd1: for (i = 0; i < 4; i = i + 1)
                result[i*16 +: 16] = mask[i] ? src1[i*16 +: 16] : src2[i*16 +: 16];
            3'd2: for (i = 0; i < 2; i = i + 1)
                result[i*32 +: 32] = mask[i] ? src1[i*32 +: 32] : src2[i*32 +: 32];
            default:
                result = mask[0] ? src1 : src2;
            endcase
        end
        `RVV_ALU_MV: result = src1;
        default: begin
            result   = 64'b0;
            cmp_mask = 8'b0;
        end
        endcase
    end

endmodule
