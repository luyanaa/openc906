//======================================================================
// aq_rvv_lsu_seq.v -- core-side sequencer for one RVV vector access
//
// This is the RVV 1.0 counterpart of the 0.7.1 VLSU's place in the LSU
// handshake: it holds the vector length and the element progress, and it is the
// only block that talks to the AG's vector side.  The AG owns everything below
// that -- address generation, DTLB, PMP, cache, store buffer, and per-beat
// element splitting (aq_lsu_vsplit).
//
// Contract with the AG, defined here because the 0.7.1 peer that used to sit on
// the other end is gone from this tree:
//
//   seq_start     one cycle, a vector access enters the AG
//   seq_vl        elements this instruction still has to do
//   seq_vstart    where it starts, i.e. the resume point after a fault
//   seq_ack       one cycle per beat, the beat has been consumed
//   lsu_data*     load data back from the AG, one beat at a time, with the
//                 byte-valid mask of that beat
//   lsu_expt_vld  the AG faulted on the beat it is presenting
//
// The sequencer never invents an address: it counts beats, tells the RF side
// which element to fetch for a store or to merge for a load, and on a fault it
// reports vl_upval = the first element that was not completed, so restart is
// "run the same instruction with vstart = vl_upval".
//======================================================================
module aq_rvv_lsu_seq(
    input             rvv_clk,
    input             cpurst_b,
    input             flush,
    // issue
    input             start,
    input             store,
    input      [1:0]  sew,
    input      [7:0]  vl,
    input      [6:0]  vstart,
    // AG side
    output reg        seq_start,
    output     [7:0]  seq_vl,
    output     [6:0]  seq_vstart,
    output reg        seq_ack,
    input      [63:0] lsu_data,
    input      [7:0]  lsu_bytes_vld,
    input             lsu_data_vld,
    output            lsu_data_grant,
    input             lsu_expt_vld,
    // RF side, one element at a time
    output reg        st_req,
    output     [7:0]  st_ele,
    input      [63:0] st_data,
    output reg        ld_we,
    output     [7:0]  ld_ele,
    output     [63:0] ld_data,
    output     [7:0]  ld_bytes,
    // status
    output reg        busy,
    output reg        done,
    output reg        trap,
    output     [7:0]  vl_upval
);
    localparam [1:0] S_IDLE = 2'd0, S_STWAIT = 2'd1, S_BEAT = 2'd2, S_ACK = 2'd3;

    reg [1:0] state;
    reg [7:0] ele;          // element index of the beat in flight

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

    wire [3:0] per_beat = per_beat_of(sew);
    wire [7:0] rem      = (vl > {1'b0, vstart}) ? (vl - {1'b0, vstart}) : 8'd0;
    // A beat carries a whole doubleword of elements except for the last one,
    // which carries what is left.  Advancing by per_beat unconditionally would
    // leave vl_upval past vl -- 8 for a one-element e8 vector -- and that value
    // is the resume point, so it has to be exact.
    wire [7:0] room     = rem - ele;
    wire [7:0] beat_ele = (room < {4'd0, per_beat}) ? room : {4'd0, per_beat};
    wire       last_beat = (ele + beat_ele) >= rem;

    assign seq_vl        = rem;
    assign seq_vstart    = vstart;
    // The RF side is addressed with the architectural element index, not with
    // the offset inside the remaining work: a store re-executed after a fault
    // must fetch the same element it fetched the first time.
    wire [7:0] abs_ele   = {1'b0, vstart} + ele;
    assign st_ele        = abs_ele;
    assign ld_ele        = abs_ele;
    assign ld_data       = lsu_data;
    assign ld_bytes      = lsu_bytes_vld;
    assign lsu_data_grant = (state == S_BEAT) && lsu_data_vld;
    // vl_upval is the first element this instruction did NOT complete; on the
    // last beat that is vl itself, which is what makes a resume a no-op.
    assign vl_upval      = abs_ele;

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            state <= S_IDLE; seq_start <= 1'b0; seq_ack <= 1'b0;
            st_req <= 1'b0; ld_we <= 1'b0;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0; ele <= 8'd0;
        end else if (flush) begin
            state <= S_IDLE; seq_start <= 1'b0; seq_ack <= 1'b0;
            st_req <= 1'b0; ld_we <= 1'b0;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0;
        end else begin
            seq_start <= 1'b0;
            seq_ack   <= 1'b0;
            ld_we     <= 1'b0;

            case (state)
            S_IDLE: begin
                ele <= 8'd0;
                if (start) begin
                    done <= 1'b0; trap <= 1'b0;
                    if (rem == 8'd0) begin
                        // vl <= vstart: retire without touching memory
                        busy <= 1'b0;
                        done <= 1'b1;
                    end else begin
                        busy <= 1'b1;
                        seq_start <= 1'b1;
                        state <= store ? S_STWAIT : S_BEAT;
                    end
                end
            end

            S_STWAIT: begin
                // ask the RF side for the beat's store data
                if (!st_req) begin
                    st_req <= 1'b1;
                end else begin
                    st_req <= 1'b0;
                    state  <= S_ACK;      // the AG cannot fault before it has data
                end
            end

            S_BEAT: begin
                if (lsu_expt_vld) begin
                    // the AG reports a fault on the element it did not finish;
                    // ele already points at it, so vl_upval is the resume point
                    busy  <= 1'b0;
                    trap  <= 1'b1;
                    state <= S_IDLE;
                end else if (lsu_data_vld) begin
                    ld_we <= 1'b1;
                    state <= S_ACK;
                end
            end

            S_ACK: begin
                seq_ack <= 1'b1;
                // Advance unconditionally, so that after the last beat vl_upval
                // reads vl -- "nothing outstanding" -- which is what makes the
                // restart path reuse this instruction instead of a new one.
                ele <= ele + beat_ele;
                if (last_beat) begin
                    busy  <= 1'b0;
                    done  <= 1'b1;
                    state <= S_IDLE;
                end else begin
                    state <= store ? S_STWAIT : S_BEAT;
                end
            end
            endcase
        end
    end
endmodule
