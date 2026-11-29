//======================================================================
// aq_rvv_vrf.v -- RVV 1.0 vector register file (32 architectural regs)
//
// Physical organization is parameterized:
//
//   LANES=1 : DW=64,  NBANK=2  (VLEN=128 / DLEN=64, two 64-bit beats)
//   LANES=2 : DW=128, NBANK=1  (future 2x-throughput build)
//
// v0 is kept in a separate small array so the normal three read ports do
// not grow a fourth port.  v0 is still a full architectural vector
// register: it is readable/writable through ports 0..2, and the mask
// unit has a dedicated v0 read port.
//
// Reads are combinational; the write is synchronous.  A read of the
// same word written in the same cycle returns the old value.  The IDU
// scoreboard/forwarding is responsible for same-cycle hazards.
//
// The array is intentionally not reset: architectural vector state has
// no defined reset value, and software must initialize it.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_vrf #(
    parameter VLEN       = `RVV_VLEN,
    parameter DLEN       = `RVV_DLEN,
    parameter LANES      = `RVV_LANES,
    parameter VREG_NUM   = `RVV_VREG_NUM,
    parameter VREG_W     = `RVV_VREG_W,
    parameter BANK_SEL_W = `RVV_BANK_SEL_W
)(
    input                       rvv_clk,
    // write port
    input                       we,
    input  [VREG_W-1:0]         waddr,
    input  [BANK_SEL_W-1:0]     wbank,
    input  [DLEN*LANES-1:0]     wdata,
    // normal read ports (vs2 / vs1 / vd-as-source)
    input  [VREG_W-1:0]         raddr0,
    input  [VREG_W-1:0]         raddr1,
    input  [VREG_W-1:0]         raddr2,
    input  [BANK_SEL_W-1:0]     rbank0,
    input  [BANK_SEL_W-1:0]     rbank1,
    input  [BANK_SEL_W-1:0]     rbank2,
    output [DLEN*LANES-1:0]     rdata0,
    output [DLEN*LANES-1:0]     rdata1,
    output [DLEN*LANES-1:0]     rdata2,
    // dedicated v0 mask read port
    input  [BANK_SEL_W-1:0]     mbank,
    output [DLEN*LANES-1:0]     mdata
);
    localparam DW    = DLEN * LANES;
    localparam NBANK = VLEN / DW;
    localparam DEPTH = NBANK * VREG_NUM;

    // Only NBANK is meaningful; the upper bank bits are ignored so a
    // future 4-bank build can reuse the same port width.
    localparam [BANK_SEL_W-1:0] BANK_MASK = NBANK - 1;

    wire [BANK_SEL_W-1:0] wbank_u  = wbank  & BANK_MASK;
    wire [BANK_SEL_W-1:0] rbank0_u = rbank0 & BANK_MASK;
    wire [BANK_SEL_W-1:0] rbank1_u = rbank1 & BANK_MASK;
    wire [BANK_SEL_W-1:0] rbank2_u = rbank2 & BANK_MASK;
    wire [BANK_SEL_W-1:0] mbank_u  = mbank  & BANK_MASK;

    wire [BANK_SEL_W+VREG_W-1:0] widx  = wbank_u  * VREG_NUM + waddr;
    wire [BANK_SEL_W+VREG_W-1:0] ridx0 = rbank0_u * VREG_NUM + raddr0;
    wire [BANK_SEL_W+VREG_W-1:0] ridx1 = rbank1_u * VREG_NUM + raddr1;
    wire [BANK_SEL_W+VREG_W-1:0] ridx2 = rbank2_u * VREG_NUM + raddr2;

    // v1..v31 (v0 has its own array)
    reg [DW-1:0] mem [0:DEPTH-1];
    // v0, one word per bank
    reg [DW-1:0] v0_mem [0:NBANK-1];

    assign rdata0 = (raddr0 == {VREG_W{1'b0}}) ? v0_mem[rbank0_u] : mem[ridx0];
    assign rdata1 = (raddr1 == {VREG_W{1'b0}}) ? v0_mem[rbank1_u] : mem[ridx1];
    assign rdata2 = (raddr2 == {VREG_W{1'b0}}) ? v0_mem[rbank2_u] : mem[ridx2];
    assign mdata  = v0_mem[mbank_u];

    always @(posedge rvv_clk) begin
        if (we) begin
            if (waddr == {VREG_W{1'b0}})
                v0_mem[wbank_u] <= wdata;
            else
                mem[widx] <= wdata;
        end
    end

endmodule
