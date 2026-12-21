//======================================================================
// aq_rvv_beat_conv.v -- P2d common widening/narrowing beat-rate converter
//
// Streams 64-bit beats between a source and destination with a 2:1 or 1:2
// rate change.  The converter is deliberately arithmetic-free:
//
//   WIDEN  : one 64-bit source beat of SEW-bit elements -> two 64-bit
//            destination beats of 2*SEW-bit elements, zero/sign extended
//            (vwadd/vwsub/vwmul/vzext/vsext source preparation).
//   NARROW : two 64-bit source beats of 2*SEW-bit elements -> one 64-bit
//            destination beat of SEW-bit elements, taking the low SEW bits
//            (vnsrl/vnsra/vncvt result packing; the lane does any shift).
//   SAME   : one beat in, one beat out.
//
// Only SEW 8/16/32 are legal for WIDEN/NARROW (EEW would exceed ELEN=64
// at SEW=64).  Per-element valid masks are carried through the rate
// change, so tail/masked beats can be represented without a separate
// vl path.  The source and destination are valid/ready streams; the
// destination holds a beat until dst_ready.
//
// A1 (2e9): destination-beat buffering.  Four destination-beat slots
// decouple the source stream from destination backpressure, so adjacent
// source beats can be accepted back-to-back (a WIDEN source beat occupies
// two slots, SAME/NARROW one).  NARROW's first beat is held in a partial
// register until its second beat arrives, which may itself be accepted in
// the cycle the previous destination beat is consumed.  src_ready counts
// a simultaneous destination pop as free space.  Flush discards both the
// queued destination beats and the partial NARROW beat.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_beat_conv(
    input               rvv_clk,
    input               cpurst_b,
    input               flush,

    input  [1:0]        mode,       // 0=widen, 1=narrow, 2=same
    input  [2:0]        sew,        // base SEW for the conversion
    input               sign_ext,   // widening extension: 1=signed, 0=zero

    input               src_valid,
    input  [63:0]       src_data,
    input  [7:0]        src_mask,   // one bit per source element
    output              src_ready,

    input               dst_ready,
    output reg          dst_valid,
    output reg [63:0]   dst_data,
    output reg [7:0]    dst_mask    // one bit per destination element
);

    localparam [1:0] M_WIDEN  = 2'd0;
    localparam [1:0] M_NARROW = 2'd1;
    localparam [1:0] M_SAME   = 2'd2;

    localparam integer FIFO_DEPTH = 4;

    reg [63:0] f_data [0:FIFO_DEPTH-1];
    reg [7:0]  f_mask [0:FIFO_DEPTH-1];
    reg [2:0]  f_cnt;

    reg        n_have;          // first NARROW source beat held
    reg [63:0] hold_data;
    reg [7:0]  hold_mask;
    reg [2:0]  n_sew;

    reg [63:0] next_data [0:FIFO_DEPTH-1];
    reg [7:0]  next_mask [0:FIFO_DEPTH-1];
    reg [2:0]  next_cnt;
    integer    qi;

    wire pop = dst_ready && (f_cnt != 3'd0);
    wire [3:0] free_slots = FIFO_DEPTH[3:0] - {1'b0, f_cnt} +
                            (pop ? 4'd1 : 4'd0);

    //------------------------------------------------------------------
    // Widen one source beat into phase 0 (low half) or phase 1 (high half)
    //------------------------------------------------------------------
    function [63:0] widen_beat;
        input [63:0] x;
        input [2:0]  s;
        input        sg;
        input        ph;
        integer i;
        reg [7:0]  b;
        reg [15:0] h;
        reg [31:0] w;
        begin
            widen_beat = 64'b0;
            case (s)
            3'd0: for (i = 0; i < 4; i = i + 1) begin
                b = x[(ph*4 + i)*8 +: 8];
                widen_beat[i*16 +: 16] = sg ? {{8{b[7]}}, b} : {8'b0, b};
            end
            3'd1: for (i = 0; i < 2; i = i + 1) begin
                h = x[(ph*2 + i)*16 +: 16];
                widen_beat[i*32 +: 32] = sg ? {{16{h[15]}}, h} : {16'b0, h};
            end
            3'd2: begin
                w = x[ph*32 +: 32];
                widen_beat = sg ? {{32{w[31]}}, w} : {32'b0, w};
            end
            default: widen_beat = 64'b0;
            endcase
        end
    endfunction

    function [7:0] widen_mask;
        input [7:0] m;
        input [2:0] s;
        input       ph;
        begin
            case (s)
            3'd0: widen_mask = (m >> (ph*4)) & 8'h0F;
            3'd1: widen_mask = (m >> (ph*2)) & 8'h03;
            3'd2: widen_mask = (m >> ph) & 8'h01;
            default: widen_mask = 8'h00;
            endcase
        end
    endfunction

    //------------------------------------------------------------------
    // Narrow two source beats into one destination beat
    //------------------------------------------------------------------
    function [63:0] narrow_beat;
        input [63:0] a;
        input [63:0] b;
        input [2:0]  s;
        integer i;
        begin
            narrow_beat = 64'b0;
            case (s)
            3'd0: for (i = 0; i < 4; i = i + 1) begin
                narrow_beat[i*8 +: 8]       = a[i*16 +: 8];
                narrow_beat[(i+4)*8 +: 8]   = b[i*16 +: 8];
            end
            3'd1: for (i = 0; i < 2; i = i + 1) begin
                narrow_beat[i*16 +: 16]     = a[i*32 +: 16];
                narrow_beat[(i+2)*16 +: 16] = b[i*32 +: 16];
            end
            3'd2: begin
                narrow_beat[31:0]  = a[31:0];
                narrow_beat[63:32] = b[31:0];
            end
            default: narrow_beat = 64'b0;
            endcase
        end
    endfunction

    function [7:0] narrow_mask;
        input [7:0] ma;
        input [7:0] mb;
        input [2:0] s;
        begin
            case (s)
            3'd0: narrow_mask = {mb[3:0], ma[3:0]};
            3'd1: narrow_mask = {mb[1:0], ma[1:0]};
            3'd2: narrow_mask = {mb[0], ma[0]};
            default: narrow_mask = 8'h00;
            endcase
        end
    endfunction

    //------------------------------------------------------------------
    // Source acceptance and destination-beat pushes
    //------------------------------------------------------------------
    wire do_accept = src_valid &&
        (n_have ? (free_slots >= 4'd1) :
         (mode == M_NARROW) ? 1'b1 :
         (mode == M_WIDEN)  ? (free_slots >= 4'd2) :
                              (free_slots >= 4'd1));
    assign src_ready = n_have ? (free_slots >= 4'd1) :
                       (mode == M_NARROW) ? 1'b1 :
                       (mode == M_WIDEN)  ? (free_slots >= 4'd2) :
                                            (free_slots >= 4'd1);

    wire is_narrow_second = do_accept && n_have;
    wire is_narrow_first  = do_accept && !n_have && (mode == M_NARROW);
    wire is_widen         = do_accept && !n_have && (mode == M_WIDEN);
    wire is_same          = do_accept && !n_have && (mode != M_WIDEN) &&
                            (mode != M_NARROW);
    wire [1:0] push_cnt   = is_widen ? 2'd2 :
                            (is_narrow_second || is_same) ? 2'd1 : 2'd0;

    wire [63:0] push_d0 = is_widen ? widen_beat(src_data, sew, sign_ext, 1'b0) :
                          is_narrow_second ? narrow_beat(hold_data, src_data, n_sew) :
                                                     src_data;
    wire [7:0]  push_m0 = is_widen ? widen_mask(src_mask, sew, 1'b0) :
                          is_narrow_second ? narrow_mask(hold_mask, src_mask, n_sew) :
                                                     src_mask;
    wire [63:0] push_d1 = widen_beat(src_data, sew, sign_ext, 1'b1);
    wire [7:0]  push_m1 = widen_mask(src_mask, sew, 1'b1);

    always @(*) begin
        for (qi = 0; qi < FIFO_DEPTH; qi = qi + 1) begin
            next_data[qi] = f_data[qi];
            next_mask[qi] = f_mask[qi];
        end
        next_cnt = f_cnt;
        if (pop) begin
            for (qi = 0; qi < FIFO_DEPTH-1; qi = qi + 1) begin
                next_data[qi] = f_data[qi+1];
                next_mask[qi] = f_mask[qi+1];
            end
            next_data[FIFO_DEPTH-1] = 64'b0;
            next_mask[FIFO_DEPTH-1] = 8'b0;
            next_cnt = next_cnt - 3'd1;
        end
        if (push_cnt != 2'd0) begin
            next_data[next_cnt] = push_d0;
            next_mask[next_cnt] = push_m0;
            next_cnt = next_cnt + 3'd1;
        end
        if (push_cnt == 2'd2) begin
            next_data[next_cnt] = push_d1;
            next_mask[next_cnt] = push_m1;
            next_cnt = next_cnt + 3'd1;
        end
    end

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            f_cnt     <= 3'd0;
            for (qi = 0; qi < FIFO_DEPTH; qi = qi + 1) begin
                f_data[qi] <= 64'b0;
                f_mask[qi] <= 8'b0;
            end
            n_have    <= 1'b0;
            hold_data <= 64'b0;
            hold_mask <= 8'b0;
            n_sew     <= 3'd0;
            dst_valid <= 1'b0;
            dst_data  <= 64'b0;
            dst_mask  <= 8'b0;
        end
        else if (flush) begin
            f_cnt     <= 3'd0;
            for (qi = 0; qi < FIFO_DEPTH; qi = qi + 1) begin
                f_data[qi] <= 64'b0;
                f_mask[qi] <= 8'b0;
            end
            n_have    <= 1'b0;
            dst_valid <= 1'b0;
            dst_data  <= 64'b0;
            dst_mask  <= 8'b0;
        end
        else begin
            f_cnt <= next_cnt;
            for (qi = 0; qi < FIFO_DEPTH; qi = qi + 1) begin
                f_data[qi] <= next_data[qi];
                f_mask[qi] <= next_mask[qi];
            end
            if (is_narrow_first) begin
                n_have    <= 1'b1;
                hold_data <= src_data;
                hold_mask <= src_mask;
                n_sew     <= sew;
            end
            else if (is_narrow_second) begin
                n_have <= 1'b0;
            end
            dst_valid <= (next_cnt != 3'd0);
            dst_data  <= next_data[0];
            dst_mask  <= next_mask[0];
        end
    end

endmodule
