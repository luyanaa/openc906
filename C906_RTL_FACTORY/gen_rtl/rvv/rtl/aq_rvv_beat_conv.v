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
// This is a one-transaction-at-a-time converter (no deep FIFO): a new
// source is accepted only after the previous transaction's destination
// beats have been consumed.  P2g can add a skid buffer if back-to-back
// source beats are needed on the integrated path.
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

    localparam [2:0] S_IDLE = 3'd0;
    localparam [2:0] S_W0   = 3'd1;
    localparam [2:0] S_W1   = 3'd2;
    localparam [2:0] S_N0   = 3'd3;
    localparam [2:0] S_N1   = 3'd4;
    localparam [2:0] S_S0   = 3'd5;

    reg [2:0]  state;
    reg [1:0]  mode_r;
    reg [2:0]  sew_r;
    reg        sign_r;
    reg [63:0] hold_data;
    reg [7:0]  hold_mask;

    assign src_ready = (state == S_IDLE) || (state == S_N0);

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

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            state      <= S_IDLE;
            mode_r     <= M_SAME;
            sew_r      <= 3'd0;
            sign_r     <= 1'b0;
            hold_data  <= 64'b0;
            hold_mask  <= 8'b0;
            dst_valid  <= 1'b0;
            dst_data   <= 64'b0;
            dst_mask   <= 8'b0;
        end
        else if (flush) begin
            state     <= S_IDLE;
            dst_valid <= 1'b0;
            dst_data  <= 64'b0;
            dst_mask  <= 8'b0;
        end
        else begin
            case (state)
            S_IDLE: begin
                if (src_valid) begin
                    mode_r    <= mode;
                    sew_r     <= sew;
                    sign_r    <= sign_ext;
                    hold_data <= src_data;
                    hold_mask <= src_mask;
                    case (mode)
                    M_WIDEN: begin
                        dst_data  <= widen_beat(src_data, sew, sign_ext, 1'b0);
                        dst_mask  <= widen_mask(src_mask, sew, 1'b0);
                        dst_valid <= 1'b1;
                        state     <= S_W0;
                    end
                    M_NARROW: begin
                        dst_valid <= 1'b0;
                        state     <= S_N0;
                    end
                    default: begin
                        dst_data  <= src_data;
                        dst_mask  <= src_mask;
                        dst_valid <= 1'b1;
                        state     <= S_S0;
                    end
                    endcase
                end
            end

            S_W0: begin
                if (dst_ready) begin
                    dst_data  <= widen_beat(hold_data, sew_r, sign_r, 1'b1);
                    dst_mask  <= widen_mask(hold_mask, sew_r, 1'b1);
                    dst_valid <= 1'b1;
                    state     <= S_W1;
                end
            end

            S_W1: begin
                if (dst_ready) begin
                    dst_valid <= 1'b0;
                    state     <= S_IDLE;
                end
            end

            S_N0: begin
                if (src_valid) begin
                    dst_data  <= narrow_beat(hold_data, src_data, sew_r);
                    dst_mask  <= narrow_mask(hold_mask, src_mask, sew_r);
                    dst_valid <= 1'b1;
                    state     <= S_N1;
                end
            end

            S_N1: begin
                if (dst_ready) begin
                    dst_valid <= 1'b0;
                    state     <= S_IDLE;
                end
            end

            S_S0: begin
                if (dst_ready) begin
                    dst_valid <= 1'b0;
                    state     <= S_IDLE;
                end
            end

            default: begin
                state     <= S_IDLE;
                dst_valid <= 1'b0;
            end
            endcase
        end
    end

endmodule
