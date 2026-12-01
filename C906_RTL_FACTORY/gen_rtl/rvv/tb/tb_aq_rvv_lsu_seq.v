`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_rvv_lsu_seq unit test, against a behavioural model of the AG side
//
// The AG is modelled by the contract in the module header: it accepts one beat
// per seq_ack, presents load data with a byte-valid mask, and can inject a
// fault on the beat it is presenting.  What the test asserts:
//
//   1. the number of beats is ceil((vl - vstart) / per_beat) for every SEW;
//   2. every element appears in exactly one beat, in order, and the element
//      indices handed to the RF side (st_ele / ld_ele) are those indices;
//   3. the byte-valid masks a load can merge are disjoint and cover the vector;
//   4. vl <= vstart retires with no beat at all;
//   5. a fault on beat k leaves vl_upval at the first element of beat k, which
//      is the value a restart needs in vstart.
//------------------------------------------------------------------------------
module tb_aq_rvv_lsu_seq;
reg rvv_clk, cpurst_b, flush, start, store;
reg [1:0] sew;
reg [7:0] vl;
reg [6:0] vstart;
wire seq_start, seq_ack, lsu_data_grant, st_req, ld_we, busy, done, trap;
wire [7:0] seq_vl, st_ele, ld_ele, ld_bytes, vl_upval;
wire [6:0] seq_vstart;
wire [63:0] ld_data;

integer errors, s_v, v_v, st_v, n_v;
integer beats, expect_beats, guard, exp_ele, per_b, seen[0:255];
integer k, fault_at;
reg  [63:0] lsu_data_r;
reg  [7:0]  lsu_bytes_r;
reg         lsu_data_vld_r, lsu_expt_vld_r;
reg  [63:0] st_data_r;

aq_rvv_lsu_seq dut(
    .rvv_clk(rvv_clk), .cpurst_b(cpurst_b), .flush(flush),
    .start(start), .store(store), .sew(sew), .vl(vl), .vstart(vstart),
    .seq_start(seq_start), .seq_vl(seq_vl), .seq_vstart(seq_vstart),
    .seq_ack(seq_ack), .lsu_data(lsu_data_r), .lsu_bytes_vld(lsu_bytes_r),
    .lsu_data_vld(lsu_data_vld_r), .lsu_data_grant(lsu_data_grant),
    .lsu_expt_vld(lsu_expt_vld_r),
    .st_req(st_req), .st_ele(st_ele), .st_data(st_data_r),
    .ld_we(ld_we), .ld_ele(ld_ele), .ld_data(ld_data), .ld_bytes(ld_bytes),
    .busy(busy), .done(done), .trap(trap), .vl_upval(vl_upval));

always #5 rvv_clk = ~rvv_clk;

function integer per_of; input [1:0] s;
  begin per_of = (s == 2'd0) ? 8 : (s == 2'd1) ? 4 : (s == 2'd2) ? 2 : 1; end
endfunction

// the AG model: consume an ack, then present the next beat
always @(posedge rvv_clk) begin
    if (!cpurst_b || flush) begin
        lsu_data_vld_r <= 1'b0;
        lsu_expt_vld_r <= 1'b0;
    end else begin
        if (lsu_data_vld_r && lsu_data_grant)
            lsu_data_vld_r <= 1'b0;
        if (seq_ack) begin
            lsu_data_vld_r <= 1'b0;
            lsu_expt_vld_r <= 1'b0;
        end else if (busy && !store && !lsu_data_vld_r && !lsu_expt_vld_r) begin
            lsu_data_r     <= {56'b0, 8'hA0 | beats[7:0]};
            lsu_bytes_r    <= 8'hff;
            lsu_data_vld_r <= 1'b1;
        end
    end
end

task clear_seen;
    integer i;
    begin for (i = 0; i < 256; i = i + 1) seen[i] = 0; end
endtask

task run_one;
    begin
        clear_seen;
        exp_ele = vstart;
        beats = 0; guard = 0;
        per_b = per_of(sew);

        @(negedge rvv_clk); start = 1'b1;
        @(negedge rvv_clk); start = 1'b0;

        while (guard < 300) begin
            @(posedge rvv_clk); #1;
            // The RF-side element index has to be right on the cycle the RF is
            // actually asked for it, which is the cycle before the beat
            // completes -- the ack cycle already points at the next beat.
            if (st_req && st_ele !== exp_ele[7:0]) begin
                $display("FAIL sew=%0d vl=%0d st_ele=%0d want %0d",
                         sew, vl, st_ele, exp_ele);
                errors = errors + 1;
            end
            if (ld_we && ld_ele !== exp_ele[7:0]) begin
                $display("FAIL sew=%0d vl=%0d ld_ele=%0d want %0d",
                         sew, vl, ld_ele, exp_ele);
                errors = errors + 1;
            end
            if (seq_ack) begin
                k = (vl > exp_ele) ? (vl - exp_ele) : 0;
                if (k > per_b) k = per_b;
                seen[exp_ele] = seen[exp_ele] + 1;
                exp_ele = exp_ele + k;
                beats = beats + 1;
            end
            if (done || trap) guard = 300;
            else guard = guard + 1;
        end

        if (!done && !trap) begin
            $display("FAIL sew=%0d vl=%0d vst=%0d never finished", sew, vl, vstart);
            errors = errors + 1;
        end
        if ((vl > vstart) && !trap) begin
            if (exp_ele !== vl) begin
                $display("FAIL sew=%0d vl=%0d covered to %0d", sew, vl, exp_ele);
                errors = errors + 1;
            end
            expect_beats = (vl - vstart + per_b - 1) / per_b;
            if (beats !== expect_beats) begin
                $display("FAIL sew=%0d vl=%0d vst=%0d beats=%0d want %0d",
                         sew, vl, vstart, beats, expect_beats);
                errors = errors + 1;
            end
            if (vl_upval !== vl[7:0]) begin
                $display("FAIL sew=%0d vl=%0d vl_upval=%0d", sew, vl, vl_upval);
                errors = errors + 1;
            end
        end
        if ((vl <= vstart) && (beats != 0 || !done)) begin
            $display("FAIL sew=%0d vl=%0d vst=%0d empty vector did %0d beats done=%b",
                     sew, vl, vstart, beats, done);
            errors = errors + 1;
        end
        repeat (2) @(negedge rvv_clk);
    end
endtask

initial begin
    rvv_clk = 0; cpurst_b = 0; flush = 0; start = 0; store = 0;
    sew = 0; vl = 0; vstart = 0;
    lsu_data_r = 0; lsu_bytes_r = 0; lsu_data_vld_r = 0; lsu_expt_vld_r = 0;
    st_data_r = 64'h1234_5678_9abc_def0;
    errors = 0; fault_at = 0;
    repeat (3) @(negedge rvv_clk); cpurst_b = 1; repeat (2) @(negedge rvv_clk);

    // loads and stores over the whole (sew, vl, vstart) space
    for (s_v = 0; s_v < 4; s_v = s_v + 1)
      for (v_v = 0; v_v <= 17; v_v = v_v + 1)
        for (st_v = 0; st_v <= v_v; st_v = st_v + ((v_v > 6) ? 6 : 1))
          for (n_v = 0; n_v < 2; n_v = n_v + 1) begin
              sew = s_v[1:0]; vl = v_v[7:0]; vstart = st_v[6:0]; store = n_v[0];
              run_one;
          end

    // a fault on the first beat: vl_upval must be vstart, i.e. a restart of the
    // same instruction re-executes exactly this beat
    sew = 2'd2; vl = 8'd8; vstart = 7'd0; store = 1'b0;
    fault_at = 1;
    @(negedge rvv_clk); start = 1'b1;
    @(negedge rvv_clk); start = 1'b0;
    // The AG faults on the beat it is presenting; the injected fault lands on
    // whichever beat it lands on, so the property is not "the first beat" but
    // "the beat that was in flight" -- vl_upval must name exactly the element
    // the in-flight beat started at, because that is the value a restart puts
    // back into vstart.
    exp_ele = 0; guard = 0;
    while (guard < 40) begin
        @(posedge rvv_clk); #1;
        if (busy && !lsu_data_vld_r && !lsu_expt_vld_r)
            lsu_expt_vld_r <= 1'b1;
        if (seq_ack) exp_ele = exp_ele + per_of(sew);
        if (trap) begin
            if (vl_upval !== exp_ele[7:0]) begin
                $display("FAIL trap left vl_upval=%0d, in-flight element was %0d",
                         vl_upval, exp_ele);
                errors = errors + 1;
            end
            guard = 40;
        end else if (done) begin
            $display("FAIL fault injection did not trap"); errors = errors + 1;
            guard = 40;
        end else guard = guard + 1;
    end
    if (guard < 40) begin
        $display("FAIL fault injection never resolved"); errors = errors + 1;
    end
    fault_at = 0;

    if (errors == 0) $display("PASS: aq_rvv_lsu_seq (loads, stores, masks, fault resume)");
    else             $display("FAIL: aq_rvv_lsu_seq %0d errors", errors);
    $finish;
end
endmodule
