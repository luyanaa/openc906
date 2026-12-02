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
    // The byte offset, within the beat, of the element the DC aligned the beat
    // to: the first element of that beat.  For a contiguous walk from an
    // 8-byte aligned base it is 0, and the doubleword arrives unrotated.
    input      [2:0]  beat_shift,
    // RF external port
    output reg        rd_en,
    output     [4:0]  rd_reg,
    output            rd_bank,
    input      [63:0] rd_dw,
    output reg        we,
    output     [4:0]  wr_reg,
    output            wr_bank,
    output     [63:0] wr_dw,
    output reg [7:0]  wr_bytes,
    // store data for aq_rvv_lsu_wdata
    output reg [63:0] ele_data,
    output reg        ele_vld,
    // The doubleword exactly as it came out of the port, unshifted and
    // unmasked: a beat's store data is the whole word, since the elements are
    // already in their slots inside it.
    output     [63:0] beat_dw,
    // status
    output            busy,
    output reg        done
);
    localparam S_IDLE  = 3'd0, S_RD = 3'd1, S_RESP = 3'd2, S_MERGE = 3'd3,
               S_WR    = 3'd4;

    reg [2:0] state;
    reg       store_r;
    reg [10:0] off_r;       // ele * SEW, latched
    reg [63:0] rd_lat;      // the doubleword, captured while the enable is high
    reg [63:0] old_dw;      // ... and again the cycle the merge is decided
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
    wire [63:0] dw_shr = off_r[2:0] == 3'd0 ? rd_lat
                                            : rd_lat >> {off_r[2:0], 3'b000};
    // 1, 3, 0fh, ffh for e8..e64: the element's own bytes, nothing else.
    wire [7:0]  sel      = 8'hff >> (8 - (4'd1 << sew));
    // The element's own bits: 8, 16, 32 or the whole doubleword.  (sel above is
    // a byte enable -- one bit per byte -- and using it here truncated the
    // element: 0x00000012 & 0xf = 0x2.)
    wire [63:0] ele_mask = (sew == 2'd3) ? 64'hffff_ffff_ffff_ffff
                                         : ({64{1'b1}} >> (64 - (8 << sew)));

    // load: the merge is computed twice, once against the port's data (S_RESP, the
    // beat was already there) and once against the latch (S_MERGE, the beat
    // arrived late), because the merge can only be taken from the beat's data and
    // the read's data at the same time, and those two are not available in the
    // same cycle.
    // The two views have to be put together by hand.  Measured on the R2b walk:
    // for both e32 elements of one 8-byte beat the DC presents the same
    // doubleword -- the beat rotated by the byte offset of the beat's FIRST
    // element (data_shift[2:0] of the access in the DA stage when it lands) -- and
    // ld_bytes = 0fh, i.e. relative to the element.  So the element's byte j is
    // beat byte (boff + j), which sits at ld_data position
    // (boff + j - beat_shift), and belongs at bank byte (boff + j).  Taking
    // ld_data[b] whenever ld_bytes[b] put every element into bank bytes 0..3 and
    // left the high half of each bank unwritten.
    wire [2:0] boff = off_r[2:0];
    // integer-width copies: the loop below is 32-bit arithmetic, and mixing in
    // the 3-bit selects is what verilator's WIDTHEXPAND counts
    wire [31:0] boff_w = {29'b0, boff};
    wire [31:0] bsh_w  = {29'b0, beat_shift};
    reg  [63:0] merged_now;
    reg  [63:0] merged_late;
    integer     bi, ej, si;
    always @(*)
    begin
        merged_now  = rd_lat;
        merged_late = old_dw;
        wr_bytes    = 8'h00;
        for (bi = 0; bi < 8; bi = bi + 1) begin
            ej = bi - boff_w;
            si = boff_w + ej - bsh_w;
            if ((ej >= 0) && (ej < 8) && (si >= 0) && (si < 8) && ld_bytes[ej]) begin
                merged_now [bi*8 +: 8] = ld_data[si*8 +: 8];
                merged_late[bi*8 +: 8] = ld_data[si*8 +: 8];
                wr_bytes[bi]           = 1'b1;
            end
        end
    end

    // `we` is registered and this is what the RF reads on that edge, so the data
    // has to be registered in the cycle before.  A combinatorial wr_dw would be
    // one cycle off -- the write would take whatever the port showed later.
    assign wr_dw    = wr_dw_r;
    assign beat_dw  = rd_lat;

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
            rd_lat   <= 64'b0;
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
                // the enable is high in this cycle and so is the port's data
                rd_lat <= rd_dw;
                state  <= S_RESP;
            end
            S_RESP: begin
                old_dw <= rd_lat;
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
