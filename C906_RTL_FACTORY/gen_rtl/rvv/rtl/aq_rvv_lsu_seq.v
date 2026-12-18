//======================================================================
// aq_rvv_lsu_seq.v -- one vector access, walked one doubleword beat at a time
//
// This block is the only place the elements of a vector access are counted.
//
//   S_IDLE    a vector access starts; the AG is asked to create its buffer entry
//   S_WAITENG the instruction is accepted, the first RF read waits for the engine
//   S_REQ     read the beat's doubleword out of the RF (aq_rvv_lsu_rw)
//   S_HOLD    store: present the beat until the STB accepts it (store_accepted)
//   S_NEXT    the beat is done; acknowledge the AG, next beat
//
// A beat is one doubleword, and it carries up to per_beat elements:
//
//   per_beat = 8/4/2/1 for e8/e16/e32/e64    (elements in a doubleword)
//   slot     = (ele - vstart) mod per_beat   (the slot this beat starts in)
//   n        = min(per_beat - slot, vl - ele)
//
// That is the unit the rest of the path works in, and it is not a choice this
// block makes: the AG addresses a vector access at the doubleword base
// (ag_dc_addr[3:0] = hint_addr_low, aq_lsu_ag.v:1769), its byte-valid mask is
// the beat's lanes (vsew_lane_mask), and the DC takes one LFB entry and one
// reply per access.  Walking one element per access made three of those four
// disagree: elements past the low lanes arrived with a zero mask, so their
// stores wrote nothing (measured 161:b v=0 for the element at offset 4).
//
// The store data is therefore the beat's doubleword as it comes out of the RF,
// unshifted (the elements are already in their slots) and masked by the beat's
// lanes, and a load merges the delivered doubleword into the same lanes.  One
// RF read, and for a load one RF read-modify-write pair, per beat.
//
// Everything is in architectural element numbers (vstart..vl-1), so a store
// re-executed after a fault fetches the element it fetched the first time, and
// vl_upval is the first element that was NOT completed.
//
// The base is assumed doubleword aligned (the AG's beat_shift is fixed at 0 for
// the same reason); a misaligned base needs the beat walk to start at the
// alignment, not at vstart.
//======================================================================
`timescale 1ns/1ps
module aq_rvv_lsu_seq(
    input             rvv_clk,
    input             cpurst_b,
    input             flush,
    // issue
    input             start,
    // Nothing of the previous access is left in the AG's vector pipe.  The start
    // above is one cycle wide and comes from the IDU's EX1 accept, so it cannot
    // be retried: an access whose pulse arrives while the AG is still finishing
    // the one before it would be silently dropped (measured: the second
    // consecutive vle32.v).  So the access is captured here and the walk fires on
    // this instead.
    input             ag_idle,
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
    // M0 (2dz): the captured EEW, the third field of the captured access the
    // two above already carry.  The AG's request-buffer create is its reader
    // (ag_sew's vector arm, aq_lsu_ag.v:756), strobed by this block's own
    // fire, so the whole memory path -- the split's layout, the lane mask,
    // the DC -- runs at the size this access was captured with, and no live
    // vtype read remains in it.
    output     [1:0]  seq_sew,
    output reg        seq_ack,
    // The beat handshake with the AG and the DC.
    //   beat_req   this beat's access may be created now
    //   beat_tag   this beat's identity; the DC latches it with the access
    //   stage_busy the DC stage is occupied by some access
    //   stage_tag  ... and this is which one it is
    //   beat_create an access was created in the previous cycle
    output            beat_req,
    output            beat_store,
    output     [7:0]  beat_tag,
    input      [7:0]  stage_tag,
    input             beat_create,
    input             stage_busy,
    input      [63:0] lsu_data,
    input      [7:0]  lsu_bytes_vld,
    input             lsu_data_vld,
    input      [7:0]  lsu_data_tag,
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
    // store_accepted: this beat's STB entry exists (store_data_taken, the old
    // st_ack, only said the DC had latched the doubleword)
    input             st_accepted,
    // status
    output            req_pend,
    output reg        busy,
    output reg        done,
    output reg        trap,
    // 2dn: the handover window -- strobe->fire (fire is the access's own
    // counter tick, so pend spans it however long the AG took to free) plus
    // the first walk cycle.  aq_core qualifies it with rvv_mem_via_lsu and
    // passes it to the bju as rvv_lsu_ex1_arrival: inside the window the
    // release cycle folds the pc counter AND selects the first post-handover
    // consumer, so the bju forces the vec op's 4-byte inc and serves that
    // consumer the post-fold pc.  (An IDU-dispatch stall through this window
    // was tried as B1 and falsified: the four d0-v2 failures were
    // byte-identical with it, so EX1 is NOT dispatch-held here.)
    output            handover,
    // 2do: the deficit window -- this access is released while an older
    // engine op still owes its completion, so the release fold consumed that
    // op's retire slot and the bju's counter sits one vec-len below any
    // same-cycle reader's true pc.  S_WAITENG is entered only when the engine
    // was busy at the release (in-order issue makes that op program-older),
    // and !eng_idle drops the flag the cycle the straggler completes: the
    // state itself lags that edge by one cycle (measured, rvc d1 v2: the
    // reader one cycle past the fold would over-correct without the term).
    // aq_core qualifies it with rvv_mem_via_lsu and routes it to the bju as
    // rvv_lsu_ex1_drift.
    output            drift,
    output     [7:0]  vl_upval
);
    // ---- the captured access --------------------------------------------
    reg        pend_vld;
    reg        start_consumed; // one instruction, one acceptance
    reg [4:0]  pend_vd;
    reg        pend_store;
    reg [1:0]  pend_sew;
    reg [7:0]  pend_vl;
    reg [6:0]  pend_vstart;
    reg        busy_q;         // 2dn: one cycle behind busy, for the walk edge
    assign req_pend = pend_vld;
    // 2dn: fire retires the access (pend clears exactly there), so pend_vld is
    // high on the tick itself, and busy && !busy_q is the first walk cycle.
    assign handover = pend_vld || (busy && !busy_q);
    localparam [2:0] S_IDLE = 3'd0, S_REQ = 3'd1, S_ELEM = 3'd2,
                     S_HOLD = 3'd3, S_NEXT = 3'd4, S_WAITENG = 3'd5;

    reg [2:0]  state;
    reg [7:0]  ele;          // first element of the beat in flight
    reg [7:0]  vl_r;

    // 2do: see the port comment above.  Entered the cycle after the release
    // fold (the release cycle itself is the 2dn arrival window), held through
    // the straggler's completion cycle inclusive.
    assign drift = (state == S_WAITENG) && !eng_idle;

    reg [1:0]  sew_r;
    reg        store_r;
    reg [4:0]  vd_r;
    reg        data_seen;    // this beat's doubleword is out of the RF
    reg        beat_created; // this beat's access has been created (sticky)
    reg [63:0] pres_data;    // the beat's doubleword, for the store data path
    reg [7:0]  beat_no;      // beats acknowledged so far

    // ---- the beat in flight ----------------------------------------------
    // Combinatorial from the registered element, so it is stable for the whole
    // beat: `ele` only moves in S_NEXT.
    wire [7:0] perb     = 8'd8 >> sew_r;                 // 8/4/2/1
    // The element's own slot inside its doubleword, counted from element 0 of
    // the group -- not from vstart.  `ele` is already the absolute element, and
    // the register file places element i at i*EEW/8 whatever the access address
    // was, so subtracting vstart here both mis-names the doubleword and makes a
    // beat that starts mid-doubleword look aligned.  The memory axis is the
    // other coordinate system: it is `slot0 + i` (aq_lsu_vsplit), and it is the
    // base's low bits, not vstart, that shift it.
    wire [7:0] slot_b   = ele & (perb - 8'd1);
    wire [7:0] room_b   = vl_r - ele;
    wire [7:0] cap_b    = perb - slot_b;
    wire [7:0] n_b      = (cap_b < room_b) ? cap_b : room_b;
    // the doubleword's own first element: what the RF port has to be addressed
    // with, since the beat's byte offset inside the bank must be 0
    wire [7:0] beat_ele = ele - slot_b;
    wire [7:0] lanes_b  = n_b << sew_r;
    wire [7:0] shift_b  = slot_b << sew_r;
    // the beat's byte lanes inside the doubleword: n elements from the slot
    wire [7:0] lane     = (lanes_b == 8'd0) ? 8'h00
                        : ((8'hff >> (8'd8 - lanes_b)) << shift_b);

    // The AG captures the instruction's own fields into its request buffer on the
    // cycle this pulse is high, so it has to be the cycle the access is
    // dispatched, not a cycle later: a cycle later the IDU has moved on and
    // every beat is addressed at 0.
    // Capture on the accept strobe, fire when the AG is free.  One access at a
    // time: the core also holds the IDU off while this is pending or running.
    wire fire = pend_vld && (state == S_IDLE) && !busy && ag_idle;
    assign seq_start  = fire && (pend_vl > {1'b0, pend_vstart});

    assign seq_vl     = pend_vl;
    assign seq_vstart = pend_vstart;
    assign seq_sew    = pend_sew;
    assign vl_upval   = ele;

    // ---- the beat handshake ----------------------------------------------
    // vlsu_create_wdata_en (aq_lsu_dc.v:1526) includes dc_stage_vld, so a vector
    // store's data is only absorbed while its access is in the DC stage.  Data
    // presented before that is taken by the previous beat's access; data
    // presented after the stage has emptied is taken by nobody.
    // Occupancy is not identity.  Two vector accesses back to back hand the DC
    // stage over without it ever emptying, so "the stage is busy" cannot say
    // whether the access in it is this beat's: measured, the second vle32.v sat
    // in the stage with pa unchanged, this walk never saw a free stage, and the
    // store that followed never left.  The beat number travels into the DC with
    // its access and comes back with the stage, so the question has an answer.
    assign beat_tag   = beat_no;
    wire   stage_mine = stage_busy && (stage_tag == beat_no);
    // Store data is offered only while the stage holds *this beat's* access, and
    // not in a create cycle: the DC clears dc_wdata_vld when it creates an access
    // and takes a vector store's data afterwards (aq_lsu_dc.v:1592, :1551), so
    // data offered in the create cycle is dropped on the floor -- measured, the
    // access then sits in the stage for ever with wdv=0.  Offering it while the
    // stage holds *another* access is the other half of the same mistake: that is
    // how a beat's store data was absorbed by the previous beat's store.
    assign st_vld     = store_r && data_seen && stage_mine && !beat_create;
    // One create per beat: stage_mine is a condition, not an event, so the
    // create has to be latched or beat_req pulses again the cycle the stage
    // empties and the same beat is accessed a second time.
    assign beat_req   = busy && !beat_created && (!store_r || data_seen);
    assign beat_store = store_r;

    // ---- one beat through the RF port ------------------------------------
    // One delivery per access, and the delivery names itself: lsu_data_tag is
    // the beat number this walk wrote into the access at create, latched by
    // the DC with the access and returned with the data, so data and
    // attribution are one thing.  Attribution by position -- the Nth delivery
    // is the Nth beat's -- was measured wrong (the second load's walk saw
    // replays of the previous access's last beat before its own reply), and
    // trial_ok's live-stage check could not tell a reply that arrives after
    // the stage moved on from one that belongs to the beat in it.  A reply
    // that is not this beat's is captured under its own tag and never
    // consumed: the walk merges only the delivery whose tag is the beat it is
    // waiting for.
    reg  [63:0] beat_data_r;
    reg  [7:0]  beat_idx_r;       // the beat this doubleword belongs to
    reg         beat_ok_r;        // beat_idx_r/beat_data_r are meaningful
    reg         lsu_data_vld_q;   // the previous cycle's delivery level
    wire        beat_hit = beat_ok_r && (beat_idx_r == beat_no);

    // Store acceptance is per beat and sticky: store_accepted is high the
    // cycle the STB takes this beat's create-or-merge request, and latching
    // it here means a one-cycle level cannot be missed while the walk is a
    // beat behind looking at it.  The beat is done when an entry holds it,
    // not when the DC latched the doubleword.
    reg         st_accepted_r;

    wire        rw_busy, rw_done, rw_ele_vld;
    wire [63:0] rw_ele_data;
    wire [63:0] rw_beat_dw;

    aq_rvv_lsu_rw u_rw (
        .rvv_clk  (rvv_clk), .cpurst_b (cpurst_b), .flush (flush),
        .req_vld  (state == S_REQ), .req_store (store_r),
        .sew      (sew_r), .ele (beat_ele), .vd (vd_r),
        .ld_data  (beat_data_r), .ld_bytes (lane), .ld_vld (beat_hit),
        .beat_shift (3'b000),
        .rd_en    (rd_en), .rd_reg (rd_reg), .rd_bank (rd_bank), .rd_dw (rd_dw),
        .we       (we), .wr_reg (wr_reg), .wr_bank (wr_bank),
        .wr_dw    (wr_dw), .wr_bytes (wr_bytes),
        .ele_data (rw_ele_data), .ele_vld (rw_ele_vld),
        .beat_dw  (rw_beat_dw),
        .busy     (rw_busy), .done (rw_done)
    );

    // A store presents the beat's doubleword whole: the elements are already in
    // their slots, so the shift is 0 and the mask is the beat's lanes.
    assign st_wdata = pres_data;
    assign st_shift = 4'b0;
    assign st_reg   = vd_r;
    assign st_bytes = lane;

    // No beat of either kind may be issued in the cycle the acknowledgement
    // pulse is high: the sequencer's ack is what installs the next beat's
    // offset (aq_lsu_vsplit's offset_up), and an AG create in that same cycle
    // samples the offset before it lands.
    assign lsu_stall = busy && seq_ack;

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            state <= S_IDLE; seq_ack <= 1'b0;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0;
            busy_q <= 1'b0;
            pend_vld <= 1'b0; pend_vd <= 5'd0; pend_store <= 1'b0;
            pend_sew <= 2'd0; pend_vl <= 8'd0; pend_vstart <= 7'd0;
            start_consumed <= 1'b0;
            ele <= 8'd0; vl_r <= 8'd0;
            sew_r <= 2'd0; store_r <= 1'b0; vd_r <= 5'd0;
            pres_data <= 64'b0; data_seen <= 1'b0; beat_created <= 1'b0;
            beat_data_r <= 64'b0; beat_idx_r <= 8'b0;
            beat_ok_r <= 1'b0; lsu_data_vld_q <= 1'b0;
            st_accepted_r <= 1'b0;
            beat_no <= 8'b0;
        end
        else if (flush) begin
            state <= S_IDLE; seq_ack <= 1'b0;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0;
            pend_vld <= 1'b0;
            start_consumed <= 1'b0;
            data_seen <= 1'b0; beat_created <= 1'b0;
            st_accepted_r <= 1'b0;
        end
        else begin
            seq_ack <= 1'b0;
            if (lsu_expt_vld && (state != S_IDLE)) begin
                // fault: stop where we are.  `ele` is the first element that was
                // not completed, which is exactly the resume point.
                trap     <= 1'b1;
                busy     <= 1'b0;
                state    <= S_IDLE;
            end
            else begin
                // the access's own fields, at the cycle the IDU is giving it to
                // the LSU -- they name the instruction only then
                if (start && !pend_vld && !busy && (state == S_IDLE)
                    && !start_consumed) begin
                    pend_vld     <= 1'b1;
                    pend_vd      <= vd;
                    pend_store   <= store;
                    pend_sew     <= sew;
                    pend_vl      <= vl;
                    pend_vstart  <= vstart;
                end
                // One instruction fires exactly one walk.  `start` is a level
                // here -- it stays high for as long as the instruction sits in
                // the LSU's EX1 slot, and nothing in the slot's release path
                // is ordered against this block -- so without the consumed
                // flag every return to S_IDLE re-accepted and re-fired the
                // walk.  Measured: vs8r.v fired nine walks and a plain vse8.v
                // fired two, the count a race against the slot's release, and
                // the later fires walked with the slot's fields already dead
                // (the vl2re8/vs8r hangs).  The flag sets at the fire itself,
                // so a flush that clears the pending capture before it fired
                // can still accept again, and it clears when start drops: the
                // drop is the only proof the instruction left the slot, and a
                // later rise is then a genuinely new acceptance.
                if (fire)
                    start_consumed <= 1'b1;
                if (!start)
                    start_consumed <= 1'b0;
                lsu_data_vld_q <= lsu_data_vld;
            busy_q <= busy;
                // this beat's access exists from the cycle the stage is ours
                if (stage_mine)
                    beat_created <= 1'b1;
                // this beat's store was accepted by the STB: latch it, so the
                // advance below cannot miss a one-cycle level
                if (stage_mine && st_accepted)
                    st_accepted_r <= 1'b1;
                // a delivery is a pulse, one per access, carrying its beat's
                // identity: capture data and tag together and consume on tag
                // match (beat_hit), never by position.
                if (lsu_data_vld && !lsu_data_vld_q) begin
                    beat_data_r <= lsu_data;
                    beat_idx_r  <= lsu_data_tag;
                    beat_ok_r   <= 1'b1;
                end
                case (state)
                S_IDLE: begin
                    done <= 1'b0; trap <= 1'b0;
                    if (fire) begin
                        pend_vld <= 1'b0;
                        sew_r    <= pend_sew;
                        store_r  <= pend_store;
                        vd_r     <= pend_vd;
                        vl_r     <= pend_vl;

                        ele      <= {1'b0, pend_vstart};
                        beat_ok_r  <= 1'b0;
                        beat_no    <= 8'b0;
                        st_accepted_r <= 1'b0;
                        data_seen <= 1'b0;
                        beat_created <= 1'b0;
                        // vl <= vstart is a vector access with nothing to do: it
                        // retires without a beat and never touches memory
                        if (pend_vl > {1'b0, pend_vstart}) begin
                            busy      <= 1'b1;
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
                    // high, rw starts the same beat again the cycle it finishes.
                    state <= S_ELEM;
                end
                S_ELEM: begin
                    if (rw_done) begin
                        if (store_r) begin
                            pres_data <= rw_beat_dw;
                            data_seen <= 1'b1;
                            state     <= S_HOLD;
                        end
                        else begin
                            state <= S_NEXT;
                        end
                    end
                end
                S_HOLD: begin
                    // store_accepted: this beat's STB entry exists -- the
                    // request was taken by create or merge, with address, data
                    // and byte enables complete, and no expt pending
                    // (dc_stb_req demands !dc_expt_vld, so a store with a sync
                    // permission exception is never accepted here: the trap
                    // path flushes the walk instead).  The old advance was on
                    // store_data_taken -- the DC latching the doubleword --
                    // which let the walk finish with the last beat's entry
                    // uncreated: a fence or a read-back behind the walk went
                    // through before the store did (the fence family's 0bad
                    // read-backs).
                    if (st_accepted_r) begin
                        data_seen <= 1'b0;
                        state     <= S_NEXT;
                    end
                end
                S_NEXT: begin
                    seq_ack   <= 1'b1;
                    data_seen <= 1'b0;
                    beat_created <= 1'b0;
                    st_accepted_r <= 1'b0;
                    beat_no   <= beat_no + 8'd1;
                    if ((ele + n_b) >= vl_r) begin
                        busy  <= 1'b0;
                        done  <= 1'b1;
                        // vl_upval is the first element NOT completed
                        ele   <= vl_r;
                        state <= S_IDLE;
                    end
                    else begin
                        ele   <= ele + n_b;
                        state <= S_REQ;
                    end
                end
                default: state <= S_IDLE;
                endcase
            end
        end
    end
endmodule
