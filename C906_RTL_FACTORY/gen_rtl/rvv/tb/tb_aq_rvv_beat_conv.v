`timescale 1ns/1ps
`include "aq_rvv_cfig.h"
//------------------------------------------------------------------------------
// aq_rvv_beat_conv unit test (P2d)
//
//  - WIDEN: 1 source beat -> 2 destination beats, zero/sign extension
//  - NARROW: 2 source beats -> 1 destination beat, low-bit packing
//  - SAME: registered 1:1
//  - per-element masks, dst_ready stall, flush
//------------------------------------------------------------------------------
module tb_aq_rvv_beat_conv;

reg         clk, cpurst_b, flush;
reg  [1:0]  mode;
reg  [2:0]  sew;
reg  [1:0]  wfactor;
reg         sign_ext;
reg         src_valid;
reg  [63:0] src_data;
reg  [7:0]  src_mask;
reg         dst_ready;
wire        src_ready, dst_valid;
wire [63:0] dst_data;
wire [7:0]  dst_mask;

integer errors;
integer n, s, sg;
reg [7:0] tm;
reg [63:0] exp_data [0:255];
reg [7:0]  exp_mask [0:255];
integer exp_head, exp_tail, exp_cnt;
reg exp_nhave;
reg [63:0] exp_hold_data;
reg [7:0] exp_hold_mask;

aq_rvv_beat_conv dut (
    .rvv_clk(clk), .cpurst_b(cpurst_b), .flush(flush),
    .mode(mode), .sew(sew), .wfactor(wfactor), .sign_ext(sign_ext),
    .src_valid(src_valid), .src_data(src_data), .src_mask(src_mask),
    .src_ready(src_ready),
    .dst_ready(dst_ready), .dst_valid(dst_valid),
    .dst_data(dst_data), .dst_mask(dst_mask)
);

// Second converter with the eight-slot FIFO used by the engine's vf4/vf8
// widening stream.  It has its own control set so the depth-4 FIFO tests
// above keep their original timing.
reg         w8_flush;
reg  [1:0]  w8_mode, w8_wfactor;
reg  [2:0]  w8_sew;
reg         w8_sign_ext;
reg         w8_src_valid, w8_dst_ready;
reg  [63:0] w8_src_data;
reg  [7:0]  w8_src_mask;
wire        w8_src_ready, w8_dst_valid;
wire [63:0] w8_dst_data;
wire [7:0]  w8_dst_mask;

aq_rvv_beat_conv #(.FIFO_DEPTH(8)) dut8 (
    .rvv_clk(clk), .cpurst_b(cpurst_b), .flush(w8_flush),
    .mode(w8_mode), .sew(w8_sew), .wfactor(w8_wfactor),
    .sign_ext(w8_sign_ext),
    .src_valid(w8_src_valid), .src_data(w8_src_data), .src_mask(w8_src_mask),
    .src_ready(w8_src_ready),
    .dst_ready(w8_dst_ready), .dst_valid(w8_dst_valid),
    .dst_data(w8_dst_data), .dst_mask(w8_dst_mask)
);

