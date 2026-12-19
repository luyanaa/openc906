`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_lsu_vsplit unit test -- exhaustive over (sew, vl, vstart, base offset)
//
// The properties a beat sequencer has to satisfy are structural, so they are
// checked as properties, and the three coordinate systems are kept separate in
// the model exactly as the DUT keeps them apart:
//
//   element axis  the beats cover exactly [vstart, vl): every *absolute*
//                 element index appears once, in order, with no gap, no repeat;
//   memory axis   the beat's address is the doubleword that holds the beat's
//                 first element -- align8(vaddr + i*EEW), which for a
//                 misaligned base is not vaddr + i*EEW;
//   register axis slot(i) = (slot0 + i) mod per_beat, with i absolute, so
//                 acc_cnt names the element's own slot in its own doubleword.
//
// The AG's own address model is reproduced too: it samples start_off for the
// first beat and then walks +8 per beat (base + offset, aq_lsu_ag.v).  The test
// therefore fails if a vstart past a doubleword boundary is ever issued at the
// wrong doubleword, or if the register axis is asked to start at a non-zero
// byte offset inside a bank.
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
wire [63:0] start_off;
wire first_beat;

reg [63:0] ag_base, ag_off, ag_addr, nxt_base, nxt_off;
parameter VBASE = 64'h0000_0000_0000_1000;
integer sew_bytes, rem_ele, bad_addr;

integer errors, s_v, v_v, st_v, o_v;
integer expect_ele, beats, exp_beats, n, cap, slot0, per_b, e, slot, room;
integer last_count, guard;
integer abs_ele, ana, ana_v;

aq_lsu_vsplit dut(
    .rvv_clk(rvv_clk), .rst_b(rst_b), .flush(flush), .start(start),
    .beat_ack(beat_ack), .sew(sew), .vl(vl), .vstart(vstart),
    .base_off(base_off), .elem_mode(1'b0), .busy(busy), .done(done), .last(last),
    .first_ele(first_ele), .ele_next(ele_next), .acc_cnt(acc_cnt),
    .per_beat(per_beat), .vl_upval(vl_upval),
    .start_off(start_off), .first_beat(first_beat),
    .up_offset(up_offset), .base_up(base_up), .offset_up(offset_up));

always #5 rvv_clk = ~rvv_clk;

function integer per_of; input [1:0] s;
  begin per_of = (s == 2'd0) ? 8 : (s == 2'd1) ? 4 : (s == 2'd2) ? 2 : 1; end
endfunction

// the doubleword that holds absolute element `i` of an access at VBASE+base_off
function [63:0] dw_of; input integer i;
  begin
    dw_of = VBASE + (((base_off + i*sew_bytes) / 8) * 8);
  end
endfunction

task run_one;
    begin
        @(negedge rvv_clk); start = 1'b1;
        // the AG samples start_off on the start cycle, in place of the
        // instruction's own offset
        sew_bytes = 1 << sew;
        per_b = per_of(sew);
        slot0 = base_off >> sew;
        rem_ele = (vl > vstart) ? (vl - vstart) : 0;
        if (rem_ele != 0) begin
            // 0 while element `vstart` is still inside the doubleword the
            // access address sits in; otherwise the distance to the containing
            // doubleword.
            ana = base_off + vstart*sew_bytes;
            ana_v = (ana < 8) ? 0 : (((ana / 8) * 8) - base_off);
            if (start_off !== ana_v) begin
                $display("FAIL sew=%0d vl=%0d vst=%0d off=%0d start_off=%0h want %0h",
                         sew, vl, vstart, base_off, start_off, ana_v);
                errors = errors + 1;
            end
        end
        @(negedge rvv_clk); start = 1'b0;

        // The AG installs the first offset when the access enters the pipe; the
        // base is still the access address at that point.
        ag_base = VBASE + base_off;
        ag_off  = 0;
        if (rem_ele != 0) ag_off = start_off;

        expect_ele = 0;   // elements completed, relative to vstart
        beats = 0; guard = 0; last_count = 0;
        exp_beats = 0;
        if (rem_ele != 0) begin
            e = 0;
            while (e < rem_ele) begin
                slot = (slot0 + vstart + e) % per_b;
                cap = per_b - slot;
                n = ((rem_ele - e) < cap) ? (rem_ele - e) : cap;
                e = e + n;
                exp_beats = exp_beats + 1;
            end
        end

        while (!done && guard < 200) begin
            #1;
            if (busy) begin
                abs_ele = vstart + expect_ele;
                if (first_ele !== abs_ele[7:0]) begin
                    $display("FAIL sew=%0d vl=%0d vst=%0d off=%0d beat %0d first=%0d want %0d",
                             sew, vl, vstart, base_off, beats, first_ele, abs_ele);
                    errors = errors + 1;
                end
                if (acc_cnt !== ((slot0 + abs_ele) % per_b)) begin
                    $display("FAIL sew=%0d vl=%0d vst=%0d off=%0d acc=%0d want %0d (abs %0d)",
                             sew, vl, vstart, base_off, acc_cnt,
                             ((slot0 + abs_ele) % per_b), abs_ele);
                    errors = errors + 1;
                end
                if (per_beat !== per_b) begin
                    $display("FAIL sew=%0d per=%0d want %0d", sew, per_beat, per_b);
                    errors = errors + 1;
                end
                cap = per_b - ((slot0 + abs_ele) % per_b);
                room = vl - abs_ele;
                n = (cap < room) ? cap : room;
                if (ele_next !== (abs_ele + n)) begin
                    $display("FAIL sew=%0d vl=%0d vst=%0d next=%0d want %0d",
                             sew, vl, vstart, ele_next, abs_ele + n);
                    errors = errors + 1;
                end
                if (last !== ((abs_ele + n) >= vl)) begin
                    $display("FAIL sew=%0d vl=%0d vst=%0d last=%b at ele %0d+%0d",
                             sew, vl, vstart, last, abs_ele, n);
                    errors = errors + 1;
                end
                if (vl_upval !== abs_ele[6:0]) begin
                    $display("FAIL sew=%0d vl=%0d vst=%0d vl_upval=%0d want %0d",
                             sew, vl, vstart, vl_upval, abs_ele);
                    errors = errors + 1;
                end
                // The AG addresses base+offset and the DC takes the aligned
                // doubleword of it (hint_addr_low), so the property is on the
                // doubleword, not on the low three bits of the address.
                ag_addr = (ag_base + ag_off) & 64'hffff_ffff_ffff_fff8;
                if (ag_addr !== dw_of(abs_ele)) begin
                    $display("FAIL sew=%0d vl=%0d vst=%0d off=%0d beat %0d ag_addr=%0h want %0h (abs %0d)",
                             sew, vl, vstart, base_off, beats, ag_addr,
                             dw_of(abs_ele), abs_ele);
                    errors = errors + 1;
                end
                if (last) last_count = last_count + 1;
                expect_ele = expect_ele + n;
                beats = beats + 1;
            end
            @(negedge rvv_clk); beat_ack = 1'b1;
            #1;
            nxt_base = base_up   ? (ag_base + ag_off) : ag_base;
            nxt_off  = offset_up ? up_offset          : ag_off;
            // expect_ele has already moved past this beat, so it names the
            // element the next beat must start at.
            if (busy && (expect_ele < rem_ele)) begin
                abs_ele = vstart + expect_ele;
                if (((nxt_base + nxt_off) & 64'hffff_ffff_ffff_fff8) !== dw_of(abs_ele)) begin
                    $display("FAIL sew=%0d vl=%0d vst=%0d off=%0d after beat %0d addr=%0h want %0h (base_up=%b offset_up=%b)",
                             sew, vl, vstart, base_off, beats, nxt_base + nxt_off,
                             dw_of(abs_ele), base_up, offset_up);
                    errors = errors + 1;
                end
            end
            if (base_up !== (busy && (beats == 1 && n > 0))) begin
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
        if (rem_ele != 0) begin
            if (expect_ele !== rem_ele) begin
                $display("FAIL sew=%0d vl=%0d vst=%0d covered to %0d want %0d",
                         sew, vl, vstart, expect_ele, rem_ele);
                errors = errors + 1;
            end
            if (beats !== exp_beats) begin
                $display("FAIL sew=%0d vl=%0d vst=%0d beats=%0d want %0d",
                         sew, vl, vstart, beats, exp_beats);
                errors = errors + 1;
            end
            if (vl_upval !== vl[6:0]) begin
                $display("FAIL sew=%0d vl=%0d vst=%0d vl_upval=%0d want %0d",
                         sew, vl, vstart, vl_upval, vl);
                errors = errors + 1;
            end
        end else if (beats !== 0 || done !== 1'b1) begin
            $display("FAIL sew=%0d vl=%0d vst=%0d must retire with no beat (beats=%0d done=%b)",
                     sew, vl, vstart, beats, done);
            errors = errors + 1;
        end
        if (last_count !== ((rem_ele != 0) ? 1 : 0)) begin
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
    repeat (2) @(negedge rvv_clk);
    rst_b = 1;

    for (s_v = 0; s_v < 4; s_v = s_v + 1)
    for (v_v = 0; v_v < 18; v_v = v_v + 1)
    for (st_v = 0; st_v < 18; st_v = st_v + 1)
    for (o_v = 0; o_v < 8; o_v = o_v + 1) begin
        sew = s_v[1:0]; vl = v_v[7:0]; vstart = st_v[6:0]; base_off = o_v[2:0];
        run_one;
    end

    if (errors == 0)
        $display("PASS: aq_lsu_vsplit (element coverage by absolute index, one doubleword per beat, aligned-doubleword addressing for a vstart inside the doubleword)");
    else
        $display("FAIL: aq_lsu_vsplit %0d errors", errors);
    $finish;
end
endmodule
