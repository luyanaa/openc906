//======================================================================
// aq_rvv_lsu_seq.v -- one vector access, walked element by element
//
// This block is the only place the elements of a vector access are counted.  It
// used to share that job with aq_rvv_lsu_beat, and the two could never agree:
// whichever one an ack advanced, the other still counted, so a beat the AG
// re-issues was worked twice and the element index went nowhere (vl_upval sat at
// vstart for a whole access while acks were pulsing).
//
//   S_IDLE  a vector access starts; the AG is asked to create its buffer entry
//   S_ELEM  read the RF doubleword the element lives in (aq_rvv_lsu_rw)
//   S_HOLD  store: present the element until the AG takes it (st_ack)
//   S_NEXT  the element is done; ack the AG if it ended a beat; next element
//
// The AG hands back one doubleword per beat and re-issues that beat until it is
// acknowledged, so `seq_ack` is asserted once per *beat*, on the element that
// ends it -- not once per element.  That is the difference the two walkers could
// not have agreed on.
//
//   per_beat = 8/4/2/1 for e8/e16/e32/e64   (elements in a doubleword)
//   a beat ends at ((ele - vstart + 1) mod per_beat) == 0, or at ele == vl-1
//
// Everything is in architectural element numbers (vstart..vl-1), so a store
// re-executed after a fault fetches the element it fetched the first time, and
// vl_upval is the first element that was NOT completed.
//======================================================================
`timescale 1ns/1ps
module aq_rvv_lsu_seq(
    input             rvv_clk,
    input             cpurst_b,
    input             flush,
    // issue
    input             start,
    // The vector engine has no writeback in flight.  The RF port is shared, and
    // this access reads it from the LSU's EX1 slot, so nothing else orders the
    // read against the engine's writes (measured: vse32.v read v8[0] before
    // vadd.vi had written it).
    input             eng_idle,
    input             store,
    input      [1:0]  sew,
    input      [7:0]  vl,
    input      [6:0]  vstart,
    input      [4:0]  vd,
    // AG side
    output            seq_start,
    output     [7:0]  seq_vl,
    output     [6:0]  seq_vstart,
    output reg        seq_ack,
    // The beat handshake with the AG, and the two facts only the DC knows.
    //   beat_req   this element's access may be created now
    //   beat_disp  dc_ag_create_vld: an access is being created this cycle (a
    //              level -- see the note on stage_busy below)
    //   stage_busy the DC stage is occupied, so no store data can be taken
    output            beat_req,
    // The direction of the access being walked.  The LSU must not take it
    // from its EX1 slot: a vector access does not own that slot, and
    // ag_pipe_func[0] there is whatever the last scalar instruction left.
    output            beat_store,
    input             beat_disp,
    input             stage_busy,
    input      [63:0] lsu_data,
    input      [7:0]  lsu_bytes_vld,
    input             lsu_data_vld,
    input             lsu_expt_vld,
    output            lsu_stall,
    // RF external port
    output            rd_en,
    output     [4:0]  rd_reg,
    output            rd_bank,
    input      [63:0] rd_dw,
    output            we,
    output     [4:0]  wr_reg,
    output            wr_bank,
    output     [63:0] wr_dw,
    output     [7:0]  wr_bytes,
    // LSU store-data side
    output            st_vld,
    output     [63:0] st_wdata,
    output     [3:0]  st_shift,
    output     [4:0]  st_reg,
    output     [7:0]  st_bytes,
    input             st_ack,
    // status
    output reg        busy,
    output reg        done,
    output reg        trap,
    output     [7:0]  vl_upval
);
    localparam [2:0] S_IDLE = 3'd0, S_REQ = 3'd1, S_ELEM = 3'd2,
                     S_HOLD = 3'd3, S_NEXT = 3'd4, S_WAITENG = 3'd5;

    reg [2:0]  state;
    reg [7:0]  ele;          // architectural element index, vstart..vl-1
    reg [7:0]  vl_r;
    reg [6:0]  vs_r;
    reg [1:0]  sew_r;
    reg        store_r;
    reg [4:0]  vd_r;
    reg        disp_seen;    // this element's access has been created
    reg        data_seen;    // this element's doubleword is out of the RF
    reg        stage_busy_q;

    // One element per AG request.  The AG issues an element-sized access
    // (ag_pipe_access_size = vsew_elem_bytes, aq_lsu_ag.v:1514) carrying that
    // element's byte lanes, and addresses the next one by n * sew with n = 1
    // (aq_lsu_vsplit.v).  So one acknowledgement is one element, and the walk
    // advances one element at a time; a doubleword at a time would acknowledge
    // beats the AG never issues.

    // The AG captures the instruction's own fields into its request buffer on the
    // cycle this pulse is high, and plays the buffer back for every later beat.
    // So the pulse has to be in the cycle the access is dispatched -- the cycle
    // `start` is high -- and not one cycle later: a cycle later the IDU has moved
    // on, the AG reads src0/offset as zero, and every beat is addressed at 0.
    assign seq_start  = start && (state == S_IDLE) && (vl > {1'b0, vstart});

    assign seq_vl     = vl;
    assign seq_vstart = vstart;
    assign vl_upval   = ele;

    // Presentation decision, and the request for the beat.
    //
    // vlsu_create_wdata_en (aq_lsu_dc.v:1526) includes dc_stage_vld, so a vector
    // store element is only absorbed while its access is in the DC stage.  Data
    // presented before that is taken by the previous element's access; data
    // presented after the stage has emptied is taken by nobody.  So: present
    // when the doubleword is out of the RF and either the stage is free (this
    // cycle's access is about to be created for it) or the access in the stage
    // is its own.
    wire st_fmt_vld;
    assign st_vld   = store_r && st_fmt_vld && (!stage_busy || disp_seen);
    assign beat_req = busy && !disp_seen && (!store_r || data_seen);
    assign beat_store = store_r;

    // ---- one element through the RF port ----------------------------------
    // The doublewords the DC delivered, and which element each belongs to.
    // One access per element, one delivery per access, in order: the Nth
    // delivery is the Nth element's, so the index is the whole attribution.
    reg  [63:0] beat_data_r;
    reg  [7:0]  beat_idx_r;       // element index this doubleword belongs to
    reg         beat_ok_r;        // beat_idx_r/beat_data_r are meaningful
    reg  [7:0]  deliv_cnt;        // deliveries seen since the walk started
    reg         lsu_data_vld_q;   // the previous cycle's delivery level
    wire [7:0]  ele_idx  = ele - vs_r;
    // the element's own bytes: every access here is element sized
    wire [7:0]  sel_r    = 8'hff >> (8 - (4'd1 << sew_r));
    wire        beat_hit = beat_ok_r && (beat_idx_r == ele_idx);
    // The DC rotates the doubleword by data_shift[2:0] of the access that is in
    // its align stage when the beat registers -- the FIRST element of that beat.
    // With the vector base 8-byte aligned that offset is 0 and the doubleword
    // arrives with its bytes in place, which is the case this walk supports;
    // aq_lsu_vsplit already carries base_off(ag_addr[2:0]), so an unaligned base
    // needs that value here and the rotation subtracted in aq_rvv_lsu_rw.
    wire [2:0]  beat_shift_c = 3'b000;

    wire        rw_busy, rw_done, rw_ele_vld;
    wire [63:0] rw_ele_data;
    reg  [63:0] pres_data;

    aq_rvv_lsu_rw u_rw (
        .rvv_clk  (rvv_clk), .cpurst_b (cpurst_b), .flush (flush),
        .req_vld  (state == S_REQ), .req_store (store_r),
        .sew      (sew_r), .ele (ele), .vd (vd_r),
        .ld_data  (beat_data_r), .ld_bytes (sel_r), .ld_vld (beat_hit),
        .beat_shift (beat_shift_c),
        .rd_en    (rd_en), .rd_reg (rd_reg), .rd_bank (rd_bank), .rd_dw (rd_dw),
        .we       (we), .wr_reg (wr_reg), .wr_bank (wr_bank),
        .wr_dw    (wr_dw), .wr_bytes (wr_bytes),
        .ele_data (rw_ele_data), .ele_vld (rw_ele_vld),
        .busy     (rw_busy), .done (rw_done)
    );

    // A store's element is held until the AG takes it; a load never presents.
    aq_rvv_lsu_wdata u_wdata (
        .sew (sew_r), .ele (ele),
        .ele_data (pres_data),
        .ele_vld (data_seen), .src2_reg (vd_r), .src2_depd (1'b0),
        .lsu_data_vld (st_fmt_vld), .lsu_wdata (st_wdata),
        .lsu_data_shift (st_shift), .lsu_src2_reg (st_reg),
        .lsu_src2_depd (), .elem_mask (st_bytes)
    );

    // Two things keep the AG from presenting a beat early.
    //
    // A store's beat may not be issued before its data exists (pres_vld).  And
    // no beat of either kind may be issued in the cycle the acknowledgement
    // pulse is high: the sequencer's ack is what installs the next beat's
    // offset (aq_lsu_vsplit's offset_up), and an AG create in that same cycle
    // samples the offset before it lands -- the next element is then addressed
    // at the previous element's address, and the walk skips every other one.
    // The create and the data presentation have to be the same cycle: an access
    // created while the RF read is still running leaves the DC stage again
    // before the data lands (measured: dc_stage_vld 1 -> 0 with dc_wdata_vld
    // still 0) and the data then arrives at an empty stage.  That is what
    // beat_req already expresses, so nothing extra is needed here beyond the
    // acknowledgement cycle, which must not present the next beat because the AG
    // samples the next offset before it lands.
    assign lsu_stall = busy && seq_ack;

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            state <= S_IDLE; seq_ack <= 1'b0;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0;
            ele <= 8'd0; vl_r <= 8'd0; vs_r <= 7'd0;
            sew_r <= 2'd0; store_r <= 1'b0; vd_r <= 5'd0;
            pres_data <= 64'b0; disp_seen <= 1'b0; data_seen <= 1'b0;
            beat_data_r <= 64'b0; beat_idx_r <= 8'b0;
            beat_ok_r <= 1'b0; deliv_cnt <= 8'b0; lsu_data_vld_q <= 1'b0;
        end
        else if (flush) begin
            state <= S_IDLE; seq_ack <= 1'b0;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0;
            disp_seen <= 1'b0; data_seen <= 1'b0;
        end
        else begin
            seq_ack <= 1'b0;
            if (lsu_expt_vld && (state != S_IDLE)) begin
                // fault: stop where we are.  `ele` is the first element that was
                // not completed, which is exactly the resume point, so no extra
                // bookkeeping is needed for a restart.
                trap     <= 1'b1;
                busy     <= 1'b0;
                state    <= S_IDLE;
            end
            else begin
                stage_busy_q <= stage_busy;
                // the delivery that carries bytes is the beat; the walk drops it
                // when it starts the next beat (see S_NEXT) so an element can
                // never be merged from the previous one
                lsu_data_vld_q <= lsu_data_vld;
                // a delivery is a pulse, one per access, in order
                if (lsu_data_vld && !lsu_data_vld_q) begin
                    beat_data_r <= lsu_data;
                    beat_idx_r  <= deliv_cnt;
                    beat_ok_r   <= 1'b1;
                    deliv_cnt   <= deliv_cnt + 8'd1;
                end
                // "This element's access now exists" is the DC stage becoming
                // occupied.  dc_ag_create_vld is a level (high for every cycle
                // the DC spends idle with a beat presented), so latching the
                // dispatch from it closes the request before an access exists.
                if (stage_busy && !stage_busy_q)
                    disp_seen <= 1'b1;
                case (state)
                S_IDLE: begin
                    done <= 1'b0; trap <= 1'b0;
                    if (start) begin
                        sew_r    <= sew;
                        store_r  <= store;
                        vd_r     <= vd;
                        vl_r     <= vl;
                        vs_r     <= vstart;
                        ele      <= {1'b0, vstart};
                        // the beat the first element lands in starts at it
                        beat_ok_r  <= 1'b0;
                        deliv_cnt  <= 8'b0;
                        disp_seen <= 1'b0;
                        data_seen <= 1'b0;
                        // vl <= vstart is a vector access with nothing to do: it
                        // retires without a beat and never touches memory
                        if (vl > {1'b0, vstart}) begin
                            busy      <= 1'b1;
                            // the first RF read must wait for the engine
                            state     <= eng_idle ? S_REQ : S_WAITENG;
                        end
                        else begin
                            busy  <= 1'b0;
                            done  <= 1'b1;
                            state <= S_IDLE;
                        end
                    end
                end
                S_WAITENG: begin
                    // the instruction is accepted and the walk is armed; only the
                    // port is held, so the AG sees no beat request and the DC
                    // stays idle while we wait
                    if (eng_idle)
                        state <= S_REQ;
                end
                S_REQ: begin
                    // one cycle wide: req_vld is a request, not a level.  Held
                    // high, rw starts the same element again the cycle it
                    // finishes, which reads the RF repeatedly and never advances.
                    state <= S_ELEM;
                end
                S_ELEM: begin
                    if (rw_done) begin
                        if (store_r) begin
                            pres_data <= rw_ele_data;
                            data_seen <= 1'b1;
                            state     <= S_HOLD;
                        end
                        else begin
                            state <= S_NEXT;
                        end
                    end
                end
                S_HOLD: begin
                    // st_ack is the take itself (dc_vlsu_wdata_take =
                    // vlsu_create_wdata_en), not the DC's data grant: a grant
                    // is high while the DC merely waits for a beat this block
                    // has not presented, and it carries dc_st_inst, which a
                    // vector store does not set.
                    if (st_vld && st_ack) begin
                        data_seen <= 1'b0;
                        state     <= S_NEXT;
                    end
                end
                S_NEXT: begin
                    seq_ack   <= 1'b1;
                    disp_seen <= 1'b0;
                    data_seen <= 1'b0;
                    if (ele + 8'd1 >= vl_r) begin
                        busy  <= 1'b0;
                        done  <= 1'b1;
                        // vl_upval is the first element NOT completed.  While the
                        // walk runs that is the element in flight; once every
                        // element is done it is vl itself, which makes a resume a
                        // no-op.
                        ele   <= vl_r;
                        state <= S_IDLE;
                    end
                    else begin
                        ele   <= ele + 8'd1;
                        state <= S_REQ;
                    end
                end
                default: state <= S_IDLE;
                endcase
            end
        end
    end
endmodule
