//======================================================================
// aq_rvv_math_rf.v -- P2u four-bank Unified Math RF
//
// Four independent 64-bit banks, each with one read and one write port
// per cycle.  FPR and VRF occupy disjoint rows of the same banks; the
// architectural address map is in aq_rvv_math_rf_map.  The read side is
// combinational; the write side is synchronous and has no reset because
// architectural FPR/VRF state has no defined reset value.
//
// Multiple operands that land in the same bank must be serialized by the
// operand collector; this module deliberately exposes one read request
// per bank, not a global 3R1W port.
//======================================================================
module aq_rvv_math_rf #(
    parameter VLEN   = 128,
    parameter NBEATS = VLEN / 64,
    parameter ROWS   = 8 + 8 * NBEATS,
    parameter ROW_W  = 6
)(
    input                 rvv_clk,
    input      [3:0]      rd_en,
    input      [4*ROW_W-1:0] rd_row,
    output     [255:0]    rd_data,
    input      [3:0]      we,
    input      [4*ROW_W-1:0] wr_row,
    input      [255:0]    wr_data
);
    reg [63:0] bank0 [0:ROWS-1];
    reg [63:0] bank1 [0:ROWS-1];
    reg [63:0] bank2 [0:ROWS-1];
    reg [63:0] bank3 [0:ROWS-1];

    assign rd_data[0*64 +: 64] = rd_en[0] ? bank0[rd_row[0*ROW_W +: ROW_W]] : 64'b0;
    assign rd_data[1*64 +: 64] = rd_en[1] ? bank1[rd_row[1*ROW_W +: ROW_W]] : 64'b0;
    assign rd_data[2*64 +: 64] = rd_en[2] ? bank2[rd_row[2*ROW_W +: ROW_W]] : 64'b0;
    assign rd_data[3*64 +: 64] = rd_en[3] ? bank3[rd_row[3*ROW_W +: ROW_W]] : 64'b0;

    always @(posedge rvv_clk) begin
        if (we[0]) bank0[wr_row[0*ROW_W +: ROW_W]] <= wr_data[0*64 +: 64];
        if (we[1]) bank1[wr_row[1*ROW_W +: ROW_W]] <= wr_data[1*64 +: 64];
        if (we[2]) bank2[wr_row[2*ROW_W +: ROW_W]] <= wr_data[2*64 +: 64];
        if (we[3]) bank3[wr_row[3*ROW_W +: ROW_W]] <= wr_data[3*64 +: 64];
    end
endmodule
