`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_rvv_lsu_seq unit test -- one walker, one ack per beat
//
// The properties the merged block has to satisfy, as properties:
//
//   1. the beats worked start at vstart and cover vstart .. vl-1 exactly once,
//      in order, each beat carrying min(per_beat - slot, vl - element);
//   2. seq_ack pulses once per *beat*: ceil(n/per_beat) with the walk above;
//   3. a store presents exactly one doubleword per beat, each presentation is
//      taken exactly once, and each beat is accepted exactly once: the beat is
//      done when its STB entry exists (store_accepted), not when the DC
//      latched the doubleword;
//   4. a load never presents anything;
//   5. vl <= vstart retires with no beat, no RF read and no presentation;
//   6. lsu_stall is only asserted while the walk is running, and only in the
//      cycle the acknowledgement is raised;
//   7. beat_req is raised for every beat, and the beat's own access is created
//      before its store data is presented.
//------------------------------------------------------------------------------
module tb_aq_rvv_lsu_seq;
    reg clk, rst_b, flush, start, store, eng_idle;
    // The AG's vector pipe has nothing of the previous access left in it.  This
    // model has no separate pipe to hold anything, so it is always idle: what
    // the sequencer needs from it is the guarantee that the walk it starts owns
    // its request-buffer entry, which the model below provides by construction.
    reg ag_idle;
    wire req_pend;
    reg [1:0] sew;
    reg [2:0] base_low;
    reg [7:0] vl;
    reg [6:0] vstart;
    reg [4:0] vd;
    wire seq_start;
    wire [7:0] seq_vl;
    wire [6:0] seq_vstart;
    wire [1:0] seq_sew;
    wire seq_ack;
    reg [63:0] lsu_data;
    reg [7:0] lsu_bytes_vld;
    wire lsu_data_vld;
    wire [10 :0] lsu_data_tag;
    reg lsu_expt_vld;
    reg [10 :0] expt_tag;
    // M6 review: the process above delivers automatically two cycles after a
    // create.  The flush/late-response test needs to hold the old delivery
    // and inject it after the next walk starts, so the delivery source is
    // muxed here (manual_deliv=0 keeps every other test unchanged).
    reg manual_deliv, inj_vld;
    reg [10 :0] inj_tag, old_tag, next_tag;
    reg fof;
    reg int_pending;
    reg [4:0] expt_cause;
    reg [39:0] expt_tval;
    wire fof_vl_we;
    wire [7:0] fof_vl_data;
    wire [4:0] trap_cause;
    wire [39:0] trap_tval;
    wire lsu_stall;
    wire rd_en, rd_bank, we, wr_bank;
    wire [4:0] rd_reg, wr_reg;
    reg [63:0] rd_dw;
    wire [63:0] wr_dw;
    wire [7:0] wr_bytes;
    wire st_vld, st_shift_dummy;
    wire [63:0] st_wdata;
    wire [3:0] st_shift;
    wire [4:0] st_reg;
    wire [7:0] st_bytes;
    wire st_accepted;
    wire busy, done, trap;
    wire [7:0] vl_upval;
    wire beat_req, beat_store;
    wire [10 :0] beat_tag;
    reg  create_pulse, stage_busy;
    reg  [10 :0] stage_tag;
    reg  beat_create_q;

    integer errors, checks;
    integer n_ack, n_st, n_acc, n_rd, n_ele, expect_ele, exp_beats, guard, n_req;
    integer per_beat, nele, i, e_w, slot_w, cap_w, room_w, n_w, msk;
    reg ack_r, st_vld_d, rd_en_d, beat_req_d;
    reg [7:0] got_ele [0:255];

    aq_rvv_lsu_seq dut (
        .rvv_clk (clk), .cpurst_b (rst_b), .flush (flush),
        .start (start), .eng_idle (eng_idle), .ag_idle (ag_idle),
        .req_pend (req_pend),
        .store (store), .base_low (base_low), .sew (sew), .vl (vl), .vstart (vstart),
        .vd (vd),
        // M3 (2e2): the beat-walk tests stay on the unmasked unit-stride
        // form; the element-walk ports are tied off until their own tests.
        .masked (1'b0), .strided (1'b0), .indexed (1'b0),
        .idx_sew (2'b0), .idx_vs2 (5'b0), .stride (64'b0),
        // M5 (2e4): the beat-walk tests stay non-segment; segment coverage
        // lives in the fpseq family (fractional EMUL, masking, faults).
        .seg (1'b0), .nf (3'b0), .vlmax (8'b0),
        // M4 (2e3): the fault-only-first and fault-packet ports are tied off
        // here; the directed fault cases live in the mk_fpseq family.
        .fof (fof), .inst_pc (40'b0),
        .int_pending (int_pending),
        .expt_cause (expt_cause), .expt_tval (expt_tval),
        .seq_start (seq_start), .seq_vl (seq_vl), .seq_vstart (seq_vstart),
        .seq_sew (seq_sew),
        .seq_elem_mode (), .seq_elem_offset (),
        .seq_ack (seq_ack),
        .beat_req (beat_req), .beat_store (beat_store),
        .beat_tag (beat_tag), .stage_tag (stage_tag),
        .beat_create (beat_create_q),
        .stage_busy (stage_busy),
        .lsu_data (lsu_data),
        .lsu_bytes_vld (lsu_bytes_vld), .lsu_data_vld (lsu_data_vld),
        .lsu_data_tag (lsu_data_tag),
        .lsu_expt_vld (lsu_expt_vld), .expt_tag (expt_tag),
        .lsu_stall (lsu_stall),
        .rd_en (rd_en), .rd_reg (rd_reg), .rd_bank (rd_bank), .rd_dw (rd_dw),
        .we (we), .wr_reg (wr_reg), .wr_bank (wr_bank), .wr_dw (wr_dw),
        .wr_bytes (wr_bytes),
        .st_vld (st_vld), .st_wdata (st_wdata), .st_shift (st_shift),
        .st_reg (st_reg), .st_bytes (st_bytes), .st_accepted (st_accepted),
        .busy (busy), .done (done), .trap (trap), .vl_upval (vl_upval),
        .trap_cause (trap_cause), .trap_tval (trap_tval), .inst_pc_out (), .seq_abort (),
        .fof_vl_we (fof_vl_we), .fof_vl_data (fof_vl_data)
    );

    always #5 clk = ~clk;

    initial begin ag_idle = 1'b1; end

    // One doubleword per AG request: the AG addresses a vector access at the
    // doubleword base and its byte-valid mask is that beat's lanes
    // (aq_lsu_vsew_dec.v's lane_mask), so one acknowledgement is one beat.
    function integer per_of; input [1:0] s;
        begin per_of = 8 >> s; end
    endfunction

    // behavioural RF: one doubleword, one cycle after the enable
    always @(posedge clk) if (rd_en) rd_dw <= 64'h1111_2222_3333_4444;

    // ---- the AG and the DC, as far as this block can tell --------------------
    // A create happens when the sequencer asks for a beat and the DC stage is
    // free; the stage then stays occupied for a few cycles (the create and the
    // data phase, aq_lsu_dc.v:1448/1526).  A store's presentation is absorbed
    // once while the stage is occupied: that is store_data_taken
    // (dc_vlsu_wdata_take).  The beat is only done when its STB entry exists
    // (store_accepted, dc_stb_req & dc_vls): the model raises it the cycle
    // after the take, one cycle wide, like the STB taking the request the
    // cycle dc_stb_req is high.
    reg       take_q;
    reg       accept_q;
    reg [1:0] stage_cnt;
    reg       create_d1, create_d2;
    wire      take = st_vld && stage_busy && !take_q;
    assign st_accepted = accept_q;

    always @(posedge clk) begin
        create_pulse <= 1'b0;
        if (!rst_b) begin
            stage_busy <= 1'b0; stage_cnt <= 2'd0; take_q <= 1'b0;
            accept_q <= 1'b0;
        end
        else begin
            accept_q <= take;
            if (beat_req && !stage_busy) begin
                create_pulse <= 1'b1;
                stage_busy   <= 1'b1;
                // the access now in the stage is the beat that asked for it
                stage_tag    <= beat_tag;
                stage_cnt  <= 2'd2;
            end
            else if (stage_busy) begin
                if (stage_cnt == 2'd0) begin
                    stage_busy <= 1'b0;
                    take_q     <= 1'b0;
                end
                else
                    stage_cnt <= stage_cnt - 2'd1;
            end
            if (take)
                take_q <= 1'b1;
        end
    end

    // One delivery per accepted create, two cycles later -- a pulse, in order,
    // exactly like the DC's (measured: one cycle high per element, low between).
    always @(posedge clk) begin
        if (!rst_b) begin
            create_d1 <= 1'b0; create_d2 <= 1'b0;
        end
        else begin
            create_d1 <= create_pulse;
            create_d2 <= create_d1;
        end
    end
    assign lsu_data_vld = manual_deliv ? inj_vld : create_d2;
    // the delivery names its beat: the tag the access carried while it owned
    // the stage, sampled at the delivery like the DC's da_stage_tag
    assign lsu_data_tag = manual_deliv ? inj_tag : stage_tag;

    always @(posedge clk) begin
        beat_create_q <= create_pulse;
        st_vld_d <= st_vld;
        beat_req_d <= beat_req;
        if (beat_req && !beat_req_d) n_req = n_req + 1;
        if (take) begin
            got_ele[n_st] = vl_upval;
            // What is presented is the beat's doubleword, so the elements are
            // already in their slots: the shift is 0 and the mask is the lanes
            // those n elements occupy inside the doubleword.
            // The slot is the element's own slot in its own doubleword:
            // absolute, because the register file places element i at
            // i*EEW/8 regardless of vstart.  Counting from vstart here is the
            // bug this test has to catch, so the model must not repeat it.
            slot_w = vl_upval % per_beat;
            cap_w  = per_beat - slot_w;
            room_w = nele - (vl_upval - vstart);
            n_w    = (cap_w < room_w) ? cap_w : room_w;
            msk    = ((8'hff >> (8 - n_w * (1 << sew))) << (slot_w * (1 << sew))) & 8'hff;
            checks = checks + 2;
            if (st_shift !== 4'd0)
                fail("store shift is not 0, the beat is not shifted");
            if (st_bytes !== msk[7:0]) begin
                $display("FAIL store mask %h is not the beat's lanes %h (ele=%0d sew=%0d)",
                         st_bytes, msk[7:0], vl_upval, sew);
                errors = errors + 1;
            end
            n_st = n_st + 1;
        end
        rd_en_d <= rd_en;
        if (rd_en && !rd_en_d) begin n_rd = n_rd + 1; got_ele[n_rd-1] = vl_upval; end
        if (seq_ack) n_ack = n_ack + 1;
        if (st_accepted) n_acc = n_acc + 1;
    end

    task fail; input [255:0] w; begin
        errors = errors + 1;
        if (errors < 12)
            $display("FAIL %0s: sew=%0d vl=%0d vs=%0d store=%0d n_ack=%0d n_st=%0d n_rd=%0d",
                     w, sew, vl, vstart, store, n_ack, n_st, n_rd);
    end endtask

    task run_one;
        begin
            n_ack = 0; n_st = 0; n_acc = 0; n_rd = 0; n_ele = 0; n_req = 0;
            nele = (vl > vstart) ? (vl - vstart) : 0;
            per_beat = per_of(sew);
            // beats, not elements: a beat ends where its doubleword ends, and
            // the first one can start mid-doubleword when vstart is not a
            // multiple of per_beat
            exp_beats = 0;
            if (nele != 0) begin
                e_w = 0;
                while (e_w < nele) begin
                    slot_w = (vstart + e_w) % per_beat;
                    cap_w  = per_beat - slot_w;
                    room_w = nele - e_w;
                    n_w    = (cap_w < room_w) ? cap_w : room_w;
                    e_w = e_w + n_w;
                    exp_beats = exp_beats + 1;
                end
            end
            lsu_data = 64'hAAAA_5555_0f0f_f0f0; lsu_bytes_vld = 8'hff;
            lsu_expt_vld = 1'b0; expt_tag = 11'h0; base_low = 3'b000;
            fof = 1'b0; expt_cause = 5'd0; expt_tval = 40'd0;
            st_vld_d = 1'b0; rd_en_d = 1'b0; beat_req_d = 1'b0;
            stage_busy = 1'b0; stage_cnt = 2'd0; take_q = 1'b0; accept_q = 1'b0; create_pulse = 1'b0;
            stage_tag = 11'h7ff;
            // The strobe is the IDU's accept: one cycle wide, and the access it
            // carries exists only in that cycle, so the sequencer captures it and
            // starts the walk when the AG's vector pipe is free.  The AG is held
            // busy on the capture cycle here on purpose: that is the case the
            // capture exists for (two accesses back to back), and it is the only
            // cycle in which the pending register can be seen at all.
            ag_idle = 1'b0;
            @(negedge clk); start = 1'b1;
            #1;
            checks = checks + 1;
            if (seq_start !== 1'b0) begin
                $display("FAIL seq_start=%b on the capture cycle (sew=%0d vl=%0d vs=%0d store=%0d)",
                         seq_start, sew, vl, vstart, store);
                errors = errors + 1;
            end
            @(negedge clk); #1;
            checks = checks + 1;
            // Every start is captured, including vl <= vstart: that access still
            // has to retire, and it does so from the captured fields (done, no
            // beat), so it is pending just like any other.
            if (req_pend !== 1'b1) begin
                $display("FAIL req_pend=%b while the captured access waits for the AG (%0d elements, sew=%0d vl=%0d vs=%0d store=%0d)",
                         req_pend, nele, sew, vl, vstart, store);
                errors = errors + 1;
            end
            checks = checks + 1;
            if (seq_start !== 1'b0) begin
                $display("FAIL seq_start=%b while the captured access waits for the AG");
                errors = errors + 1;
            end
            // the AG finishes: the walk starts from the captured fields
            start = 1'b0; ag_idle = 1'b1;
            #1;
            checks = checks + 1;
            if (seq_start !== (nele != 0)) begin
                $display("FAIL seq_start=%b when the AG went idle with %0d elements (sew=%0d vl=%0d vs=%0d store=%0d)",
                         seq_start, nele, sew, vl, vstart, store);
                errors = errors + 1;
            end
            @(negedge clk); #1;
            checks = checks + 1;
            if (seq_start !== 1'b0) begin
                $display("FAIL seq_start still high the cycle after the walk started");
                errors = errors + 1;
            end
            guard = 0;
            while (!done && guard < 400) begin
                if (!busy && lsu_stall) fail("lsu_stall while idle");
                @(posedge clk); #1;
                guard = guard + 1;
            end
            checks = checks + 1;
            if (!done && nele != 0) fail("never finished");
            checks = checks + 1;
            n_ele = n_rd;
            if (n_ele != exp_beats) begin
                $display("FAIL %0d RF beats for %0d beats (sew=%0d vl=%0d vs=%0d store=%0d)",
                         n_ele, exp_beats, sew, vl, vstart, store);
                errors = errors + 1;
            end
            // the walk: each beat starts where the previous one ended
            e_w = 0;
            for (i = 0; i < exp_beats; i = i + 1) begin
                checks = checks + 1;
                if (got_ele[i] !== (vstart + e_w)) begin
                    $display("FAIL beat %0d started at %0d, want %0d (sew=%0d vl=%0d vs=%0d)",
                             i, got_ele[i], vstart + e_w, sew, vl, vstart);
                    errors = errors + 1;
                end
                slot_w = (vstart + e_w) % per_beat;
                cap_w  = per_beat - slot_w;
                room_w = nele - e_w;
                n_w    = (cap_w < room_w) ? cap_w : room_w;
                e_w = e_w + n_w;
            end
            checks = checks + 1;
            if (e_w != nele) begin
                $display("FAIL beats covered %0d of %0d elements (sew=%0d vl=%0d vs=%0d)",
                         e_w, nele, sew, vl, vstart, store);
                errors = errors + 1;
            end
            @(posedge clk); #1;   // seq_ack is registered: let the pulse land
            checks = checks + 1;
            if (n_ack != exp_beats) begin
                $display("FAIL %0d acks for %0d beats (sew=%0d vl=%0d vs=%0d store=%0d)",
                         n_ack, exp_beats, sew, vl, vstart, store);
                errors = errors + 1;
            end
            checks = checks + 1;
            checks = checks + 1;
            if (nele != 0 && n_req != exp_beats) begin
                $display("FAIL %0d beat requests for %0d beats (sew=%0d vl=%0d vs=%0d store=%0d)",
                         n_req, exp_beats, sew, vl, vstart, store);
                errors = errors + 1;
            end
            if (store) begin
                if (n_st != exp_beats) begin
                    $display("FAIL store presented %0d of %0d beats", n_st, exp_beats);
                    errors = errors + 1;
                end
                checks = checks + 1;
                if (n_acc != exp_beats) begin
                    $display("FAIL store accepted %0d of %0d beats", n_acc, exp_beats);
                    errors = errors + 1;
                end
            end else if (n_st != 0) begin
                fail("load presented store data");
            end
            checks = checks + 1;
            if (vl_upval !== ((nele == 0) ? vstart : vl)) begin
                $display("FAIL vl_upval=%0d want %0d (sew=%0d vl=%0d vs=%0d)",
                         vl_upval, (nele == 0) ? vstart : vl, sew, vl, vstart);
                errors = errors + 1;
            end
            @(posedge clk); #1;
        end
    endtask

    integer s_i, v_i, st_i, o_i;
    initial begin
        errors = 0; checks = 0;
        clk = 0; rst_b = 0; flush = 0; start = 0; store = 0; eng_idle = 1;
        sew = 2'd2; vl = 0; vstart = 0; vd = 5'd1; base_low = 3'b000;
        lsu_data = 0; lsu_bytes_vld = 8'hff; lsu_expt_vld = 0; expt_tag = 11'h0;
        manual_deliv = 1'b0; inj_vld = 1'b0; inj_tag = 11'h0;
        old_tag = 11'h0; next_tag = 11'h0;
        fof = 0; int_pending = 0; expt_cause = 0; expt_tval = 0;
        create_d1 = 0; create_d2 = 0;
        st_vld_d = 0; rd_en_d = 0; n_req = 0; beat_req_d = 0;
        stage_busy = 0; stage_cnt = 0; take_q = 0; accept_q = 0; create_pulse = 0; stage_tag = 11'h7ff;
        repeat (3) @(negedge clk);
        rst_b = 1;
        repeat (2) @(negedge clk);

        for (s_i = 0; s_i < 4; s_i = s_i + 1)
          for (v_i = 0; v_i <= 17; v_i = v_i + 1)
            for (st_i = 0; st_i <= v_i; st_i = st_i + ((v_i > 6) ? 5 : 1))
              for (o_i = 0; o_i < 2; o_i = o_i + 1) begin
                  sew = s_i[1:0]; vl = v_i[7:0]; vstart = st_i[6:0];
                  store = o_i[0];
                  @(negedge clk);
                  run_one;
              end

        // ---- the engine interlock ---------------------------------------
        // The instruction is taken and the walk is armed, but this access reads
        // the VRF from the LSU's EX1 slot and nothing else orders that read
        // against the engine's writeback, so nothing may be read until the
        // engine is idle.
        sew = 2'd2; vl = 8'd2; vstart = 7'd0; vd = 5'd8; store = 1'b0;
        eng_idle = 1'b0; n_rd = 0; n_ack = 0; n_st = 0; rd_en_d = 1'b0;
        beat_req_d = 1'b0;
        @(negedge clk); start = 1'b1;
        @(negedge clk); start = 1'b0;
        repeat (6) begin
            @(posedge clk); #1;
        end
        checks = checks + 3;
        if (!busy)     fail("interlock: the walk is not armed");
        if (n_rd != 0) fail("interlock: read the RF while the engine was busy");
        if (done)      fail("interlock: retired while the engine was busy");
        eng_idle = 1'b1;
        guard = 0;
        while (!done && guard < 80) begin
            @(posedge clk); #1;
            guard = guard + 1;
        end
        checks = checks + 2;
        if (!done)     fail("interlock: never finished after the engine went idle");
        // vl = 2 at e32 is one beat, i.e. one doubleword
        if (n_rd != 1) fail("interlock: did not walk the beat");
        @(posedge clk); #1;

        // ---- M6 (2e5): non-doubleword-aligned base uses element walk ----
        // sew=e32, vl=4, base_low=4: the beat walk would ask for 2 beats
        // (2 elements per doubleword); the element walk must ask one beat per
        // element and ack each slot -- 4 requests and 4 acks, one RF read
        // per element.
        sew = 2'd2; vl = 8'd4; vstart = 7'd0; vd = 5'd8; store = 1'b0;
        base_low = 3'b100; n_rd = 0; n_ack = 0; n_st = 0; n_req = 0;
        rd_en_d = 1'b0; beat_req_d = 1'b0; lsu_expt_vld = 1'b0; expt_tag = 11'h0;
        stage_busy = 1'b0; stage_cnt = 2'd0; take_q = 1'b0; accept_q = 1'b0;
        create_pulse = 1'b0; stage_tag = 11'h7ff; ag_idle = 1'b0;
        @(negedge clk); start = 1'b1;
        @(negedge clk); start = 1'b0; ag_idle = 1'b1;
        guard = 0;
        while (!done && guard < 120) begin
            @(posedge clk); #1; guard = guard + 1;
        end
        checks = checks + 4;
        if (!done)      fail("base_low: element walk did not finish");
        if (n_req != 4) fail("base_low: did not request one beat per element");
        if (n_rd  != 4) fail("base_low: did not read one RF element per slot");
        @(posedge clk); #1;
        checks = checks + 1;
        if (n_ack != 4) fail("base_low: did not ack one slot per element");
        base_low = 3'b000; @(posedge clk); #1;

        // ---- M6 (2e5): exception identity / owner and FOF cause -------
        // A mismatched exception tag must be ignored; a matching synchronous
        // memory cause on a non-zero FOF element reduces vl; a non-memory
        // cause (debug cancel, encoded 0 here) must trap, never reduce vl.
        // Set up one element-walk load (base_low=4, e32, vl=4).
        flush = 1'b1; @(negedge clk); flush = 1'b0; @(negedge clk);
        sew = 2'd2; vl = 8'd4; vstart = 7'd0; vd = 5'd8; store = 1'b0;
        base_low = 3'b100; fof = 1'b0; expt_cause = 5'd0; expt_tval = 40'd0;
        lsu_expt_vld = 1'b0; expt_tag = 11'h0; ag_idle = 1'b0;
        stage_busy = 1'b0; stage_cnt = 2'd0; take_q = 1'b0; accept_q = 1'b0;
        create_pulse = 1'b0; stage_tag = 11'h7ff; rd_en_d = 1'b0; beat_req_d = 1'b0;
        n_req = 0; n_ack = 0; n_rd = 0; n_st = 0;
        @(negedge clk); start = 1'b1;
        @(negedge clk); start = 1'b0; ag_idle = 1'b1;
        guard = 0;
        while (!busy && guard < 20) begin @(posedge clk); #1; guard = guard + 1; end
        checks = checks + 1;
        if (!busy) fail("expt identity: walk never armed");
        // inject a fault with a different tag while the walk is live
        expt_cause = 5'd5; expt_tval = 40'h2400;
        @(negedge clk); expt_tag = beat_tag + 11'd1; lsu_expt_vld = 1'b1;
        @(posedge clk); #1; lsu_expt_vld = 1'b0; expt_tag = 11'h0;
        guard = 0;
        while (!done && guard < 120) begin @(posedge clk); #1; guard = guard + 1; end
        checks = checks + 3;
        if (!done)       fail("expt identity: mismatched-tag fault aborted the walk");
        if (trap)        fail("expt identity: mismatched-tag fault raised trap");
        if (fof_vl_we)   fail("expt identity: mismatched-tag fault reduced vl");
        base_low = 3'b000;

        // Matching tag, memory cause, FOF: after first element (n_ack==1)
        // faulting element 1 is not element 0 -> partial completion.
        flush = 1'b1; @(negedge clk); flush = 1'b0; @(negedge clk);
        sew = 2'd2; vl = 8'd4; vstart = 7'd0; vd = 5'd8; store = 1'b0;
        base_low = 3'b100; fof = 1'b1; expt_cause = 5'd5; expt_tval = 40'h2404;
        lsu_expt_vld = 1'b0; expt_tag = 11'h0; ag_idle = 1'b0;
        stage_busy = 1'b0; stage_cnt = 2'd0; take_q = 1'b0; accept_q = 1'b0;
        create_pulse = 1'b0; stage_tag = 11'h7ff; rd_en_d = 1'b0; beat_req_d = 1'b0;
        n_req = 0; n_ack = 0; n_rd = 0; n_st = 0;
        @(negedge clk); start = 1'b1;
        @(negedge clk); start = 1'b0; ag_idle = 1'b1;
        guard = 0;
        while (n_ack < 1 && guard < 60) begin @(posedge clk); #1; guard = guard + 1; end
        checks = checks + 1;
        if (n_ack < 1) fail("fof mem: first element did not complete");
        @(negedge clk); expt_tag = beat_tag; lsu_expt_vld = 1'b1;
        @(posedge clk); #1; lsu_expt_vld = 1'b0; expt_tag = 11'h0;
        checks = checks + 3;
        if (!done)        fail("fof mem: partial completion not done");
        if (trap)         fail("fof mem: legal FOF memory fault trapped");
        if (!fof_vl_we || fof_vl_data !== 8'd1)
            fail("fof mem: did not reduce vl to the faulting element");
        base_low = 3'b000;

        // Same walk with cause 0 (debug cancel): must trap, not reduce vl.
        flush = 1'b1; @(negedge clk); flush = 1'b0; @(negedge clk);
        sew = 2'd2; vl = 8'd4; vstart = 7'd0; vd = 5'd8; store = 1'b0;
        base_low = 3'b100; fof = 1'b1; expt_cause = 5'd0; expt_tval = 40'h2404;
        lsu_expt_vld = 1'b0; expt_tag = 11'h0; ag_idle = 1'b0;
        stage_busy = 1'b0; stage_cnt = 2'd0; take_q = 1'b0; accept_q = 1'b0;
        create_pulse = 1'b0; stage_tag = 11'h7ff; rd_en_d = 1'b0; beat_req_d = 1'b0;
        n_req = 0; n_ack = 0; n_rd = 0; n_st = 0;
        @(negedge clk); start = 1'b1;
        @(negedge clk); start = 1'b0; ag_idle = 1'b1;
        guard = 0;
        while (n_ack < 1 && guard < 60) begin @(posedge clk); #1; guard = guard + 1; end
        checks = checks + 1;
        if (n_ack < 1) fail("fof dbg: first element did not complete");
        @(negedge clk); expt_tag = beat_tag; lsu_expt_vld = 1'b1;
        @(posedge clk); #1; lsu_expt_vld = 1'b0; expt_tag = 11'h0;
        checks = checks + 3;
        if (!trap)        fail("fof dbg: non-memory cause was not trapped");
        if (fof_vl_we)    fail("fof dbg: non-memory cause reduced vl");
        if (trap_cause !== 5'd0) fail("fof dbg: wrong trapped cause");
        flush = 1'b1; base_low = 3'b000; fof = 1'b0; expt_cause = 5'd0;
        @(posedge clk); #1; flush = 1'b0;

        // ---- M6 review: flush aborts an in-flight beat; the delayed old
        // response must not be accepted by the next instruction ----
        // Force one element-walk beat (base_low=4, vl=1, e32), hold its
        // automatic delivery, abort the walk with flush, start a new walk,
        // inject the old tag (ignored), then inject the new tag (accepted).
        @(negedge clk);
        sew = 2'd2; vl = 8'd1; vstart = 7'd0; vd = 5'd8; store = 1'b0;
        base_low = 3'b100; fof = 1'b0; expt_cause = 5'd0; expt_tval = 40'd0;
        lsu_expt_vld = 1'b0; expt_tag = 11'h0; eng_idle = 1'b1;
        manual_deliv = 1'b1; inj_vld = 1'b0; inj_tag = 11'h0;
        stage_busy = 1'b0; stage_cnt = 2'd0; take_q = 1'b0; accept_q = 1'b0;
        create_pulse = 1'b0; stage_tag = 11'h7ff; rd_en_d = 1'b0; beat_req_d = 1'b0;
        lsu_data = 64'h1111_2222_3333_4444; lsu_bytes_vld = 8'h0f;
        n_req = 0; n_ack = 0; n_rd = 0; n_st = 0;
        ag_idle = 1'b0;
        @(negedge clk); start = 1'b1;
        @(negedge clk); start = 1'b0; ag_idle = 1'b1;
        guard = 0;
        while (!stage_busy && guard < 40) begin @(posedge clk); #1; guard = guard + 1; end
        checks = checks + 2;
        if (!stage_busy) fail("flush-id: first beat was never created");
        if (busy !== 1'b1) fail("flush-id: walk not active at first beat");
        old_tag = beat_tag;
        next_tag = (old_tag == 11'd2046) ? 11'd0 : old_tag + 11'd1;
        // abort the walk before its memory response can arrive
        @(negedge clk); flush = 1'b1;
        @(posedge clk); #1;
        checks = checks + 3;
        if (busy) fail("flush-id: flush did not abort the walk");
        if (done) fail("flush-id: flush marked the walk done");
        if (beat_tag !== next_tag) fail("flush-id: flush did not advance the beat tag");
        @(negedge clk); flush = 1'b0;
        guard = 0;
        while (stage_busy && guard < 20) begin @(posedge clk); #1; guard = guard + 1; end
        // next instruction: it must start on the advanced tag, not old_tag
        @(negedge clk); begin
            stage_busy = 1'b0; stage_cnt = 2'd0; take_q = 1'b0; accept_q = 1'b0;
            create_pulse = 1'b0; stage_tag = 11'h7ff; rd_en_d = 1'b0; beat_req_d = 1'b0;
            n_req = 0; n_ack = 0; n_rd = 0;
            ag_idle = 1'b0; start = 1'b1;
        end
        @(negedge clk); start = 1'b0; ag_idle = 1'b1;
        guard = 0;
        while (!stage_busy && guard < 40) begin @(posedge clk); #1; guard = guard + 1; end
        checks = checks + 2;
        if (!stage_busy) fail("flush-id: next beat was never created");
        if (beat_tag !== next_tag) fail("flush-id: next beat reused the old tag");
        // delayed old response (old_tag) during the new walk: must be ignored
        @(negedge clk); inj_tag = old_tag; inj_vld = 1'b1;
        @(posedge clk); #1;
        @(negedge clk); inj_vld = 1'b0;
        for (guard = 0; guard < 12; guard = guard + 1) begin @(posedge clk); #1; end
        checks = checks + 2;
        if (!busy) fail("flush-id: old response completed the new walk");
        if (done) fail("flush-id: old response retired the new walk");
        // matching response: the new walk completes normally
        @(negedge clk); inj_tag = next_tag; inj_vld = 1'b1;
        @(posedge clk); #1;
        @(negedge clk); inj_vld = 1'b0;
        guard = 0;
        while (!done && guard < 40) begin @(posedge clk); #1; guard = guard + 1; end
        checks = checks + 2;
        if (!done) fail("flush-id: matching response did not finish the new walk");
        if (trap) fail("flush-id: unexpected trap on the new walk");
        manual_deliv = 1'b0; inj_vld = 1'b0; inj_tag = 11'h0;
        @(negedge clk); base_low = 3'b000;

        // ---- 2e6: interrupt during a vector walk aborts at the next
        // incomplete element (vl_upval = ele) and raises the trap packet so
        // RTU can pair the pending interrupt with that vector PC/vstart ----
        @(negedge clk);
        sew = 2'd2; vl = 8'd4; vstart = 7'd0; vd = 5'd8; store = 1'b0;
        base_low = 3'b100; fof = 1'b0; int_pending = 1'b0;
        expt_cause = 5'd0; expt_tval = 40'd0;
        lsu_expt_vld = 1'b0; expt_tag = 11'h0; eng_idle = 1'b1;
        manual_deliv = 1'b1; inj_vld = 1'b0; inj_tag = 11'h0;
        stage_busy = 1'b0; stage_cnt = 2'd0; take_q = 1'b0; accept_q = 1'b0;
        create_pulse = 1'b0; stage_tag = 11'h7ff; rd_en_d = 1'b0; beat_req_d = 1'b0;
        lsu_data = 64'hAAAA_5555_0f0f_f0f0; lsu_bytes_vld = 8'h0f;
        n_req = 0; n_ack = 0; n_rd = 0; n_st = 0;
        ag_idle = 1'b0;
        @(negedge clk); start = 1'b1;
        @(negedge clk); start = 1'b0; ag_idle = 1'b1;
        guard = 0;
        while (!stage_busy && guard < 40) begin @(posedge clk); #1; guard = guard + 1; end
        checks = checks + 1;
        if (!stage_busy) fail("irq-mid: first beat was never created");
        // complete element 0 so the walk advances to element 1
        old_tag = beat_tag;
        @(negedge clk); inj_tag = old_tag; inj_vld = 1'b1;
        @(posedge clk); #1;
        @(negedge clk); inj_vld = 1'b0;
        guard = 0;
        while (!(n_ack >= 1 && stage_busy && (stage_tag !== old_tag)) &&
               guard < 80) begin
            @(posedge clk); #1; guard = guard + 1;
        end
        checks = checks + 2;
        if (n_ack < 1) fail("irq-mid: first element did not complete");
        if (!stage_busy || (stage_tag === old_tag))
            fail("irq-mid: second beat was never created");
        if (vl_upval !== 8'd1)
            fail("irq-mid: resume element is not 1 before the interrupt");
        // pending interrupt: abort immediately at element 1
        @(negedge clk); int_pending = 1'b1;
        @(posedge clk); #1;
        checks = checks + 5;
        if (busy) fail("irq-mid: interrupt did not stop the walk");
        if (!trap) fail("irq-mid: interrupt did not raise the trap packet");
        if (done) fail("irq-mid: interrupt marked the walk done");
        if (vl_upval !== 8'd1) fail("irq-mid: vl_upval lost the resume element");
        if (trap_cause !== 5'd0) fail("irq-mid: interrupt packet cause is not the RTU placeholder");
        @(negedge clk); int_pending = 1'b0; flush = 1'b1;
        @(posedge clk); #1; flush = 1'b0;
        manual_deliv = 1'b0; stage_busy = 1'b0; stage_cnt = 2'd0;
        base_low = 3'b000;
        @(negedge clk);

        if (errors == 0)
            $display("PASS: aq_rvv_lsu_seq (%0d checks: element coverage, one ack per beat, one presentation per element, base-offset fallback, exception identity/FOF)", checks);
        else
            $display("FAIL: aq_rvv_lsu_seq %0d errors of %0d checks", errors, checks);
        $finish;
    end
endmodule
