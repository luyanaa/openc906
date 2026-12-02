//======================================================================
// aq_lsu_vsplit.v -- unit-stride element sequencer for the LSU vector path
//
// The AG runs one 64-bit beat per EX1 replay.  What it needs from this block
// is therefore not "how many elements are there" but three facts about *this
// beat*: which element index it starts at, how many of its slots are spent,
// and whether the vector ends inside it.  Everything else (address, DTLB,
// PMP, cache, store data, writeback) stays where it already is.
//
//   slot(i)   = (offset_in_beat + i) mod per_beat
//   acc_cnt   = slot(i)                                  slots already spent
//   n(i)      = 1                                        elements this beat
//   last      = (i + n(i)) >= vl
//
// One element per beat, not one doubleword.  Everything the spelling above
// cannot say is decided by what the AG actually issues: ag_pipe_access_size is
// vsew_elem_bytes (aq_lsu_ag.v:1514), the byte-valid mask is one element's lanes
// (bytes_vld_vmask = vsew_elem_mask), the store data is one element already
// shifted (aq_rvv_lsu_wdata), and the load merge is one element's bytes
// (aq_rvv_lsu_rw).  A beat that carried per_beat elements would skip
// per_beat - 1 of them, because the address advances by n * sew and the access
// only ever covers one element.
//
// `offset_in_beat` is the base address's byte offset inside the doubleword,
// divided by the element size, so a base that is not doubleword aligned
// wastes the low slots of the first beat instead of reading past it.
//
// The element count is the architectural vl minus vstart: elements below
// vstart are not re-executed, they are simply not part of this instruction's
// remaining work, which is what makes resume after a fault a restart of this
// sequencer with a different vstart rather than a new mechanism.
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
    output reg        busy,
    output reg        done,
    output reg        last,           // this beat holds the final element
    output reg [7:0]  first_ele,      // element index this beat starts at
    output reg [7:0]  ele_next,       // element index after this beat
    output reg [3:0]  acc_cnt,        // slots of this beat already spent
    output reg [3:0]  per_beat,       // elements in one doubleword
    output reg [6:0]  vl_upval,       // first element NOT completed
    // the AG's side: where the next beat starts.  The AG addresses a beat as
    // base + offset and re-runs the same request buffer entry for the next one
    // (aq_lsu_ag.v:913-922, :1298), so these three are the whole handshake.
    output     [63:0] up_offset,      // offset to install, measured from the base
    output            base_up,        // install the current address as the base
    output            offset_up       // install up_offset
);
    reg [7:0] ele_idx;
    reg [3:0] slot0;                  // element slots the base wastes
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

    // combinatorial picture of the beat that starts at `ele_idx`
    wire [3:0] per_b = per_beat_of(sew);
    wire [2:0] l2_b  = l2_of(sew);
    wire [3:0] slot0_b = {1'b0, base_off} >> l2_b;
    wire [7:0] rem    = (vl > {1'b0, vstart}) ? (vl - {1'b0, vstart}) : 8'd0;
    wire [3:0] slot_i = (slot0_b + ele_idx[3:0]) % per_b;

    // Bytes one beat consumes: the elements it fully covers, at the element
    // size.  Not acc_cnt*sew -- acc_cnt is the *slot* the beat starts in, so it
    // says what the misaligned base wasted, not what moved.  Getting those two
    // the same is the mistake that makes a vector walk land on the next beat's
    // first element one element early, which reads like an off-by-one in the
    // address and is not.
    wire [3:0]  n_ele = ele_next[3:0] - first_ele[3:0];
    wire [63:0] step  = {{60{1'b0}}, n_ele} << l2_b;

    // The base is written once, on the first beat, and is the address this
    // access starts at; up_offset is then always measured from it.  Writing it
    // every beat would also work arithmetically and would turn every beat into
    // a dependency on the base request buffer entry.
    assign up_offset = cons + step;
    assign base_up   = busy && beat_ack && (cons == 64'd0);
    assign offset_up = busy && beat_ack && (n_ele != 4'd0) && !last;

    always @(*) begin
        per_beat = per_b;
        acc_cnt  = slot_i;
        cap      = per_b - slot_i;          // slots left in this doubleword
        room_ele = (ele_idx < rem) ? (rem - ele_idx) : 0;
        // The elements of one doubleword are one access.  `cap` is what is left
        // of the beat after the slots a misaligned base wasted, so an unaligned
        // base still gets a short first beat and then full ones.
        n        = (room_ele != 0) ? ((cap < room_ele) ? cap : room_ele) : 0;
        first_ele = ele_idx;
        ele_next  = ele_idx + n[7:0];
        last      = busy && (n > 0) && ((ele_idx + n[7:0]) >= rem);
        vl_upval  = vstart + ele_idx[6:0];   // vl <= VLMAX, so seven bits hold it
    end

    always @(posedge rvv_clk or negedge rst_b) begin
        if (!rst_b) begin
            busy   <= 1'b0;
            done   <= 1'b0;
            ele_idx <= 8'd0;
            slot0  <= 4'd0;
            cons   <= 64'd0;
        end else if (flush) begin
            busy   <= 1'b0;
            done   <= 1'b0;
            ele_idx <= 8'd0;
            cons   <= 64'd0;
        end else begin
            if (start && !busy) begin
                ele_idx <= 8'd0;
                slot0   <= slot0_b;
                cons    <= 64'd0;
                // vl <= vstart: nothing to do.  The instruction still retires,
                // it just has no beat -- which is the case that has to be
                // explicit, because the alternative (one empty beat) would
                // make a zero-length vector access touch memory.
                if (rem == 8'd0) begin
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
                if (ele_next >= rem) begin
                    busy <= 1'b0;
                    done <= 1'b1;
                end
            end
        end
    end
endmodule
