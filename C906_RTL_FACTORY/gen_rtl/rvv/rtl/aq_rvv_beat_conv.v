//======================================================================
// aq_rvv_beat_conv.v -- P2d common widening/narrowing beat-rate converter
//
// Streams 64-bit beats between a source and destination with a 2**d:1 or
// 1:2**d rate change.  The converter is deliberately arithmetic-free:
//
//   WIDEN  : one 64-bit source beat of SEW-bit elements -> 2**d destination
//            beats of (SEW+d)-bit elements, zero/sign extended.  d=1 is the
//            ordinary widening add/sub path (vwadd/vwsub/vwmul/vzext.vf2);
//            d=2/3 cover vf4/vf8 source extensions.  The factor is selected
//            by wfactor (0 -> d=1, 1 -> d=2, 2 -> d=3).
//   NARROW : two 64-bit source beats of 2*SEW-bit elements -> one 64-bit
//            destination beat of SEW-bit elements, taking the low SEW bits
//            (vnsrl/vnsra/vnclip result packing; the lane does any shift,
//            rounding and saturation before the beat arrives here).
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
//
// A3 (2e11): the FIFO depth is a parameter (engine instances use 8 so a
// vf8 source beat can expand into all eight destination beats in one push)
// and WIDEN takes an explicit factor (wfactor).  The default FIFO_DEPTH=4
// and wfactor=0 preserve the P2d/A1 single-transaction timing.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_beat_conv #(
    parameter FIFO_DEPTH = 4
)(
    input               rvv_clk,
    input               cpurst_b,
    input               flush,

    input  [1:0]        mode,       // 0=widen, 1=narrow, 2=same
    input  [2:0]        sew,        // WIDEN: source EEW; NARROW/SAME: base SEW
    input  [1:0]        wfactor,    // WIDEN factor: 0 -> 2x, 1 -> 4x, 2 -> 8x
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

    reg [63:0] f_data [0:FIFO_DEPTH-1];
    reg [7:0]  f_mask [0:FIFO_DEPTH-1];
    reg [3:0]  f_cnt;

    reg        n_have;          // first NARROW source beat held
    reg [63:0] hold_data;
    reg [7:0]  hold_mask;
    reg [2:0]  n_sew;

    localparam integer IDX_W = (FIFO_DEPTH > 1) ? $clog2(FIFO_DEPTH) : 1;
    reg [63:0] next_data [0:FIFO_DEPTH-1];
    reg [7:0]  next_mask [0:FIFO_DEPTH-1];
    reg [3:0]  next_cnt;
    reg [IDX_W-1:0] wix;
    integer    qi, k;

    // destination EEW for a WIDEN conversion: source EEW + 1 + wfactor
    wire [2:0] dest_eew = sew + 3'd1 + {1'b0, wfactor};
    wire [3:0] widen_cnt = 4'd2 << wfactor;

    wire pop = dst_ready && (f_cnt != 4'd0);
    wire [4:0] free_slots = FIFO_DEPTH - {1'b0, f_cnt} +
                            (pop ? 5'd1 : 5'd0);

    wire src_ok = n_have ? (free_slots >= 5'd1) :
                  (mode == M_NARROW) ? 1'b1 :
                  (mode == M_WIDEN)  ? (free_slots >= {1'b0, widen_cnt}) :
                                       (free_slots >= 5'd1);
    assign src_ready = src_ok;
    wire do_accept = src_valid && src_ok;

    wire is_narrow_second = do_accept && n_have;
    wire is_narrow_first  = do_accept && !n_have && (mode == M_NARROW);
    wire is_widen         = do_accept && !n_have && (mode == M_WIDEN);
    wire is_same          = do_accept && !n_have && (mode != M_WIDEN) &&
                            (mode != M_NARROW);

    //------------------------------------------------------------------
    // Widen one source beat into phase ph of the destination stream.
    // Source EEW = s (0..2), destination EEW = D (1..3), so each source
    // beat expands to 2**(D-s) destination beats.  de is the number of
    // destination elements in one 64-bit beat.
    //------------------------------------------------------------------
    function [63:0] widen_beat;
        input [63:0] x;
        input [2:0]  s;
        input [2:0]  D;
        input        sg;
        input [2:0]  ph;
        integer i, j, de;
        reg [63:0] sv;
        reg [7:0]  b;
        reg [15:0] h;
        reg [31:0] w;
        begin
            widen_beat = 64'b0;
            de = 1 << (3 - D);
            for (i = 0; i < de; i = i + 1) begin
                j = ph * de + i;
                case (s)
                3'd0: begin
                    b = x[j*8 +: 8];
                    sv = sg ? {{56{b[7]}}, b} : {56'b0, b};
                end
                3'd1: begin
                    h = x[j*16 +: 16];
                    sv = sg ? {{48{h[15]}}, h} : {48'b0, h};
                end
                default: begin
                    w = x[j*32 +: 32];
                    sv = sg ? {{32{w[31]}}, w} : {32'b0, w};
                end
                endcase
                case (D)
                3'd1: widen_beat[i*16 +: 16] = sv[15:0];
                3'd2: widen_beat[i*32 +: 32] = sv[31:0];
                default: widen_beat[i*64 +: 64] = sv;
                endcase
            end
        end
    endfunction

    function [7:0] widen_mask;
        input [7:0] m;
        input [2:0] s;
        input [2:0] D;
        input [2:0] ph;
        integer i, j, de;
        begin
            widen_mask = 8'b0;
            de = 1 << (3 - D);
            for (i = 0; i < de; i = i + 1) begin
                j = ph * de + i;
                if (j < 8) widen_mask[i] = m[j];
            end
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
            3'd1: narrow_mask = {4'b0, mb[1:0], ma[1:0]};
            3'd2: narrow_mask = {6'b0, mb[0], ma[0]};
            default: narrow_mask = 8'h00;
            endcase
        end
    endfunction

    //------------------------------------------------------------------
    // shift destination FIFO, then append this cycle's pushes
    //------------------------------------------------------------------
    always @(*) begin
        wix = {IDX_W{1'b0}};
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
            next_cnt = next_cnt - 4'd1;
        end
        if (is_widen) begin
            for (k = 0; k < 8; k = k + 1) begin
                if (k < widen_cnt) begin
                    wix = next_cnt[IDX_W-1:0] + k[IDX_W-1:0];
                    next_data[wix] =
                        widen_beat(src_data, sew, dest_eew, sign_ext, k[2:0]);
                    next_mask[wix] =
                        widen_mask(src_mask, sew, dest_eew, k[2:0]);
                end
            end
            next_cnt = next_cnt + widen_cnt;
        end else if (is_narrow_second) begin
            wix = next_cnt[IDX_W-1:0];
            next_data[wix] = narrow_beat(hold_data, src_data, n_sew);
            next_mask[wix] = narrow_mask(hold_mask, src_mask, n_sew);
            next_cnt = next_cnt + 4'd1;
        end else if (is_same) begin
            wix = next_cnt[IDX_W-1:0];
            next_data[wix] = src_data;
            next_mask[wix] = src_mask;
            next_cnt = next_cnt + 4'd1;
        end
    end

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            f_cnt     <= 4'd0;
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
            f_cnt     <= 4'd0;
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
            dst_valid <= (next_cnt != 4'd0);
            dst_data  <= next_data[0];
            dst_mask  <= next_mask[0];
        end
    end

endmodule
