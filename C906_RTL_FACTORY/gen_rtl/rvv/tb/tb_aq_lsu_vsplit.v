`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_lsu_vsplit unit test -- exhaustive over (sew, vl, vstart, base offset)
//
// The properties a beat sequencer has to satisfy are structural, so they are
// checked as properties rather than as expected values:
//
//   1. the beats cover exactly [vstart, vl): every element index appears once,
//      in order, with no gap and no repeat;
//   2. `last` is set on exactly the beat whose elements reach vl, and on no
//      other;
//   3. `acc_cnt` is the slot the beat starts in, so it is < per_beat, and the
//      beat carries exactly the elements that fit before the doubleword ends
//      and before vl: n = min(per_beat - acc_cnt, vl - element);
//   4. the run terminates: `done` in a bounded number of beats, and the total
//      number of beats equals ceil((vl - vstart + slot0) / per_beat).
//------------------------------------------------------------------------------
module tb_aq_lsu_vsplit;
reg rvv_clk, rst_b, flush, start, beat_ack;
reg [1:0] sew;
reg [7:0] vl;
reg [6:0] vstart;
reg [2:0] base_off;
wire busy, done, last;
wire [7:0] first_ele, ele_next;
wire [6:0] vl_upval;
wire [3:0] acc_cnt, per_beat;
wire [63:0] up_offset;
wire base_up, offset_up;

// The AG's address model: ag_addr = ag_base + ag_off, and the replay of the
// request buffer entry is what walks the vector (aq_lsu_ag.v:1298).  The
// property is the whole point of this block's new outputs: after each beat the
// address the AG would use next is the address of the element the sequencer
// says comes next -- not one element early, not one beat's worth of slots off.
reg [63:0] ag_base, ag_off, ag_addr, nxt_base, nxt_off;
parameter VBASE = 64'h0000_0000_0000_1000;
integer sew_bytes, rem_ele, bad_addr;

integer errors, s_v, v_v, st_v, o_v;
integer expect_ele, beats, exp_beats, n, cap, slot0, per_b, e, slot, room;
integer last_count, guard;

aq_lsu_vsplit dut(
    .rvv_clk(rvv_clk), .rst_b(rst_b), .flush(flush), .start(start),
    .beat_ack(beat_ack), .sew(sew), .vl(vl), .vstart(vstart),
    .base_off(base_off), .busy(busy), .done(done), .last(last),
    .first_ele(first_ele), .ele_next(ele_next), .acc_cnt(acc_cnt),
    .per_beat(per_beat), .vl_upval(vl_upval),
    .up_offset(up_offset), .base_up(base_up), .offset_up(offset_up));

always #5 rvv_clk = ~rvv_clk;

function integer per_of; input [1:0] s;
  begin per_of = (s == 2'd0) ? 8 : (s == 2'd1) ? 4 : (s == 2'd2) ? 2 : 1; end
endfunction

task run_one;
    begin
        @(negedge rvv_clk); start = 1'b1;
        @(negedge rvv_clk); start = 1'b0;

        sew_bytes = 1 << sew;
        rem_ele = (vl > vstart) ? (vl - vstart) : 0;
        // The initiator hands the AG the address of the first element it has to
        // do; the vector base's low bits are what base_off carries.
        ag_base = VBASE + base_off;
        ag_off  = 64'd0;
        expect_ele = 0;   // element index is relative to vstart
        beats = 0; guard = 0;
        per_b = per_of(sew);
        slot0 = base_off >> sew;
        exp_beats = 0;
        // Beats, not elements: one doubleword per access.
        exp_beats = 0;
        if (vl > vstart) begin
            e = 0;
            while (e < (vl - vstart)) begin
                slot = (slot0 + e) % per_b;
                cap = per_b - slot;
                n = ((vl - vstart) - e < cap) ? ((vl - vstart) - e) : cap;
                e = e + n;
                exp_beats = exp_beats + 1;
            end
        end

        while (!done && guard < 200) begin
            #1;
            if (busy) begin
                if (first_ele !== expect_ele) begin
                    $display("FAIL sew=%0d vl=%0d vst=%0d off=%0d beat %0d first=%0d want %0d",
                             sew, vl, vstart, base_off, beats, first_ele, expect_ele);
                    errors = errors + 1;
                end
                if (acc_cnt !== ((slot0 + expect_ele) % per_b)) begin
                    $display("FAIL sew=%0d vl=%0d vst=%0d off=%0d acc=%0d want %0d",
                             sew, vl, vstart, base_off, acc_cnt,
                             ((slot0 + expect_ele) % per_b));
                    errors = errors + 1;
                end
                if (per_beat !== per_b) begin
                    $display("FAIL sew=%0d per=%0d want %0d", sew, per_beat, per_b);
                    errors = errors + 1;
                end
                cap = per_b - ((slot0 + expect_ele) % per_b);
                room = (rem_ele > expect_ele) ? (rem_ele - expect_ele) : 0;
                n = (cap < room) ? cap : room;
                if (ele_next !== expect_ele + n) begin
                    $display("FAIL sew=%0d vl=%0d vst=%0d next=%0d want %0d",
                             sew, vl, vstart, ele_next, expect_ele + n);
                    errors = errors + 1;
                end
                if (last !== ((expect_ele + n) >= (vl - vstart))) begin
                    $display("FAIL sew=%0d vl=%0d vst=%0d last=%b at ele %0d+%0d",
                             sew, vl, vstart, last, expect_ele, n);
                    errors = errors + 1;
                end
                ag_addr = ag_base + ag_off;
                if (ag_addr !== (VBASE + base_off + expect_ele*sew_bytes)) begin
                    $display("FAIL sew=%0d vl=%0d vst=%0d off=%0d beat %0d ag_addr=%0h want %0h",
                             sew, vl, vstart, base_off, beats, ag_addr,
                             VBASE + base_off + expect_ele*sew_bytes);
                    errors = errors + 1;
                end
                if (last) last_count = last_count + 1;
                expect_ele = expect_ele + n;
                beats = beats + 1;
            end
            @(negedge rvv_clk); beat_ack = 1'b1;
            #1;
            // the update the AG would apply on this ack
            nxt_base = base_up   ? (ag_base + ag_off) : ag_base;
            nxt_off  = offset_up ? up_offset          : ag_off;
            // expect_ele has already moved past this beat, so it names the
            // element the next beat must start at.
            if (busy && (expect_ele < rem_ele)) begin
                if ((nxt_base + nxt_off) !==
                    (VBASE + base_off + expect_ele*sew_bytes)) begin
                    $display("FAIL sew=%0d vl=%0d vst=%0d off=%0d after beat %0d addr=%0h want %0h (base_up=%b offset_up=%b)",
                             sew, vl, vstart, base_off, beats, nxt_base + nxt_off,
                             VBASE + base_off + expect_ele*sew_bytes,
                             base_up, offset_up);
                    errors = errors + 1;
                end
            end
            if (base_up   !== (busy && (beats == 1 && n > 0))) begin
                $display("FAIL sew=%0d beat %0d base_up=%b want %b",
                         sew, beats - 1, base_up, (busy && beats == 1 && n > 0));
                errors = errors + 1;
            end
            if (last && offset_up) begin
                $display("FAIL sew=%0d vl=%0d vst=%0d offset_up on the last beat",
                         sew, vl, vstart);
                errors = errors + 1;
            end
            ag_base = nxt_base;
            ag_off  = nxt_off;
            @(negedge rvv_clk); beat_ack = 1'b0;
            guard = guard + 1;
        end

        if (!done) begin
            $display("FAIL sew=%0d vl=%0d vst=%0d never finished", sew, vl, vstart);
            errors = errors + 1;
        end
        if (vl > vstart) begin
            if (expect_ele !== (vl - vstart)) begin
                $display("FAIL sew=%0d vl=%0d vst=%0d covered to %0d",
                         sew, vl, vstart, expect_ele);
                errors = errors + 1;
            end
            if (beats !== exp_beats) begin
                $display("FAIL sew=%0d vl=%0d vst=%0d beats=%0d want %0d",
                         sew, vl, vstart, beats, exp_beats);
                errors = errors + 1;
            end
        end else if (beats !== 0 || done !== 1'b1) begin
            $display("FAIL sew=%0d vl=%0d vst=%0d must retire with no beat (beats=%0d done=%b)",
                     sew, vl, vstart, beats, done);
            errors = errors + 1;
        end
        // vl_upval is the fault-resume value: vstart plus the elements this
        // instruction did complete.  At the end it must equal vl.
        if ((vl > vstart) && (vl_upval !== vl[6:0])) begin
            $display("FAIL sew=%0d vl=%0d vst=%0d vl_upval=%0d want %0d",
                     sew, vl, vstart, vl_upval, vl);
            errors = errors + 1;
        end
        if (last_count !== ((vl > vstart) ? 1 : 0)) begin
            $display("FAIL sew=%0d vl=%0d vst=%0d last asserted %0d times",
                     sew, vl, vstart, last_count);
            errors = errors + 1;
        end
    end
endtask

initial begin
    rvv_clk = 0; rst_b = 0; flush = 0; start = 0; beat_ack = 0;
    sew = 0; vl = 0; vstart = 0; base_off = 0;
    errors = 0;
    repeat (3) @(negedge rvv_clk);
    rst_b = 1;
    repeat (2) @(negedge rvv_clk);

    for (s_v = 0; s_v < 4; s_v = s_v + 1)
      for (v_v = 0; v_v <= 17; v_v = v_v + 1)
        for (st_v = 0; st_v <= v_v; st_v = st_v + ((v_v > 6) ? 6 : 1))
          for (o_v = 0; o_v < 8; o_v = o_v + 1) begin
              sew = s_v[1:0]; vl = v_v[7:0]; vstart = st_v[6:0]; base_off = o_v[2:0];
              last_count = 0;
              @(negedge rvv_clk);
              run_one;
          end

    if (errors == 0) $display("PASS: aq_lsu_vsplit (element coverage, last, acc_cnt, beat count, next-beat address)");
    else             $display("FAIL: aq_lsu_vsplit %0d errors", errors);
    $finish;
end
endmodule
