//======================================================================
// aq_rvv_lsu_rw.v -- one element through the vector RF's external port
//
// Both directions of an RVV element access need the same three things from the
// RF: the doubleword the element lives in, the element cut out of it, and (on
// the way back) that doubleword rewritten with only the loaded bytes replaced.
// aq_rvv_lsu_merge owns where the element lives; this block owns the cycle
// sequence around the port, which is one read followed by at most one write --
// the same shape aq_rvv_mem_unit already uses for its e32 slice
// (rf_rd_en -> register rf_value -> old_beat, aq_rvv_mem_unit.v:109-130).
//
//   IDLE  --req_vld-->  RD:   assert rd_en for rd_reg/rd_bank
//   RD    --1 cycle-->  RESP: the port returns data one cycle after the enable,
//                             as the existing client assumes
//                             store: ele_data = rd_dw >> 8*(off mod 8), done
//                             load : we = 1, wr_dw = merge(rd_dw, ld_data,
//                                                          ld_bytes)
//
// `off = ele * SEW` again, so the element index means the same thing here, in
// aq_rvv_lsu_merge and in aq_rvv_lsu_wdata: an element that is re-executed
// after a fault reads the same doubleword it read before.
//
// The port is one read and one write per element, so a caller that owns it must
// not also let the integer engine read: that arbitration is in aq_core, and this
// block's `busy` is what it has to look at.
//======================================================================
module aq_rvv_lsu_rw(
    input             rvv_clk,
    input             cpurst_b,
    input             flush,
    // the AG's beat data is here.  For a load the merge cannot happen before it
    // arrives: the read is issued when the element starts and the data comes
    // back later, so "read, then merge" cannot be one cycle any more.
    input             ld_vld,
    // one element
    input             req_vld,
    input             req_store,
    input      [1:0]  sew,
    input      [7:0]  ele,
    input      [4:0]  vd,
    // what the LSU returned, for the load direction
    input      [63:0] ld_data,
    input      [7:0]  ld_bytes,
    // RF external port
    output reg        rd_en,
    output     [4:0]  rd_reg,
    output            rd_bank,
    input      [63:0] rd_dw,
    output reg        we,
    output     [4:0]  wr_reg,
    output            wr_bank,
    output     [63:0] wr_dw,
    output     [7:0]  wr_bytes,
    // store data for aq_rvv_lsu_wdata
    output reg [63:0] ele_data,
    output reg        ele_vld,
    // status
    output            busy,
    output reg        done
);
    localparam S_IDLE  = 3'd0, S_RD = 3'd1, S_RESP = 3'd2, S_MERGE = 3'd3,
               S_WR    = 3'd4;

    reg [2:0] state;
    reg       store_r;
    reg [10:0] off_r;       // ele * SEW, latched
    reg [63:0] old_dw;      // the doubleword the read returned
    reg [63:0] wr_dw_r;     // the merged doubleword, held for the write cycle

    wire [10:0] off     = {3'b000, ele} << sew;
    wire [6:0]  reg_off = off[10:4];
    wire [6:0]  reg_off_r = off_r[10:4];

    assign rd_reg  = vd + reg_off[4:0];
    assign rd_bank = off[3];
    assign wr_reg  = vd + reg_off_r[4:0];
    assign wr_bank = off_r[3];
    assign busy    = (state != S_IDLE);

    // The element is right justified in the doubleword once the low three bits
    // of its byte offset are shifted out; e64 fills the bank and shifts by 0.
    wire [63:0] dw_shr = off_r[2:0] == 3'd0 ? rd_dw
                                            : rd_dw >> {off_r[2:0], 3'b000};
    // 1, 3, 0fh, ffh for e8..e64: the element's own bytes, nothing else.
    wire [7:0]  sel      = 8'hff >> (8 - (4'd1 << sew));
    wire [63:0] ele_mask = {56'b0, sel};

    // load: byte-mask merge, exactly the rule the standalone block uses.  It is
    // computed twice, once against the port's data (S_RESP, the beat was already
    // there) and once against the latch (S_MERGE, the beat arrived late), because
    // the merge can only be taken from the beat's data and the read's data at the
    // same time, and those two are not available in the same cycle.
    genvar b;
    generate
        for (b = 0; b < 8; b = b + 1) begin : g_byte
            assign merged_now[b*8 +: 8] = ld_bytes[b] ? ld_data[b*8 +: 8]
                                                      : rd_dw[b*8 +: 8];
            assign merged_late[b*8 +: 8] = ld_bytes[b] ? ld_data[b*8 +: 8]
                                                       : old_dw[b*8 +: 8];
        end
    endgenerate
    wire [63:0] merged_now;
    wire [63:0] merged_late;

    // `we` is registered and this is what the RF reads on that edge, so the data
    // has to be registered in the cycle before.  A combinatorial wr_dw would be
    // one cycle off -- the write would take whatever the port showed later.
    assign wr_dw    = wr_dw_r;
    assign wr_bytes = ld_bytes;

    always @(posedge rvv_clk or negedge cpurst_b)
    begin
        if (!cpurst_b) begin
            state    <= S_IDLE;
            rd_en    <= 1'b0;
            we       <= 1'b0;
            done     <= 1'b0;
            ele_vld  <= 1'b0;
            ele_data <= 64'b0;
            store_r  <= 1'b0;
            off_r    <= 11'b0;
            wr_dw_r  <= 64'b0;
            old_dw   <= 64'b0;
        end
        else if (flush) begin
            state   <= S_IDLE;
            rd_en   <= 1'b0;
            we      <= 1'b0;
            done    <= 1'b0;
            ele_vld <= 1'b0;
        end
        else begin
            rd_en   <= 1'b0;
            we      <= 1'b0;
            ele_vld <= 1'b0;
            done    <= 1'b0;
            case (state)
            S_IDLE: begin
                if (req_vld) begin
                    store_r <= req_store;
                    off_r   <= off;
                    rd_en   <= 1'b1;
                    state   <= S_RD;
                end
            end
            S_RD: begin
                // the port's data appears during the next cycle
                state <= S_RESP;
            end
            S_RESP: begin
                old_dw <= rd_dw;
                if (store_r) begin
                    ele_data <= dw_shr & ele_mask;
                    ele_vld  <= 1'b1;
                    done     <= 1'b1;
                    state    <= S_IDLE;
                end
                else if (ld_vld) begin
                    // the beat was already there: merge now, write next cycle
                    wr_dw_r <= merged_now;
                    state   <= S_WR;
                end
                else begin
                    state <= S_MERGE;
                end
            end
            S_MERGE: begin
                if (ld_vld) begin
                    // the beat arrived late: merge against the doubleword the
                    // read returned, not against whatever the port shows now
                    wr_dw_r <= merged_late;
                    state   <= S_WR;
                end
            end
            S_WR: begin
                we    <= 1'b1;
                done  <= 1'b1;
                state <= S_IDLE;
            end
            default: state <= S_IDLE;
            endcase
        end
    end
endmodule
