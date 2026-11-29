//======================================================================
// aq_rvv_res_profile.v -- P2v fixed-latency resource profiles
//
// Resource indices: 0 adder, 1 shifter, 2 multiplier, 3 assembly,
// 4 lzc, 5 rounder, 6 writeback, 7 wide FP alignment/accumulation.
// The profiles are the first scheduling contract for Deep Fusion B;
// the FP data paths themselves are P2v-2/3/4.
//======================================================================
module aq_rvv_res_profile #(
    parameter STAGES = 6,
    parameter RES    = 8
)(
    input  [3:0]             op_class,
    output reg [RES*STAGES-1:0] need
);
    localparam [3:0] C_INT_ADD  = 4'd0,
                     C_INT_SHIFT= 4'd1,
                     C_AVG      = 4'd2,
                     C_FP_ADD   = 4'd3,
                     C_FP_MUL   = 4'd4,
                     C_FP_FMA   = 4'd5,
                     C_INT_DIV  = 4'd6;

    always @(*) begin
        need = {RES*STAGES{1'b0}};
        case (op_class)
        C_INT_ADD: begin
            need[0*STAGES + 0] = 1'b1;  // adder
            need[6*STAGES + 0] = 1'b1;  // writeback
        end
        C_INT_SHIFT: begin
            need[1*STAGES + 0] = 1'b1;  // shifter
            need[6*STAGES + 0] = 1'b1;
        end
        C_AVG: begin
            need[0*STAGES + 0] = 1'b1;  // adder
            need[5*STAGES + 1] = 1'b1;  // rounder
            need[6*STAGES + 1] = 1'b1;
        end
        C_FP_ADD: begin
            need[1*STAGES + 0] = 1'b1;  // align: shifter
            need[0*STAGES + 1] = 1'b1;  // significand add: adder
            need[4*STAGES + 2] = 1'b1;  // LZC
            need[1*STAGES + 2] = 1'b1;  // normalize: shifter
            need[5*STAGES + 3] = 1'b1;  // round
            need[6*STAGES + 3] = 1'b1;  // writeback
        end
        C_FP_MUL: begin
            need[2*STAGES + 0] = 1'b1;  // multiplier
            need[3*STAGES + 1] = 1'b1;  // product assembly
            need[4*STAGES + 2] = 1'b1;  // LZC
            need[1*STAGES + 2] = 1'b1;  // normalize
            need[5*STAGES + 3] = 1'b1;
            need[6*STAGES + 3] = 1'b1;
        end
        C_FP_FMA: begin
            need[2*STAGES + 0] = 1'b1;  // multiply
            need[1*STAGES + 0] = 1'b1;  // align C
            need[3*STAGES + 1] = 1'b1;  // assembly
            need[7*STAGES + 2] = 1'b1;  // wide accumulate (dedicated)
            need[4*STAGES + 3] = 1'b1;  // LZC
            need[1*STAGES + 3] = 1'b1;  // normalize
            need[5*STAGES + 3] = 1'b1;
            need[6*STAGES + 3] = 1'b1;
        end
        default: ; // C_INT_DIV and unknown: external block/ready interlock
        endcase
    end
endmodule
