//======================================================================
// aq_rvv_mem_unit.v -- R2 unit-stride vector load/store (first slice)
//
// Supports unit-stride vle32.v / vse32.v, LMUL=1, unmasked, with the
// architectural VL/VSTART supplied by CP0.  Data is exchanged with the
// vector math RF through the existing ext_* port of aq_rvv_p2g_core_if.
// The memory side is a simple 64-bit synchronous port; the SoC test
// memory attaches to aq_core.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_mem_unit(
    input             rvv_clk,
    input             cpurst_b,
    input             flush,
    input             issue,
    input      [31:0] inst,
    input      [63:0] base,
    input      [7:0]  vl,
    input      [6:0]  vstart,
    input      [2:0]  sew,
    input      [2:0]  vlmul,
    output reg        busy,
    output reg        done,
    output reg        trap,
    // RF ext port (same timing as aq_rvv_math_engine ext_*)
    output reg [3:0]  rf_we,
    output reg [23:0] rf_wr_row,
    output reg [255:0] rf_wr_data,
    output reg [3:0]  rf_rd_en,
    output reg [23:0] rf_rd_row,
    input      [255:0] rf_rd_data,
    // simple vector memory port
    output reg        mem_req,
    output reg        mem_we,
    output reg [39:0] mem_addr,
    output reg [63:0] mem_wdata,
    output reg [7:0]  mem_wstrb,
    input             mem_ready,
    input      [63:0] mem_rdata,
    input             mem_rvalid
);
    localparam S_IDLE = 3'd0, S_REQ = 3'd1, S_WAIT = 3'd2,
               S_RFWR = 3'd3, S_DONE = 3'd4, S_RFRD = 3'd5,
               S_WRREQ = 3'd6;

    reg [2:0]  state;
    reg        store;
    reg [4:0]  vreg;
    reg [63:0] base_r;
    reg [7:0]  vl_r;
    reg [6:0]  vstart_r;
    reg [2:0]  beat;
    reg [2:0]  nbeats;
    reg [63:0] store_data;

    wire [1:0] bank;
    wire [5:0] row;
    wire [23:0] row_shift = {{18{1'b0}}, row} << (bank * 6);
    wire [4:0] vd = inst[11:7];
    wire       is_store = (inst[6:0] == 7'b0100111);
    wire       is_load  = (inst[6:0] == 7'b0000111);
    wire       width32  = (inst[14:12] == 3'b110);

    aq_rvv_math_rf_map #(.VLEN(128), .NBEATS(2), .ROW_W(6)) map(
        .is_fp(1'b0), .reg_id(vreg), .beat(beat[1:0]),
        .bank(bank), .row(row));


    task set_idle;
        begin
            state <= S_IDLE;
            busy  <= 1'b0;
            mem_req <= 1'b0;
            rf_we <= 4'b0;
            rf_rd_en <= 4'b0;
        end
    endtask

    always @(posedge rvv_clk or negedge cpurst_b)
    begin
        if (!cpurst_b) begin
            state <= S_IDLE;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0;
            store <= 1'b0; vreg <= 5'b0; base_r <= 64'b0; vl_r <= 8'b0;
            vstart_r <= 7'b0; beat <= 3'b0; nbeats <= 3'b0;
            mem_req <= 1'b0; mem_we <= 1'b0; mem_addr <= 40'b0;
            mem_wdata <= 64'b0; mem_wstrb <= 8'b0;
            rf_we <= 4'b0; rf_wr_row <= 24'b0; rf_wr_data <= 256'b0;
            rf_rd_en <= 4'b0; rf_rd_row <= 24'b0;
        end
        else if (flush) begin
            state <= S_IDLE;
            busy <= 1'b0; done <= 1'b0;
            mem_req <= 1'b0; mem_we <= 1'b0;
            rf_we <= 4'b0; rf_rd_en <= 4'b0;
        end
        else begin
            done <= 1'b0;
            trap <= 1'b0;
            mem_req <= 1'b0;
            mem_we  <= 1'b0;
            rf_we   <= 4'b0;
            rf_rd_en<= 4'b0;
            case (state)
            S_IDLE: begin
                busy <= 1'b0;
                if (issue) begin
                    if (!width32 || sew != 3'd2 || vlmul != 3'd0 ||
                        !(is_load || is_store)) begin
                        trap <= 1'b1;
                        busy <= 1'b0;
                    end
                    else begin
                        store <= is_store;
                        vreg  <= inst[11:7];
                        base_r <= base;
                        vl_r <= vl;
                        vstart_r <= vstart;
                        beat <= 3'b0;
                        nbeats <= ((vl - {1'b0,vstart}) + 1) >> 1;
                        busy <= 1'b1;
                        if (vl == 0 || vstart >= vl) begin
                            state <= S_DONE;
                        end
                        else begin
                            state <= S_REQ;
                        end
                    end
                end
            end
            S_REQ: begin
                if (beat >= nbeats) begin
                    state <= S_DONE;
                end
                else if (store) begin
                    rf_rd_en  <= (4'b0001 << bank);
                    rf_rd_row <= row_shift;
                    state     <= S_RFRD;
                end
                else begin
                    mem_addr <= base_r + ({{33{1'b0}}, vstart_r} << 2)
                                + ({{37{1'b0}}, beat} << 3);
                    mem_req  <= 1'b1;
                    mem_we   <= 1'b0;
                    state    <= S_WAIT;
                end
            end
            S_RFRD: begin
                store_data <= rf_rd_data[bank*64 +: 64];
                state <= S_WRREQ;
            end
            S_WRREQ: begin
                mem_addr  <= base_r + ({{33{1'b0}}, vstart_r} << 2)
                             + ({{37{1'b0}}, beat} << 3);
                mem_wdata <= store_data;
                mem_wstrb <= 8'hff;
                mem_req   <= 1'b1;
                mem_we    <= 1'b1;
                state     <= S_WAIT;
            end
            S_WAIT: begin
                if (store) begin
                    mem_req <= 1'b1;
                    mem_we  <= 1'b1;
                    if (mem_ready) begin
                        mem_req <= 1'b0;
                        mem_we  <= 1'b0;
                        beat <= beat + 1'b1;
                        state <= S_REQ;
                    end
                end
                else begin
                    mem_req <= 1'b1;
                    if (mem_rvalid) begin
                        mem_req <= 1'b0;
                        rf_we      <= (4'b0001 << bank);
                        rf_wr_row  <= row_shift;
                        rf_wr_data <= {64'b0, mem_rdata} << (bank * 64);
                        beat       <= beat + 1'b1;
                        state      <= S_RFWR;
                    end
                end
            end
            S_RFWR: begin
                state <= S_REQ;
            end
            S_DONE: begin
                done <= 1'b1;
                busy <= 1'b0;
                state <= S_IDLE;
            end
            default: state <= S_IDLE;
            endcase
        end
    end
endmodule
