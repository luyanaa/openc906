//======================================================================
// aq_rvv_res_table.v -- P2v resource reservation table
//
// Single-issue/in-order does not mean one instruction is active.  FP
// pipelines, FMA and iterative units can overlap.  This table reserves
// fixed-latency resources per future cycle:
//
//   need bit [r*STAGES + s] = resource r is used in s cycles from now
//   busy bit [r*STAGES + s] = resource r is already reserved s cycles out
//
// issue_ok requires no overlap in any future cycle.  The table shifts
// one stage every cycle.  Multi-cycle/backpressured units (DIV/SQRT,
// RVV beats) must additionally hold block until their own ready.
//======================================================================
module aq_rvv_res_table #(
    parameter STAGES = 6,
    parameter RES    = 8
)(
    input                       rvv_clk,
    input                       cpurst_b,
    input                       flush,
    input                       issue_valid,
    input                       block,
    input  [RES*STAGES-1:0]     need,
    output reg                  issue_ok
);
    reg [RES*STAGES-1:0] busy;
    reg [RES*STAGES-1:0] shifted;

    integer r, s;

    always @(busy) begin
        shifted   = {RES*STAGES{1'b0}};
        for (r = 0; r < RES; r = r + 1) begin
            for (s = 0; s < STAGES-1; s = s + 1) begin
                shifted[r*STAGES + s]   = busy[r*STAGES + s + 1];
            end
        end
    end

    always @(block or shifted or need) begin
        issue_ok = !block;
        for (r = 0; r < RES; r = r + 1)
            if (|(shifted[r*STAGES +: STAGES] & need[r*STAGES +: STAGES]))
                issue_ok = 1'b0;
    end

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b)
            busy <= {RES*STAGES{1'b0}};
        else if (flush)
            busy <= {RES*STAGES{1'b0}};
        else
            busy <= shifted | ((issue_valid && issue_ok) ? need : {RES*STAGES{1'b0}});
    end
endmodule
