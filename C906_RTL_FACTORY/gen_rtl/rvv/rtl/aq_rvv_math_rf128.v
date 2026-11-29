//======================================================================
// aq_rvv_math_rf128.v -- P2u-3 four-bank 128-bit-word Unified Math RF
//
// Four independent 128-bit banks, one read and one write per bank.  The
// row/bank map is shared with aq_rvv_math_rf_map, with NBEATS = VLEN/128:
// one 128-bit beat per register for VLEN=128 and two for VLEN=256.
// FPR and VRF keep disjoint rows; an FPR value occupies the low 64 bits of
// its 128-bit word.  FPR NaN-boxing and vector tail/mask policy stay with
// the consumers.
//
// 128-bit words reduce the RF row count and read-port bank count relative
// to the 64-bit-word RF3 for a VLEN=128 vector beat, at the cost of a 2x
// bank data path.  This is a structural model; no SRAM macro/PPA claim is
// made from it.
//======================================================================
module aq_rvv_math_rf128 #(
    parameter VLEN   = 128,
    parameter NBEATS = VLEN / 128,
    parameter ROWS   = 8 + 8 * NBEATS,
    parameter ROW_W  = 6
)(
    input                    rvv_clk,
    input      [3:0]         rd_en,
    input      [4*ROW_W-1:0] rd_row,
    output     [511:0]       rd_data,
    input      [3:0]         we,
    input      [4*ROW_W-1:0] wr_row,
    input      [511:0]       wr_data
);
    reg [127:0] bank0 [0:ROWS-1];
    reg [127:0] bank1 [0:ROWS-1];
    reg [127:0] bank2 [0:ROWS-1];
    reg [127:0] bank3 [0:ROWS-1];

    assign rd_data[0*128 +: 128] = rd_en[0] ? bank0[rd_row[0*ROW_W +: ROW_W]] : 128'b0;
    assign rd_data[1*128 +: 128] = rd_en[1] ? bank1[rd_row[1*ROW_W +: ROW_W]] : 128'b0;
    assign rd_data[2*128 +: 128] = rd_en[2] ? bank2[rd_row[2*ROW_W +: ROW_W]] : 128'b0;
    assign rd_data[3*128 +: 128] = rd_en[3] ? bank3[rd_row[3*ROW_W +: ROW_W]] : 128'b0;

    always @(posedge rvv_clk) begin
        if (we[0]) bank0[wr_row[0*ROW_W +: ROW_W]] <= wr_data[0*128 +: 128];
        if (we[1]) bank1[wr_row[1*ROW_W +: ROW_W]] <= wr_data[1*128 +: 128];
        if (we[2]) bank2[wr_row[2*ROW_W +: ROW_W]] <= wr_data[2*128 +: 128];
        if (we[3]) bank3[wr_row[3*ROW_W +: ROW_W]] <= wr_data[3*128 +: 128];
    end
endmodule
