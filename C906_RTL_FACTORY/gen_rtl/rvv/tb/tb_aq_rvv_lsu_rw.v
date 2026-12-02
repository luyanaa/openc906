//======================================================================
// tb_aq_rvv_lsu_rw.v -- one element through the RF port, both directions
//
// A behavioural RF with the latency the existing client assumes (data one cycle
// after the enable, aq_rvv_mem_unit.v:109-130) and a byte pattern that depends
// on (register, bank, byte), so an element read from the wrong doubleword cannot
// match by accident.
//
// Claims:
//   store: ele_vld pulses once, one cycle after the read, and ele_data is the
//          element's own bytes, right justified, with nothing from its
//          neighbours -- for e8 the other seven bytes of the doubleword must be
//          gone;
//   load:  one write, to the register and bank the read came from, and wr_dw is
//          the old doubleword with the element's bytes taken from the beat at
//          (off%8 + j - beat_shift) and put back at (off%8 + j) -- the merge is
//          not a byte-for-byte copy of the beat, because the beat is rotated to
//          its first element while the mask is relative to the element;
//   both:  busy is high for the read cycle and the one after it, and the block
//          returns to idle on its own so a sequencer can issue the next element;
//   flush abandons the element without writing.
//
// The negative control lives outside this file: shifting the element out by the
// element index instead of by its byte offset (the classic version of this bug)
// fails the store checks for every SEW above e8.
//======================================================================
`timescale 1ns/1ps

module tb_aq_rvv_lsu_rw;

    reg         clk, rst_b, flush;
    reg         req_vld, req_store;
    reg  [1:0]  sew;
    reg  [7:0]  ele;
    reg  [4:0]  vd;
    reg  [63:0] ld_data;
    reg  [7:0]  ld_bytes;
    reg  [2:0]  beat_shift;
    reg         ld_vld;
    wire        rd_en;
    wire [4:0]  rd_reg;
    wire        rd_bank;
    reg  [63:0] rd_dw;
    wire        we;
    wire [4:0]  wr_reg;
    wire        wr_bank;
    wire [63:0] wr_dw;
    wire [7:0]  wr_bytes;
    wire [63:0] ele_data;
    wire        ele_vld;
    wire        busy;
    wire        done;

    integer errors, checks;
    reg [63:0] old_read;
    reg         captured;

    aq_rvv_lsu_rw dut (
        .rvv_clk (clk), .cpurst_b (rst_b), .flush (flush),
        .req_vld (req_vld), .req_store (req_store),
        .sew (sew), .ele (ele), .vd (vd),
        .ld_data (ld_data), .ld_bytes (ld_bytes), .beat_shift (beat_shift),
        .ld_vld (ld_vld),
        .rd_en (rd_en), .rd_reg (rd_reg), .rd_bank (rd_bank), .rd_dw (rd_dw),
        .we (we), .wr_reg (wr_reg), .wr_bank (wr_bank),
        .wr_dw (wr_dw), .wr_bytes (wr_bytes),
        .ele_data (ele_data), .ele_vld (ele_vld),
        .busy (busy), .done (done)
    );

    // ---- behavioural RF ---------------------------------------------------
    function [7:0] byte_of;
        input [4:0] r;
        input       b;
        input integer i;
        begin
            byte_of = 8'h10 * r + (b ? 8'h80 : 8'h00) + i[7:0];
        end
    endfunction

    function [63:0] rf_word;
        input [4:0] r;
        input       b;
        integer i;
        begin
            for (i = 0; i < 8; i = i + 1)
                rf_word[i*8 +: 8] = byte_of(r, b, i);
        end
    endfunction

    // The port shows the word only while its enable is high, exactly as the core
    // gates it; the block has to capture it in that cycle.
    always @(*)
        rd_dw = rd_en ? rf_word(rd_reg, rd_bank) : 64'b0;

    // ---- bookkeeping ------------------------------------------------------
    integer n_we, n_ev, i, k, nbytes, off, bj, sj;
    reg [63:0] exp_ele, exp_wr, old_dw, exp_bits;
    reg [7:0]  exp_mask;

    // The expected merge, shared by every case: element byte j is beat byte
    // (off%8 + j), it sits at ld_data position (off%8 + j - beat_shift) because
    // the doubleword is rotated by the beat's first element, and it belongs at
    // bank byte (off%8 + j).  With beat_shift 0 this is the case the R2b walk
    // measured -- the doubleword arrives with its bytes at their own positions
    // and the element is one half of it.
    task calc_exp;
        begin
            exp_mask = 8'h00;
            exp_wr   = old_dw;
            for (i = 0; i < 8; i = i + 1) begin
                bj = i - (off % 8);
                sj = (off % 8) + bj - beat_shift;
                if ((bj >= 0) && (bj < 8) && (sj >= 0) && (sj < 8) && ld_bytes[bj]) begin
                    exp_mask[i]      = 1'b1;
                    exp_wr[i*8 +: 8] = ld_data[sj*8 +: 8];
                end
            end
        end
    endtask

    task fail;
        input [255:0] what;
        begin
            errors = errors + 1;
            if (errors < 12)
                $display("FAIL %0s: sew=%0d ele=%0d vd=%0d st=%b ele_data=%h exp=%h",
                         what, sew, ele, vd, req_store, ele_data, exp_ele);
        end
    endtask

    always @(posedge clk) begin
        if (we)     n_we = n_we + 1;
        if (ele_vld) n_ev = n_ev + 1;
    end

    task run_one;
        input [1:0] s;
        input [7:0] e;
        input [4:0] r;
        input       st;
        begin
            sew = s; ele = e; vd = r; req_store = st;
            off = e * (1 << s);
            nbytes = 1 << s;
            // expected element: the bytes at off%8 .. +nbytes of the doubleword
            ele = e;
            old_dw = rf_word(vd + (off/16), (off%16)/8);
            // the element's own bits: nbytes bytes, not nbytes bits
            exp_ele = old_dw >> ((off%8)*8);
            exp_bits = (nbytes == 8) ? {64{1'b1}}
                                     : ({64{1'b1}} >> (64 - nbytes*8));
            exp_ele = exp_ele & exp_bits;
            calc_exp;
            n_we = 0; n_ev = 0;
            // req is held across a posedge, which is where the block samples it
            req_vld = 1'b1;
            @(posedge clk); #1;
            req_vld = 1'b0;
            checks = checks + 4;
            if (!busy) fail("busy after start");
            if (n_we != 0 || n_ev != 0) fail("early action");
            if (rd_reg !== (vd + (off/16)) % 32) fail("rd_reg");
            if (rd_bank !== ((off%16)/8))        fail("rd_bank");
            // the port returns data one cycle after the enable
            @(posedge clk); #1;
            checks = checks + 1;
            if (n_we + n_ev != 0) fail("action before the data arrives");
            // A load merges into a registered doubleword and writes from its own
            // state, because `we` is registered and the data has to be there on
            // that edge; a store still presents the element here.
            if (!st) begin
                checks = checks + 1;
                if (we || ele_vld) fail("action before the merge is registered");
                @(posedge clk); #1;
            end
            // ... and the block acts on it in the cycle after that.  The action
            // is a one-cycle pulse on we or ele_vld, so it is sampled as a wire
            // here and counted by the monitor one posedge later.
            @(posedge clk); #1;
            checks = checks + 1;
            if ((we ^ ele_vld) !== 1'b1) fail("exactly one action");
            if (st) begin
                checks = checks + 2;
                if (!ele_vld) fail("store did not present the element");
                if (ele_data !== exp_ele) fail("store element");
            end
            else begin
                checks = checks + 4;
                if (!we) fail("load did not write");
                if (wr_dw !== exp_wr) fail("load merge");
                if (wr_bytes !== exp_mask) fail("wr_bytes");
                if (wr_reg !== rd_reg || wr_bank !== rd_bank) begin
                    errors = errors + 1;
                    if (errors < 12)
                        $display("FAIL write back: wr=%0d/%b rd=%0d/%b sew=%0d ele=%0d vd=%0d",
                                 wr_reg, wr_bank, rd_reg, rd_bank, sew, ele, vd);
                end
            end
            @(posedge clk); #1;
            checks = checks + 2;
            if (n_we + n_ev != 1) fail("one pulse, counted once");
            if (busy) fail("busy released");
        end
    endtask

    integer s_i, e_i, v_i;

    initial begin
        errors = 0; checks = 0; n_we = 0; n_ev = 0;
        clk = 1'b0; rst_b = 1'b0; flush = 1'b0;
        req_vld = 1'b0; req_store = 1'b0; sew = 2'd2; ele = 8'd0; vd = 5'd0;
        ld_data = 64'hdead_beef_0f0f_f0f0; ld_bytes = 8'h00;
        beat_shift = 3'd0;
        ld_vld = 1'b1;
        #3 rst_b = 1'b1;
        forever #5 clk = ~clk;
    end

    initial begin
        integer dummy;
        dummy = 0;
        #8;
        for (s_i = 0; s_i < 4; s_i = s_i + 1) begin
            for (e_i = 0; e_i < 16; e_i = e_i + 1) begin
                for (v_i = 0; v_i < 32; v_i = v_i + 7) begin
                    // a full beat of loaded bytes for the load direction, and a
                    // single lane for a partial beat
                    ld_bytes = 8'hff;
                    run_one(s_i[1:0], e_i[7:0], v_i[4:0], 1'b1);
                    run_one(s_i[1:0], e_i[7:0], v_i[4:0], 1'b0);
                    ld_bytes = 8'h18;
                    run_one(s_i[1:0], e_i[7:0], v_i[4:0], 1'b0);
                    // the R2b shape: one e32 element, its mask relative to
                    // itself, the doubleword at its own positions
                    ld_bytes = 8'h0f;
                    run_one(s_i[1:0], e_i[7:0], v_i[4:0], 1'b0);
                end
            end
        end

        // The beat's data arrives late.  Three things have to hold, and each is a
        // way the block can be wrong:
        //   - nothing is written while the beat is missing, however many cycles
        //     that is (merging in S_RESP instead of waiting writes early);
        //   - the merge uses the doubleword the read returned, not whatever the
        //     port shows while it waits (not latching writes the wrong bytes);
        //   - every byte is one of the two -- the beat's or the old value.
        sew = 2'd2; ele = 8'd1; vd = 5'd4; req_store = 1'b0;
        ld_bytes = 8'h0f; ld_data = 64'hA5A5_5A5A_1122_3344;
        ld_vld = 1'b0; n_we = 0; beat_shift = 3'd0;
        req_vld = 1'b1;
        @(posedge clk); #1; req_vld = 1'b0;
        // S_RD, then S_RESP -- which is where the block takes the read value
        repeat (2) begin
            @(posedge clk); #1;
            checks = checks + 1;
            if (n_we != 0) fail("wrote before the beat was even expected");
        end
        off = 4;                                          // e32, element 1
        old_read = rf_word(vd + (off/16), (off%16)/8);    // what the read returned
        // now the port moves on, and the block must not care
        repeat (3) begin
            // the port drops as soon as the enable does, which is exactly the
            // abuse the block must survive
            @(posedge clk); #1;
            checks = checks + 1;
            if (n_we != 0) fail("wrote while the beat was missing");
        end
        ld_vld = 1'b1;
        // S_MERGE registers the merge, S_WR raises the enable, and the monitor
        // counts that enable one posedge after it is raised: three edges.
        @(posedge clk); #1;
        @(posedge clk); #1;
        @(posedge clk); #1;
        checks = checks + 1;
        if (n_we != 1) fail("did not write when the beat arrived");
        // the same rule as everywhere else, with the doubleword at its own
        // positions and the element at offset 4: the element's bytes are then the
        // top half of the doubleword and belong at the top half of the bank
        old_dw = old_read;      // the merge is against what the read returned
        calc_exp;
        checks = checks + 1;
        if (exp_mask !== 8'hf0) fail("expected the top half to be written");
        for (i = 0; i < 8; i = i + 1) begin
            checks = checks + 1;
            if (exp_mask[i]) begin
                if (wr_dw[i*8 +: 8] !== ld_data[(i - beat_shift)*8 +: 8])
                    fail("merged byte did not take the beat's data");
            end
            else begin
                if (wr_dw[i*8 +: 8] !== old_read[i*8 +: 8])
                    fail("merge did not keep the old doubleword's byte");
            end
        end

        // the element mask is bits, not byte enables: an e32 element whose low
        // byte has bits above its own size must keep them
        beat_shift = 3'd0;
        for (s_i = 0; s_i < 4; s_i = s_i + 1) begin
            ld_bytes = 8'hff;
            run_one(s_i[1:0], 8'd0, 5'd4, 1'b1);   // store: ele_data = the element
        end

        // the general form: a beat the DC aligned to an element at offset 4, so
        // the element's bytes are the top half of the doubleword and the two
        // halves must not be confused
        beat_shift = 3'd4;
        ld_bytes   = 8'h0f;
        run_one(2'd2, 8'd1, 5'd4, 1'b0);
        beat_shift = 3'd0;

        // flush abandons the element
        sew = 2'd2; ele = 8'd3; vd = 5'd4; req_store = 1'b0; ld_bytes = 8'hff;
        n_we = 0;
        req_vld = 1'b1; #1; req_vld = 1'b0;
        @(posedge clk); #1;
        flush = 1'b1;
        @(posedge clk); #1;
        flush = 1'b0;
        checks = checks + 2;
        if (n_we != 0) fail("flush wrote");
        if (busy)      fail("flush did not release");

        $display("tb_aq_rvv_lsu_rw: %0d checks, %0d errors", checks, errors);
        if (errors == 0) $display("PASS tb_aq_rvv_lsu_rw");
        else             $display("FAIL tb_aq_rvv_lsu_rw: %0d errors", errors);
        $finish;
    end

endmodule
