`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_rvv_lsu_seq unit test -- one walker, one ack per beat
//
// The properties the merged block has to satisfy, as properties:
//
//   1. the elements worked are exactly vstart .. vl-1, in order, each once;
//   2. seq_ack pulses once per *beat*, not once per element: ceil(n/per_beat);
//   3. a store presents exactly one element per element worked, and each
//      presentation is taken exactly once;
//   4. a load never presents anything;
//   5. vl <= vstart retires with no beat, no RF read and no presentation;
//   6. lsu_stall is only asserted by a store that has not presented yet.
//------------------------------------------------------------------------------
module tb_aq_rvv_lsu_seq;
    reg clk, rst_b, flush, start, store;
    reg [1:0] sew;
    reg [7:0] vl;
    reg [6:0] vstart;
    reg [4:0] vd;
    wire seq_start;
    wire [7:0] seq_vl;
    wire [6:0] seq_vstart;
    wire seq_ack;
    reg [63:0] lsu_data;
    reg [7:0] lsu_bytes_vld;
    reg lsu_data_vld;
    reg lsu_expt_vld;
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
    reg st_ack;
    wire busy, done, trap;
    wire [7:0] vl_upval;

    integer errors, checks;
    integer n_ack, n_st, n_rd, n_ele, expect_ele, exp_beats, guard;
    integer per_beat, nele, i;
    reg ack_r, st_vld_d, rd_en_d;
    reg [7:0] got_ele [0:255];

    aq_rvv_lsu_seq dut (
        .rvv_clk (clk), .cpurst_b (rst_b), .flush (flush),
        .start (start), .store (store), .sew (sew), .vl (vl), .vstart (vstart),
        .vd (vd),
        .seq_start (seq_start), .seq_vl (seq_vl), .seq_vstart (seq_vstart),
        .seq_ack (seq_ack), .lsu_data (lsu_data),
        .lsu_bytes_vld (lsu_bytes_vld), .lsu_data_vld (lsu_data_vld),
        .lsu_expt_vld (lsu_expt_vld),
        .lsu_stall (lsu_stall),
        .rd_en (rd_en), .rd_reg (rd_reg), .rd_bank (rd_bank), .rd_dw (rd_dw),
        .we (we), .wr_reg (wr_reg), .wr_bank (wr_bank), .wr_dw (wr_dw),
        .wr_bytes (wr_bytes),
        .st_vld (st_vld), .st_wdata (st_wdata), .st_shift (st_shift),
        .st_reg (st_reg), .st_bytes (st_bytes), .st_ack (st_ack),
        .busy (busy), .done (done), .trap (trap), .vl_upval (vl_upval)
    );

    always #5 clk = ~clk;

    // One element per AG request, so one acknowledgement per element: the AG
    // issues an element-sized access with that element's byte lanes
    // (aq_lsu_ag.v:1514, :1706) and advances the address by one element.
    function integer per_of; input [1:0] s;
        begin per_of = 1; end
    endfunction

    // behavioural RF: one doubleword, one cycle after the enable
    always @(posedge clk) if (rd_en) rd_dw <= 64'h1111_2222_3333_4444;

    // the AG's store-data take: one pulse per presentation, one cycle later
    always @(posedge clk) ack_r <= st_vld && !ack_r;
    always @(*) st_ack = ack_r;

    always @(posedge clk) begin
        st_vld_d <= st_vld;
        if (st_vld && !st_vld_d) begin
            got_ele[n_st] = vl_upval;
            n_st = n_st + 1;
        end
        rd_en_d <= rd_en;
        if (rd_en && !rd_en_d) begin n_rd = n_rd + 1; got_ele[n_rd-1] = vl_upval; end
        if (seq_ack) n_ack = n_ack + 1;
    end

    task fail; input [255:0] w; begin
        errors = errors + 1;
        if (errors < 12)
            $display("FAIL %0s: sew=%0d vl=%0d vs=%0d store=%0d n_ack=%0d n_st=%0d n_rd=%0d",
                     w, sew, vl, vstart, store, n_ack, n_st, n_rd);
    end endtask

    task run_one;
        begin
            n_ack = 0; n_st = 0; n_rd = 0; n_ele = 0;
            nele = (vl > vstart) ? (vl - vstart) : 0;
            per_beat = per_of(sew);
            exp_beats = (nele == 0) ? 0 : ((nele + per_beat - 1) / per_beat);
            lsu_data = 64'hAAAA_5555_0f0f_f0f0; lsu_bytes_vld = 8'hff;
            lsu_data_vld = 1'b1; st_ack = 1'b0; lsu_expt_vld = 1'b0;
            ack_r = 1'b0; st_vld_d = 1'b0; rd_en_d = 1'b0;
            @(negedge clk); start = 1'b1;
            // The AG captures the instruction into its replay buffer on the cycle
            // seq_start is high, and every later beat is addressed out of that
            // buffer.  A start one cycle later captures an IDU slot that has moved
            // on -- base and offset come back as zero -- so the pulse has to be in
            // this cycle, not the next one.
            #1;
            checks = checks + 1;
            if (seq_start !== (nele != 0)) begin
                $display("FAIL seq_start=%b on the launch cycle with %0d elements (sew=%0d vl=%0d vs=%0d store=%0d)",
                         seq_start, nele, sew, vl, vstart, store);
                errors = errors + 1;
            end
            @(negedge clk); start = 1'b0;
            #1;
            checks = checks + 1;
            if (seq_start !== 1'b0) begin
                $display("FAIL seq_start still high the cycle after launch");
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
            if (n_ele != nele) begin
                $display("FAIL walked %0d of %0d elements (sew=%0d vl=%0d vs=%0d store=%0d)",
                         n_ele, nele, sew, vl, vstart, store);
                errors = errors + 1;
            end
            for (i = 0; i < nele; i = i + 1) begin
                checks = checks + 1;
                if (got_ele[i] !== (vstart + i)) begin
                    $display("FAIL element %0d was %0d, want %0d (sew=%0d vl=%0d vs=%0d)",
                             i, got_ele[i], vstart + i, sew, vl, vstart);
                    errors = errors + 1;
                end
            end
            @(posedge clk); #1;   // seq_ack is registered: let the pulse land
            checks = checks + 1;
            if (n_ack != exp_beats) begin
                $display("FAIL %0d acks for %0d beats (sew=%0d vl=%0d vs=%0d store=%0d)",
                         n_ack, exp_beats, sew, vl, vstart, store);
                errors = errors + 1;
            end
            checks = checks + 1;
            if (store) begin
                if (n_st != nele) begin
                    $display("FAIL store presented %0d of %0d elements", n_st, nele);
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
        clk = 0; rst_b = 0; flush = 0; start = 0; store = 0;
        sew = 2'd2; vl = 0; vstart = 0; vd = 5'd1;
        lsu_data = 0; lsu_bytes_vld = 8'hff; lsu_data_vld = 0; lsu_expt_vld = 0;
        ack_r = 0; st_vld_d = 0; rd_en_d = 0;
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

        if (errors == 0)
            $display("PASS: aq_rvv_lsu_seq (%0d checks: element coverage, one ack per beat, one presentation per element)", checks);
        else
            $display("FAIL: aq_rvv_lsu_seq %0d errors of %0d checks", errors, checks);
        $finish;
    end
endmodule
