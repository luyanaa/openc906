//======================================================================
// aq_lsu_vsplit.v -- unit-stride element sequencer for the LSU vector path
//
// The AG runs one 64-bit beat per EX1 replay.  What it needs from this block
// is therefore not "how many elements are there" but three facts about *this
// beat*: which element index it starts at, how many of its slots are spent,
// and whether the vector ends inside it.  Everything else (address, DTLB,
// PMP, cache, store data, writeback) stays where it already is.
//
//   slot(i)      = (slot0 + i) mod per_beat        i an *absolute* element
//   acc_cnt      = slot(i)                         slots already spent
//   n(i)         = min(per_beat - slot(i), vl - i) elements this beat
//   last         = (i + n(i)) >= vl
//
// Element indices are absolute, i.e. counted from element 0 of the vector
// register group, not from vstart.  Three separate quantities in a vector
// memory walk live in three different coordinate systems, and this module is
// where they are kept apart:
//
//   rf_offset(i)  = i * EEW / 8        position inside the register group.
//                                      Depends on the element index only; a
//                                      misaligned base does not move it.
//   mem_byte(i)   = base_off + i * EEW position inside the access's address
//                                      range.  Depends on base_off.
//   beat(i)       = mem_byte(i) / 8    the doubleword the access touches.
//
// Conflating them is what makes a walk with a non-zero vstart address an
// element that is not the one the sequencer names: `ele - vstart` is relative
// to vstart, while the register group and the memory doubleword both index by
// the absolute element.  `slot0` carries base_off -- the only place where the
// two coordinate systems meet -- and it is captured once, on the first beat.
//
// The doubleword that holds element `i` has to be addressed explicitly too:
// element `vstart` can sit in a later doubleword than element 0 (a misaligned
// base plus a vstart past the boundary), so the first beat's offset within the
// access is `8 * (mem_byte(vstart) / 8) - base_off`, which is exactly the
// distance from the access address to the aligned doubleword, and is never
// negative in address terms (the sum lands on the aligned doubleword itself).
// `start_off` is that value; the AG adds it to the access address in place of
// the instruction's own offset when it issues the first beat.
//
// After the first beat the base the AG installs is that aligned doubleword, so
// every following beat is exactly +8: the memory axis advances one doubleword
// per beat, while the register axis advances n(i) elements.  `step` is 8, not
// n * EEW -- those two are only equal when the beat is full *and* the base is
// doubleword aligned, which is precisely the case that hid the difference.
//
// One beat per EX1 replay, so a beat is one access: ag_pipe_access_size is
// vsew_elem_bytes (aq_lsu_ag.v), the byte-valid mask is the beat's lanes, the
// store data is the beat's doubleword and the load merge is the beat's bytes.
//
// vl <= vstart (including vl == 0) is a vector access with nothing to do: it
// retires with no beat and never touches memory.
//
// M3 (2e2): element-walk mode.  A masked, strided or indexed access is not a
// contiguous doubleword walk -- each element has its own address, decided by
// the sequencer (masked unit-stride: base+i*EEW; strided: base+i*stride;
// indexed: base+index[i]) -- so one beat is one element slot: n = 1 for
// every element from vstart to vl-1, and `ele_idx` still counts the absolute
// element, so `last` and the beat-ack walk order are unchanged.  The
// sequencer acks masked-off slots too (with no access requested), which keeps
// the AG's beat identity aligned with the element index.  The base is never
// re-installed and the offset is supplied by the sequencer (`elem_offset`),
// not stepped here; base_up/offset_up are therefore suppressed in this mode.
//======================================================================
module aq_lsu_vsplit(
    input             rvv_clk,
    input             rst_b,
    input             flush,
    input             start,          // a vector access enters the AG
    input             beat_ack,       // the AG finished the current beat
    input      [1:0]  sew,            // 0=e8, 1=e16, 2=e32, 3=e64
    input      [7:0]  vl,
    input      [6:0]  vstart,
    input      [2:0]  base_off,       // base address bits [2:0]
    input             elem_mode,      // one element slot per beat, offsets external
    output reg        busy,
    output reg        done,
    output reg        last,           // this beat holds the final element
    output reg [7:0]  first_ele,      // first element of this beat (absolute)
    output reg [7:0]  ele_next,       // first element after this beat
    output reg [3:0]  acc_cnt,        // slots of this beat already spent
    output reg [3:0]  per_beat,       // elements in one doubleword
    output reg [6:0]  vl_upval,       // first element NOT completed
    // first beat, relative to the access address: the aligned doubleword that
    // holds element `vstart`.  Combinational, valid on the start cycle -- the
    // AG samples it in place of the instruction's offset for beat 0.
    output     [63:0] start_off,
    // this access has not completed a beat yet: the base is still the
    // instruction's own address, so the AG must add start_off to it
    output            first_beat,
    // the AG's side: where the next beat starts.  The AG addresses a beat as
    // base + offset and re-runs the same request buffer entry for the next one
    // (aq_lsu_ag.v), so these three are the whole handshake.
    output     [63:0] up_offset,      // offset to install, measured from the base
    output            base_up,        // install the current address as the base
    output            offset_up       // install up_offset
);
    reg [7:0] ele_idx;                // absolute element index of this beat
    reg [3:0] slot0;                  // element slots the base wastes
    reg [2:0] base_off_q;             // base address low bits, captured at start
    reg [63:0] cons;                  // bytes consumed since the base was written
    integer   cap, room_ele, n;

    function [3:0] per_beat_of;
        input [1:0] s;
        begin
            case (s)
            2'd0:    per_beat_of = 4'd8;
            2'd1:    per_beat_of = 4'd4;
            2'd2:    per_beat_of = 4'd2;
            default: per_beat_of = 4'd1;
            endcase
        end
    endfunction

    function [2:0] l2_of;
        input [1:0] s;
        begin
            l2_of = {1'b0, s};
        end
    endfunction

    // Combinatorial picture of the beat that starts at `ele_idx`.  After the
    // start edge the captured base offset is used: the AG's first-beat address
    // already contains start_off, so feeding its low bits back here would make
    // start_off depend on itself through ag_addr -> ag_pipe_addr_offset.
    wire       busy_eff    = busy;
    wire [2:0] base_off_e  = busy_eff ? base_off_q : base_off;
    wire [3:0] per_b   = per_beat_of(sew);
    wire [2:0] l2_b    = l2_of(sew);
    wire [3:0] slot0_b = {1'b0, base_off_e} >> l2_b;
    wire [4:0] slot_sum = {1'b0, slot0_b} + {1'b0, ele_idx[3:0]};
    wire [3:0] slot_i  = slot_sum[3:0] & (per_b - 4'd1);

    // Element `vstart`'s byte position inside the access, and the offset of the
    // doubleword that holds it.  Sixteen bits hold the largest case (vstart 255,
    // e64); the subtraction is exact -- base_off + start_off is the aligned
    // doubleword -- so no address goes below the access address.
    wire [15:0] vst_byte  = ({9'b0, vstart} << l2_b) + {13'b0, base_off_e};
    // Below one doubleword the first beat is simply the doubleword the access
    // address already sits in -- offset 0, and the element's own byte position
    // inside it is carried by acc_cnt/base_off, not by the offset.  Above that
    // the offset is the distance to the containing doubleword, 8*j - base_off,
    // which lands the address exactly on the aligned doubleword and is never
    // negative, so no beat is ever addressed below the access.
    wire [63:0] start_off_c = (vst_byte < 16'd8)
                              ? 64'd0
                              : ({48'b0, (vst_byte & 16'hfff8)} - {61'b0, base_off_e});

    assign start_off = start_off_c;
    // The memory axis: one doubleword per beat, always, and a beat only exists
    // if the vector did not end inside the previous one.
    wire [63:0] step = 64'd8;
    wire [63:0] up_offset_c = cons + step;

    assign first_beat = busy && (cons == 64'd0);

    assign base_up   = !elem_mode && busy && beat_ack && (cons == 64'd0);
    assign offset_up = !elem_mode
                    && ((start && !busy && (vl > {1'b0, vstart}))
                        || (busy && beat_ack && (ele_next != first_ele) && !last));
    // On the start cycle the base is still the instruction's own address, so the
    // first offset is the distance to the aligned doubleword; afterwards it is a
    // plain +8 measured from the installed base.
    assign up_offset = busy ? up_offset_c : start_off_c;

    always @(*) begin
        per_beat = per_b;
        acc_cnt  = slot_i;
        cap      = per_b - slot_i;          // slots left in this doubleword
        room_ele = (ele_idx < vl) ? ({24'b0, vl} - {24'b0, ele_idx}) : 0;
        // The elements of one doubleword are one access.  `cap` is what is left
        // of the beat after the slots a misaligned base wasted, so an unaligned
        // base still gets a short first beat and then full ones.  In element
        // walk mode each beat is one element slot, active or masked-off.
        if (elem_mode)
            n    = (room_ele != 0) ? 1 : 0;
        else
            n    = (room_ele != 0) ? ((cap < room_ele) ? cap : room_ele) : 0;
        first_ele = ele_idx;
        ele_next  = ele_idx + n[7:0];
        last      = busy && (n > 0) && (ele_next >= vl);
        vl_upval  = ele_idx[6:0];           // vl <= VLMAX, so seven bits hold it
    end

    always @(posedge rvv_clk or negedge rst_b) begin
        if (!rst_b) begin
            busy   <= 1'b0;
            done   <= 1'b0;
            ele_idx <= 8'd0;
            slot0  <= 4'd0;
            base_off_q <= 3'd0;
            cons   <= 64'd0;
        end else if (flush) begin
            busy   <= 1'b0;
            done   <= 1'b0;
            ele_idx <= 8'd0;
            base_off_q <= 3'd0;
            cons   <= 64'd0;
        end else begin
            if (start && !busy) begin
                ele_idx <= {1'b0, vstart};
                slot0   <= slot0_b;
                base_off_q <= base_off;
                cons    <= 64'd0;
                // vl <= vstart: nothing to do.  The instruction still retires,
                // it just has no beat -- which is the case that has to be
                // explicit, because the alternative (one empty beat) would
                // make a zero-length vector access touch memory.
                if (vl <= {1'b0, vstart}) begin
                    busy <= 1'b0;
                    done <= 1'b1;
                end else begin
                    busy <= 1'b1;
                    done <= 1'b0;
                end
            end else if (busy && beat_ack) begin
                // Advance first, so that on the last beat vl_upval ends up at
                // vl -- "no element outstanding" -- rather than at the first
                // element the last beat carried.
                ele_idx <= ele_next;
                cons    <= cons + step;
                if (ele_next >= vl) begin
                    busy <= 1'b0;
                    done <= 1'b1;
                end
            end
        end
    end
endmodule