//------------------------------------------------------------------
// references
//------------------------------------------------------------------
function [63:0] wref;
    input [63:0] x;
    input [2:0]  sv;
    input        sx;
    input        ph;
    integer i;
    reg [7:0]  b;
    reg [15:0] h;
    reg [31:0] w;
    begin
        wref = 64'b0;
        case (sv)
        3'd0: for (i = 0; i < 4; i = i + 1) begin
            b = x[(ph*4 + i)*8 +: 8];
            wref[i*16 +: 16] = sx ? {{8{b[7]}}, b} : {8'b0, b};
        end
        3'd1: for (i = 0; i < 2; i = i + 1) begin
            h = x[(ph*2 + i)*16 +: 16];
            wref[i*32 +: 32] = sx ? {{16{h[15]}}, h} : {16'b0, h};
        end
        default: begin
            w = x[ph*32 +: 32];
            wref = sx ? {{32{w[31]}}, w} : {32'b0, w};
        end
        endcase
    end
endfunction

function [7:0] wmref;
    input [7:0] m;
    input [2:0] sv;
    input       ph;
    begin
        case (sv)
        3'd0: wmref = (m >> (ph*4)) & 8'h0F;
        3'd1: wmref = (m >> (ph*2)) & 8'h03;
        default: wmref = (m >> ph) & 8'h01;
        endcase
    end
endfunction

function [63:0] nref;
    input [63:0] a;
    input [63:0] b;
    input [2:0]  sv;
    integer i;
    begin
        nref = 64'b0;
        case (sv)
        3'd0: for (i = 0; i < 4; i = i + 1) begin
            nref[i*8 +: 8]     = a[i*16 +: 8];
            nref[(i+4)*8 +: 8] = b[i*16 +: 8];
        end
        3'd1: for (i = 0; i < 2; i = i + 1) begin
            nref[i*16 +: 16]     = a[i*32 +: 16];
            nref[(i+2)*16 +: 16] = b[i*32 +: 16];
        end
        default: begin
            nref[31:0]  = a[31:0];
            nref[63:32] = b[31:0];
        end
        endcase
    end
endfunction

function [7:0] nmref;
    input [7:0] ma;
    input [7:0] mb;
    input [2:0] sv;
    begin
        case (sv)
        3'd0: nmref = {mb[3:0], ma[3:0]};
        3'd1: nmref = {mb[1:0], ma[1:0]};
        default: nmref = {mb[0], ma[0]};
        endcase
    end
endfunction

function [63:0] wrefn;
    input [63:0] x;
    input [2:0]  sv;
    input [2:0]  dv;
    input        sx;
    input [2:0]  ph;
    integer i, j, de;
    reg [63:0] sv64;
    reg [7:0]  b;
    reg [15:0] h;
    reg [31:0] w;
    begin
        wrefn = 64'b0;
        de = 1 << (3 - dv);
        for (i = 0; i < de; i = i + 1) begin
            j = ph * de + i;
            case (sv)
            3'd0: begin
                b = x[j*8 +: 8];
                sv64 = sx ? {{56{b[7]}}, b} : {56'b0, b};
            end
            3'd1: begin
                h = x[j*16 +: 16];
                sv64 = sx ? {{48{h[15]}}, h} : {48'b0, h};
            end
            default: begin
                w = x[j*32 +: 32];
                sv64 = sx ? {{32{w[31]}}, w} : {32'b0, w};
            end
            endcase
            case (dv)
            3'd1: wrefn[i*16 +: 16] = sv64[15:0];
            3'd2: wrefn[i*32 +: 32] = sv64[31:0];
            default: wrefn[i*64 +: 64] = sv64;
            endcase
        end
    end
endfunction

function [7:0] wmrefn;
    input [7:0] m;
    input [2:0] sv;
    input [2:0] dv;
    input [2:0] ph;
    integer i, j, de;
    begin
        wmrefn = 8'b0;
        de = 1 << (3 - dv);
        for (i = 0; i < de; i = i + 1) begin
            j = ph * de + i;
            if (j < 8) wmrefn[i] = m[j];
        end
    end
endfunction

task chk_out;
    input [255:0] nm;
    input [63:0] ed;
    input [7:0]  em;
    input        ev;
    begin
        #1;
        if (dst_valid !== ev || (ev && (dst_data !== ed || dst_mask !== em))) begin
            $display("FAIL %0s valid=%b data=%h/%h mask=%h/%h",
                     nm, dst_valid, dst_data, ed, dst_mask, em);
            errors = errors + 1;
        end
    end
endtask

task do_widen;
    input [2:0]  sv;
    input        sx;
    input [63:0] d;
    input [7:0]  m;
    begin
        mode = 2'd0; sew = sv; sign_ext = sx;
        src_data = d; src_mask = m; src_valid = 1'b1;
        @(posedge clk);
        #1;
        src_valid = 1'b0;
        chk_out("widen lo", wref(d, sv, sx, 1'b0), wmref(m, sv, 1'b0), 1'b1);
        @(posedge clk);
        chk_out("widen hi", wref(d, sv, sx, 1'b1), wmref(m, sv, 1'b1), 1'b1);
        @(posedge clk);
        chk_out("widen end", 64'b0, 8'b0, 1'b0);
    end
endtask

task do_narrow;
    input [2:0]  sv;
    input [63:0] a;
    input [63:0] b;
    input [7:0]  ma;
    input [7:0]  mb;
    begin
        mode = 2'd1; sew = sv;
        src_data = a; src_mask = ma; src_valid = 1'b1;
        @(posedge clk);
        #1;
        src_data = b; src_mask = mb;
        @(posedge clk);
        #1;
        src_valid = 1'b0;
        chk_out("narrow", nref(a, b, sv), nmref(ma, mb, sv), 1'b1);
        @(posedge clk);
        chk_out("narrow end", 64'b0, 8'b0, 1'b0);
    end
endtask

task do_same;
    input [63:0] d;
    input [7:0]  m;
    begin
        mode = 2'd2; src_data = d; src_mask = m; src_valid = 1'b1;
        @(posedge clk);
        #1;
        src_valid = 1'b0;
        chk_out("same", d, m, 1'b1);
        @(posedge clk);
        chk_out("same end", 64'b0, 8'b0, 1'b0);
    end
endtask

//------------------------------------------------------------------------------
// A1 destination-beat buffering
//------------------------------------------------------------------------------
// Two WIDEN source beats are accepted back-to-back into the four-slot FIFO.
// A third source beat is backpressured until two destination beats have been
// consumed; a simultaneous pop/push then replaces the tail in one cycle.
task check_widen_b2b;
    reg [63:0] a, b, c;
    reg [7:0]  ma, mb, mc;
    begin
        a = 64'h807F010203040506; b = 64'h1122334455667788;
        c = 64'hFFEEDDCCBBAA9988;
        ma = 8'hFF; mb = 8'h0F; mc = 8'hA5;

        @(posedge clk); #1;
        flush = 1'b1; mode = 2'd0; sew = 3'd0; sign_ext = 1'b1;
        src_valid = 1'b0; dst_ready = 1'b0;
        @(posedge clk); #1; flush = 1'b0;

        // beat A accepted with all four slots free -> two destination beats
        src_valid = 1'b1; src_data = a; src_mask = ma;
        #1;
        if (!src_ready) begin $display("FAIL widen A not ready"); errors = errors + 1; end
        @(posedge clk); #1;
        if (!dst_valid || dst_data !== wref(a, 0, 1, 0) ||
            dst_mask !== wmref(ma, 0, 0)) begin
            $display("FAIL widen A lo valid=%b data=%h mask=%h",
                     dst_valid, dst_data, dst_mask);
            errors = errors + 1;
        end
        if (!src_ready) begin $display("FAIL widen B not ready"); errors = errors + 1; end

        // beat B accepted immediately: FIFO is now full
        src_data = b; src_mask = mb;
        @(posedge clk); #1;
        if (!dst_valid || dst_data !== wref(a, 0, 1, 0)) begin
            $display("FAIL widen B head data=%h", dst_data); errors = errors + 1;
        end
        if (src_ready) begin $display("FAIL widen full not backpressured"); errors = errors + 1; end

        // beat C cannot enter while full
        src_data = c; src_mask = mc;
        @(posedge clk); #1;
        if (dst_data !== wref(a, 0, 1, 0)) begin
            $display("FAIL widen stall head data=%h", dst_data); errors = errors + 1;
        end

        // pop one beat: one free slot is still not enough for WIDEN
        dst_ready = 1'b1;
        #1;
        if (src_ready) begin $display("FAIL widen one slot accepted"); errors = errors + 1; end
        @(posedge clk); #1;
        if (!dst_valid || dst_data !== wref(a, 0, 1, 1)) begin
            $display("FAIL widen hi data=%h", dst_data); errors = errors + 1;
        end
        if (!src_ready) begin $display("FAIL widen C still stalled"); errors = errors + 1; end

        // pop A_hi and push C in the same cycle
        @(posedge clk); #1;
        if (!dst_valid || dst_data !== wref(b, 0, 1, 0) ||
            dst_mask !== wmref(mb, 0, 0)) begin
            $display("FAIL widen push C head data=%h", dst_data); errors = errors + 1;
        end
        if (src_ready) begin $display("FAIL widen refilled not full"); errors = errors + 1; end
        src_valid = 1'b0;

        @(posedge clk); #1;
        if (!dst_valid || dst_data !== wref(b, 0, 1, 1)) begin
            $display("FAIL widen B_hi data=%h", dst_data); errors = errors + 1;
        end
        @(posedge clk); #1;
        if (!dst_valid || dst_data !== wref(c, 0, 1, 0)) begin
            $display("FAIL widen C_lo data=%h", dst_data); errors = errors + 1;
        end
        @(posedge clk); #1;
        if (!dst_valid || dst_data !== wref(c, 0, 1, 1)) begin
            $display("FAIL widen C_hi data=%h", dst_data); errors = errors + 1;
        end
        @(posedge clk); #1;
        if (dst_valid) begin $display("FAIL widen drain left valid"); errors = errors + 1; end
    end
endtask

// NARROW needs two source beats for one destination beat.  A partial first
// beat is discarded by flush; the next pair must start fresh.
task check_narrow_flow;
    reg [63:0] a, b, c;
    reg [7:0]  ma, mb, mc;
    begin
        a = 64'h1122334455667788; b = 64'h99AABBCCDDEEFF00;
        c = 64'h0F1E2D3C4B5A6978;
        ma = 8'h0F; mb = 8'h03; mc = 8'h05;

        @(posedge clk); #1;
        flush = 1'b1; mode = 2'd1; sew = 3'd0;
        src_valid = 1'b0; dst_ready = 1'b1;
        @(posedge clk); #1; flush = 1'b0;

        // first beat held, no destination output yet
        src_valid = 1'b1; src_data = a; src_mask = ma;
        if (!src_ready) begin $display("FAIL narrow first not ready"); errors = errors + 1; end
        @(posedge clk); #1;
        if (dst_valid) begin $display("FAIL narrow first produced output"); errors = errors + 1; end
        if (!src_ready) begin $display("FAIL narrow second not ready"); errors = errors + 1; end
        src_data = b; src_mask = mb;
        @(posedge clk); #1;
        if (!dst_valid || dst_data !== nref(a, b, 0) || dst_mask !== nmref(ma, mb, 0)) begin
            $display("FAIL narrow pair valid=%b data=%h/%h mask=%h/%h",
                     dst_valid, dst_data, nref(a, b, 0), dst_mask, nmref(ma, mb, 0));
            errors = errors + 1;
        end
        src_valid = 1'b0;
        @(posedge clk); #1;
        if (dst_valid) begin $display("FAIL narrow pair not consumed"); errors = errors + 1; end

        // partial beat a is flushed before b arrives: b and c must pair
        src_valid = 1'b1; src_data = a; src_mask = ma;
        @(posedge clk); #1;
        flush = 1'b1; src_valid = 1'b0;
        @(posedge clk); #1; flush = 1'b0;
        if (dst_valid) begin $display("FAIL narrow flush left valid"); errors = errors + 1; end
        src_valid = 1'b1; src_data = b; src_mask = mb;
        @(posedge clk); #1;
        if (dst_valid) begin $display("FAIL narrow post-flush first output"); errors = errors + 1; end
        src_data = c; src_mask = mc;
        @(posedge clk); #1;
        if (!dst_valid || dst_data !== nref(b, c, 0) || dst_mask !== nmref(mb, mc, 0)) begin
            $display("FAIL narrow post-flush pair valid=%b data=%h/%h mask=%h/%h",
                     dst_valid, dst_data, nref(b, c, 0), dst_mask, nmref(mb, mc, 0));
            errors = errors + 1;
        end
        src_valid = 1'b0;
        @(posedge clk); #1;
        if (dst_valid) begin $display("FAIL narrow post-flush not consumed"); errors = errors + 1; end
    end
endtask

// Fill the destination FIFO with SAME beats, then start a NARROW pair.
// The first narrow beat enters the hold register even though the FIFO is
// full; the second waits for a pop and then pushes into the freed tail.
task check_narrow_fifo;
    reg [63:0] q0, q1, q2, q3, d0, d1;
    reg [7:0]  mq0, mq1, mq2, mq3, md0, md1;
    begin
        q0 = 64'h0102030405060708; q1 = 64'h1112131415161718;
        q2 = 64'h2122232425262728; q3 = 64'h3132333435363738;
        d0 = 64'hA1A2A3A4A5A6A7A8; d1 = 64'hB1B2B3B4B5B6B7B8;
        mq0 = 8'h11; mq1 = 8'h22; mq2 = 8'h44; mq3 = 8'h88;
        md0 = 8'h0F; md1 = 8'h05;

        @(posedge clk); #1;
        flush = 1'b1; mode = 2'd2; sew = 3'd0;
        src_valid = 1'b0; dst_ready = 1'b0;
        @(posedge clk); #1; flush = 1'b0;

        src_valid = 1'b1; src_data = q0; src_mask = mq0;
        @(posedge clk); #1;
        src_data = q1; src_mask = mq1;
        @(posedge clk); #1;
        src_data = q2; src_mask = mq2;
        @(posedge clk); #1;
        src_data = q3; src_mask = mq3;
        @(posedge clk); #1;
        if (src_ready) begin $display("FAIL same full not backpressured"); errors = errors + 1; end

        // first narrow beat accepted into the partial hold
        mode = 2'd1; src_data = d0; src_mask = md0;
        #1;
        if (!src_ready) begin $display("FAIL narrow first full not ready"); errors = errors + 1; end
        @(posedge clk); #1;
        if (!dst_valid || dst_data !== q0 || dst_mask !== mq0) begin
            $display("FAIL narrow fifo head got=%h/%h", dst_data, dst_mask); errors = errors + 1;
        end
        if (src_ready) begin $display("FAIL narrow second full not stalled"); errors = errors + 1; end
        src_data = d1; src_mask = md1;
        #1;
        if (src_ready) begin $display("FAIL narrow second accepted while full"); errors = errors + 1; end

        // pop q0 frees one slot; the second beat can enter and push
        dst_ready = 1'b1;
        #1;
        if (!src_ready) begin $display("FAIL narrow second not ready after pop"); errors = errors + 1; end
        @(posedge clk); #1;
        if (!dst_valid || dst_data !== q1 || dst_mask !== mq1) begin
            $display("FAIL narrow pop+push head got=%h/%h", dst_data, dst_mask); errors = errors + 1;
        end
        src_valid = 1'b0;

        @(posedge clk); #1;
        if (!dst_valid || dst_data !== q2 || dst_mask !== mq2) begin
            $display("FAIL narrow drain q2 got=%h/%h", dst_data, dst_mask); errors = errors + 1;
        end
        @(posedge clk); #1;
        if (!dst_valid || dst_data !== q3 || dst_mask !== mq3) begin
            $display("FAIL narrow drain q3 got=%h/%h", dst_data, dst_mask); errors = errors + 1;
        end
        @(posedge clk); #1;
        if (!dst_valid || dst_data !== nref(d0, d1, 0) ||
            dst_mask !== nmref(md0, md1, 0)) begin
            $display("FAIL narrow tail got=%h/%h exp=%h/%h",
                     dst_data, dst_mask, nref(d0, d1, 0), nmref(md0, md1, 0));
            errors = errors + 1;
        end
        @(posedge clk); #1;
        if (dst_valid) begin $display("FAIL narrow fifo drain left valid"); errors = errors + 1; end
    end
endtask

// Drive one source beat through the 8-slot converter and check every
// destination beat this factor produces.
task check_wide_n;
    input [255:0] nm;
    input [2:0] sv, dv;
    input [1:0] wf;
    input       sx;
    input [63:0] x;
    input [7:0] m;
    integer p, nph;
    begin
        nph = 1 << (dv - sv);
        @(negedge clk);
        w8_flush = 1'b1; w8_mode = 2'd0; w8_sew = sv; w8_wfactor = wf;
        w8_sign_ext = sx; w8_src_valid = 1'b0; w8_dst_ready = 1'b0;
        w8_src_data = 0; w8_src_mask = 0;
        @(posedge clk); #1; w8_flush = 1'b0;
        @(negedge clk);
        w8_src_valid = 1'b1; w8_src_data = x; w8_src_mask = m;
        #1;
        if (!w8_src_ready) begin
            $display("FAIL %0s source not ready", nm); errors = errors + 1;
        end
        @(posedge clk); #1;
        w8_src_valid = 1'b0;
        for (p = 0; p < nph; p = p + 1) begin
            if (!w8_dst_valid ||
                w8_dst_data !== wrefn(x, sv, dv, sx, p[2:0]) ||
                w8_dst_mask !== wmrefn(m, sv, dv, p[2:0])) begin
                $display("FAIL %0s phase=%0d valid=%b data=%h/%h mask=%h/%h",
                         nm, p, w8_dst_valid, w8_dst_data,
                         wrefn(x, sv, dv, sx, p[2:0]),
                         w8_dst_mask, wmrefn(m, sv, dv, p[2:0]));
                errors = errors + 1;
            end
            w8_dst_ready = 1'b1;
            @(posedge clk); #1;
            w8_dst_ready = 1'b0;
        end
        if (w8_dst_valid) begin
            $display("FAIL %0s leftover valid", nm); errors = errors + 1;
        end
    end
endtask

initial begin
    clk = 0;
    cpurst_b = 0;
    flush = 0; mode = 2'd2; sew = 0; wfactor = 2'd0; sign_ext = 0;
    src_valid = 0; src_data = 0; src_mask = 0;
    dst_ready = 1;
    w8_flush = 0; w8_mode = 0; w8_wfactor = 0; w8_sew = 0;
    w8_sign_ext = 0; w8_src_valid = 0; w8_dst_ready = 0;
    w8_src_data = 0; w8_src_mask = 0;
    errors = 0;

    repeat (3) @(posedge clk);
    cpurst_b = 1;
    repeat (2) @(posedge clk);
    #1;

    // directed WIDEN: sign and zero, all widths
    do_widen(3'd0, 1'b1, 64'h807F01FF11223344, 8'hFF);
    do_widen(3'd0, 1'b0, 64'h807F01FF11223344, 8'hA5);
    do_widen(3'd1, 1'b1, 64'h80007FFF12345678, 8'h0F);
    do_widen(3'd1, 1'b0, 64'h80007FFF12345678, 8'h05);
    do_widen(3'd2, 1'b1, 64'h800000007FFFFFFF, 8'h03);
    do_widen(3'd2, 1'b0, 64'h800000007FFFFFFF, 8'h01);

    // directed NARROW
    do_narrow(3'd0, 64'h1122334455667788, 64'h99AABBCCDDEEFF00, 8'h0F, 8'h0F);
    do_narrow(3'd1, 64'h1122334455667788, 64'h99AABBCCDDEEFF00, 8'h03, 8'h03);
    do_narrow(3'd2, 64'h1122334455667788, 64'h99AABBCCDDEEFF00, 8'h01, 8'h01);

    // directed SAME
    do_same(64'h0123456789ABCDEF, 8'h5A);

    // dst_ready stall: both WIDEN beats must be held
    mode = 2'd0; sew = 3'd0; sign_ext = 1'b1;
    src_data = 64'h807F010203040506; src_mask = 8'hFF;
    src_valid = 1'b1; dst_ready = 1'b0;
    @(posedge clk);
    #1;
    src_valid = 1'b0;
    chk_out("stall lo", wref(64'h807F010203040506, 3'd0, 1'b1, 1'b0),
                          wmref(8'hFF, 3'd0, 1'b0), 1'b1);
    repeat (2) @(posedge clk);
    chk_out("stall hold", wref(64'h807F010203040506, 3'd0, 1'b1, 1'b0),
                           wmref(8'hFF, 3'd0, 1'b0), 1'b1);
    dst_ready = 1'b1;
    @(posedge clk);
    chk_out("stall hi", wref(64'h807F010203040506, 3'd0, 1'b1, 1'b1),
                         wmref(8'hFF, 3'd0, 1'b1), 1'b1);
    @(posedge clk);
    chk_out("stall end", 64'b0, 8'b0, 1'b0);

    // flush mid-transaction
    mode = 2'd0; sew = 3'd1; sign_ext = 1'b0;
    src_data = 64'h1122334455667788; src_mask = 8'h0F;
    src_valid = 1'b1; dst_ready = 1'b0;
    @(posedge clk);
    #1;
    src_valid = 1'b0;
    @(negedge clk); flush = 1'b1;
    @(posedge clk); #1; flush = 1'b0;
    if (dst_valid) begin $display("FAIL flush left valid"); errors = errors + 1; end
    dst_ready = 1'b1;
    do_same(64'hDEADBEEFCAFEBABE, 8'hFF);

    // A1 destination-beat buffering directed checks
    check_widen_b2b();
    check_narrow_flow();
    check_narrow_fifo();

    // random
    for (s = 0; s < 3; s = s + 1) begin
        for (sg = 0; sg < 2; sg = sg + 1) begin
            for (n = 0; n < 100; n = n + 1) begin
                tm = $random;
                do_widen(s[2:0], sg[0], {$random, $random}, tm);
            end
        end
        for (n = 0; n < 100; n = n + 1) begin
            tm = $random;
            do_narrow(s[2:0], {$random, $random}, {$random, $random}, tm, $random);
        end
    end
    for (n = 0; n < 50; n = n + 1) begin
        tm = $random;
        do_same({$random, $random}, tm);
    end

    // A1 streaming stress: random source valid, random dst_ready, and a
    // reference destination-beat queue checked on every accepted beat.
    for (s = 0; s < 3; s = s + 1) begin
        mode = s[1:0]; sew = 3'd0; sign_ext = 1'b1;
        exp_head = 0; exp_tail = 0; exp_cnt = 0; exp_nhave = 1'b0;
        src_valid = 1'b0; dst_ready = 1'b0;
        @(posedge clk); #1;
        flush = 1'b1;
        @(posedge clk); #1; flush = 1'b0;
        for (n = 0; n < 500; n = n + 1) begin
            src_valid = (($random & 3) != 0);
            src_data  = {$random, $random};
            src_mask  = $random;
            dst_ready = (($random & 1) != 0);
            @(posedge clk);
            if (dst_ready && dst_valid) begin
                if (dst_data !== exp_data[exp_head % 256] ||
                    dst_mask !== exp_mask[exp_head % 256]) begin
                    $display("FAIL stream dst mode=%0d n=%0d got=%h/%h exp=%h/%h",
                             mode, n, dst_data, dst_mask,
                             exp_data[exp_head % 256], exp_mask[exp_head % 256]);
                    errors = errors + 1;
                end
                exp_head = exp_head + 1;
                exp_cnt  = exp_cnt - 1;
            end
            if (src_valid && src_ready) begin
                case (mode)
                2'd0: begin
                    exp_data[exp_tail % 256] =
                        wref(src_data, sew, sign_ext, 1'b0);
                    exp_mask[exp_tail % 256] = wmref(src_mask, sew, 1'b0);
                    exp_tail = exp_tail + 1; exp_cnt = exp_cnt + 1;
                    exp_data[exp_tail % 256] =
                        wref(src_data, sew, sign_ext, 1'b1);
                    exp_mask[exp_tail % 256] = wmref(src_mask, sew, 1'b1);
                    exp_tail = exp_tail + 1; exp_cnt = exp_cnt + 1;
                end
                2'd1: begin
                    if (!exp_nhave) begin
                        exp_nhave = 1'b1;
                        exp_hold_data = src_data;
                        exp_hold_mask = src_mask;
                    end else begin
                        exp_data[exp_tail % 256] =
                            nref(exp_hold_data, src_data, sew);
                        exp_mask[exp_tail % 256] =
                            nmref(exp_hold_mask, src_mask, sew);
                        exp_tail = exp_tail + 1; exp_cnt = exp_cnt + 1;
                        exp_nhave = 1'b0;
                    end
                end
                default: begin
                    exp_data[exp_tail % 256] = src_data;
                    exp_mask[exp_tail % 256] = src_mask;
                    exp_tail = exp_tail + 1; exp_cnt = exp_cnt + 1;
                end
                endcase
            end
            #1;
            if (dst_valid !== (exp_cnt != 0)) begin
                $display("FAIL stream valid mode=%0d n=%0d valid=%b cnt=%0d",
                         mode, n, dst_valid, exp_cnt);
                errors = errors + 1;
            end else if (exp_cnt != 0 &&
                (dst_data !== exp_data[exp_head % 256] ||
                 dst_mask !== exp_mask[exp_head % 256])) begin
                $display("FAIL stream head mode=%0d n=%0d got=%h/%h exp=%h/%h",
                         mode, n, dst_data, dst_mask,
                         exp_data[exp_head % 256], exp_mask[exp_head % 256]);
                errors = errors + 1;
            end
            if (exp_cnt > 4) begin
                $display("FAIL stream queue overflow mode=%0d n=%0d cnt=%0d",
                         mode, n, exp_cnt);
                errors = errors + 1;
            end
        end
        // drain remaining destination beats
        src_valid = 1'b0; dst_ready = 1'b1;
        for (n = 0; n < 16 && exp_cnt != 0; n = n + 1) begin
            @(posedge clk);
            if (dst_valid) begin
                if (dst_data !== exp_data[exp_head % 256] ||
                    dst_mask !== exp_mask[exp_head % 256]) begin
                    $display("FAIL stream drain mode=%0d got=%h/%h exp=%h/%h",
                             mode, dst_data, dst_mask,
                             exp_data[exp_head % 256], exp_mask[exp_head % 256]);
                    errors = errors + 1;
                end
                exp_head = exp_head + 1;
                exp_cnt  = exp_cnt - 1;
            end
            #1;
            if (dst_valid !== (exp_cnt != 0)) begin
                $display("FAIL stream drain valid mode=%0d valid=%b cnt=%0d",
                         mode, dst_valid, exp_cnt);
                errors = errors + 1;
            end
        end
        if (exp_cnt != 0) begin
            $display("FAIL stream drain timeout mode=%0d cnt=%0d", mode, exp_cnt);
            errors = errors + 1;
        end
        @(posedge clk); #1;
        if (dst_valid) begin
            $display("FAIL stream drain left valid mode=%0d", mode);
            errors = errors + 1;
        end
        // drop any partial narrow beat before the next mode
        @(posedge clk); #1;
        flush = 1'b1;
        @(posedge clk); #1; flush = 1'b0;
    end

    // A3: factor-4 and factor-8 widening in the 8-slot engine converter
    check_wide_n("vf4 e8->e32 sx", 3'd0, 3'd2, 2'd1, 1'b1,
                 64'h807F01FF11223344, 8'hA5);
    check_wide_n("vf4 e8->e32 zx", 3'd0, 3'd2, 2'd1, 1'b0,
                 64'h807F01FF11223344, 8'h5A);
    check_wide_n("vf8 e8->e64 sx", 3'd0, 3'd3, 2'd2, 1'b1,
                 64'h80FF7F01A55A33CC, 8'hF0);
    check_wide_n("vf8 e8->e64 zx", 3'd0, 3'd3, 2'd2, 1'b0,
                 64'h80FF7F01A55A33CC, 8'h0F);
    check_wide_n("vf4 e16->e64 sx", 3'd1, 3'd3, 2'd1, 1'b1,
                 64'h80007FFF12345678, 8'h0F);

    // full 8-slot FIFO backpressure: an 8-beat push needs all eight slots,
    // and one popped slot is not enough for another factor-8 source beat.
    @(negedge clk);
    w8_flush = 1'b1; w8_mode = 2'd0; w8_sew = 3'd0; w8_wfactor = 2'd2;
    w8_sign_ext = 1'b0; w8_src_valid = 1'b0; w8_dst_ready = 1'b0;
    @(posedge clk); #1; w8_flush = 1'b0;
    @(negedge clk);
    w8_src_valid = 1'b1; w8_src_data = 64'h0123456789ABCDEF;
    w8_src_mask = 8'hFF;
    #1;
    if (!w8_src_ready) begin $display("FAIL vf8 full initial ready"); errors = errors + 1; end
    @(posedge clk); #1;
    #1;
    if (w8_src_ready) begin $display("FAIL vf8 full accepted second"); errors = errors + 1; end
    // pop one output -> one free slot, still less than eight
    w8_src_valid = 1'b0; w8_dst_ready = 1'b1;
    @(posedge clk); #1;
    w8_dst_ready = 1'b0;
    w8_src_valid = 1'b1;
    #1;
    if (w8_src_ready) begin $display("FAIL vf8 one slot enough"); errors = errors + 1; end
    @(posedge clk); #1;
    w8_src_valid = 1'b0;
    // flush clears the remaining outputs
    @(negedge clk); w8_flush = 1'b1;
    @(posedge clk); #1; w8_flush = 1'b0;
    #1;
    if (w8_dst_valid) begin $display("FAIL vf8 flush left valid"); errors = errors + 1; end

    if (errors == 0) $display("PASS: aq_rvv_beat_conv (P2d)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

always #5 clk = ~clk;

endmodule
