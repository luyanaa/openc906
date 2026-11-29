//======================================================================
// aq_rvv_v0_shadow.v -- P2u-2 dedicated v0 mask shadow
//
// v0 stays architecturally part of the VRF, but the mask unit gets a
// dedicated read port backed by this shadow.  The write snoop follows the
// unified writeback of v0 (one 64-bit beat per cycle); the shadow has no
// reset because architectural vector state has no defined reset value.
//======================================================================
module aq_rvv_v0_shadow #(
    parameter NBEATS = 2,
    parameter DW     = 64,
    parameter BEAT_W = 1
)(
    input              rvv_clk,
    input              we,
    input  [BEAT_W-1:0] wr_beat,
    input  [DW-1:0]    wr_data,
    input  [BEAT_W-1:0] rd_beat,
    output [DW-1:0]    rd_data
);
    reg [DW-1:0] v0 [0:NBEATS-1];
    assign rd_data = v0[rd_beat[BEAT_W-1:0]];
    always @(posedge rvv_clk) begin
        if (we) v0[wr_beat[BEAT_W-1:0]] <= wr_data;
    end
endmodule
