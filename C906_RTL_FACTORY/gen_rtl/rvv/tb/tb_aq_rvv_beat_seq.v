`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_rvv_beat_seq unit test
//
//  - vl/vstart -> beat/element base, body mask, v0 mask, active mask
//  - LMUL 1/2/8 and fractional LMUL register/bank mapping
//  - compare mask destination bank/shift
//  - beat_ack stall, last beat/done, vl=0, vstart>=vl, flush
//------------------------------------------------------------------------------
module tb_aq_rvv_beat_seq;

reg clk, cpurst_b, flush, start, beat_ack;
reg [7:0] vl;
reg [6:0] vstart;
reg [2:0] vsew, vlmul;
reg [2:0] vd_eew, vd_emul, vs2_eew, vs2_emul, vs1_eew, vs1_emul;
reg vm;
reg mask_mode;
reg [4:0] vd, vs2, vs1;
reg [63:0] v0_rdata;

wire [1:0] v0_rbank;
wire start_ready, busy, done, beat_vld, last_beat;
wire [7:0] beat_idx, elem_base, body_mask, v0_mask, active_mask;
wire [63:0] body_mask64, active_mask64;
wire [4:0] vd_reg, vs2_reg, vs1_reg;
wire [1:0] vd_bank, vs2_bank, vs1_bank;
wire [1:0] vd_beat, vs2_beat, vs1_beat;
wire [4:0] mask_dst_reg;
wire [1:0] mask_dst_bank;
wire [5:0] mask_dst_shift;

integer errors;

aq_rvv_beat_seq dut (
    .rvv_clk(clk), .cpurst_b(cpurst_b), .flush(flush),
    .start(start), .beat_ack(beat_ack),
    .vl(vl), .vstart(vstart), .vsew(vsew), .vlmul(vlmul), .vm(vm),
    .vd(vd), .vs2(vs2), .vs1(vs1),
    .vd_eew(vd_eew), .vd_emul(vd_emul),
    .vs2_eew(vs2_eew), .vs2_emul(vs2_emul),
    .vs1_eew(vs1_eew), .vs1_emul(vs1_emul),
    .mask_mode(mask_mode), .carry_mode(1'b0), .mask_data_mode(1'b0),
    .v0_rdata(v0_rdata), .v0_rbank(v0_rbank),
    .start_ready(start_ready), .busy(busy), .done(done),
    .beat_vld(beat_vld), .beat_idx(beat_idx), .elem_base(elem_base),
    .body_mask(body_mask), .v0_mask(v0_mask), .active_mask(active_mask),
    .body_mask64(body_mask64), .active_mask64(active_mask64),
    .vd_reg(vd_reg), .vs2_reg(vs2_reg), .vs1_reg(vs1_reg),
    .vd_bank(vd_bank), .vs2_bank(vs2_bank), .vs1_bank(vs1_bank),
    .vd_beat(vd_beat), .vs2_beat(vs2_beat), .vs1_beat(vs1_beat),
    .mask_dst_reg(mask_dst_reg), .mask_dst_bank(mask_dst_bank),
    .mask_dst_shift(mask_dst_shift), .last_beat(last_beat)
);

always @(*) begin
    case (v0_rbank)
    2'd0: v0_rdata = 64'hA5A5_A5A5_A5A5_A5A5;
    2'd1: v0_rdata = 64'h5A5A_5A5A_5A5A_5A5A;
    default: v0_rdata = 64'h0;
    endcase
end

task launch;
    begin
        @(negedge clk);
        start = 1'b1;
        @(posedge clk); #1;
        start = 1'b0;
    end
endtask

// Same-width launches copy the legacy vsew/vlmul into the per-role metadata.
task do_start;
    begin
        vd_eew = vsew; vd_emul = vlmul;
        vs2_eew = vsew; vs2_emul = vlmul;
        vs1_eew = vsew; vs1_emul = vlmul;
        launch();
    end
endtask

task do_ack;
    begin
        @(negedge clk);
        beat_ack = 1'b1;
        @(posedge clk); #1;
        beat_ack = 1'b0;
    end
endtask

task chk_m64;
    input [255:0] nm;
    input [63:0] ebody, eact;
    begin
        #1;
        if (body_mask64 !== ebody || active_mask64 !== eact) begin
            $display("FAIL %0s: body64=%h act64=%h exp body64=%h act64=%h",
                     nm, body_mask64, active_mask64, ebody, eact);
            errors = errors + 1;
        end
    end
endtask

task chk_beat;
    input [255:0] nm;
    input [7:0]  eb, eelem, ebody, ev0, eactive;
    input [4:0]  evd, evs2, evs1;
    input [1:0]  evdb, evs2b, evs1b;
    input [4:0]  emdst;
    input [1:0]  emdstb;
    input [5:0]  emdsts;
    input        elast;
    begin
        #1;
        if (beat_idx !== eb || elem_base !== eelem ||
            body_mask !== ebody || v0_mask !== ev0 || active_mask !== eactive ||
            vd_reg !== evd || vs2_reg !== evs2 || vs1_reg !== evs1 ||
            vd_bank !== evdb || vs2_bank !== evs2b || vs1_bank !== evs1b ||
            vd_beat !== evdb || vs2_beat !== evs2b || vs1_beat !== evs1b ||
            mask_dst_reg !== emdst || mask_dst_bank !== emdstb ||
            mask_dst_shift !== emdsts || last_beat !== elast) begin
            $display("FAIL %0s: beat=%0d elem=%0d body=%h v0=%h act=%h reg=%0d/%0d/%0d bank=%0d/%0d/%0d mdst=%0d/%0d/%0d last=%b",
                     nm, beat_idx, elem_base, body_mask, v0_mask, active_mask,
                     vd_reg, vs2_reg, vs1_reg, vd_bank, vs2_bank, vs1_bank,
                     mask_dst_reg, mask_dst_bank, mask_dst_shift, last_beat);
            $display("      exp: beat=%0d elem=%0d body=%h v0=%h act=%h reg=%0d/%0d/%0d bank=%0d/%0d/%0d mdst=%0d/%0d/%0d last=%b",
                     eb, eelem, ebody, ev0, eactive,
                     evd, evs2, evs1, evdb, evs2b, evs1b,
                     emdst, emdstb, emdsts, elast);
            errors = errors + 1;
        end
    end
endtask

initial begin
    clk = 0;
    cpurst_b = 0;
    flush = 0; start = 0; beat_ack = 0;
    vl = 0; vstart = 0; vsew = 0; vlmul = 0; vm = 1; mask_mode = 0;
    vd_eew = 0; vd_emul = 0; vs2_eew = 0; vs2_emul = 0;
    vs1_eew = 0; vs1_emul = 0;
    vd = 0; vs2 = 0; vs1 = 0;
    errors = 0;

    repeat (3) @(posedge clk);
    cpurst_b = 1;
    repeat (2) @(posedge clk);

    //--------------------------------------------------------------
    // e8, LMUL=1, vl=16, vstart=0, unmasked: 2 beats over one register
    //--------------------------------------------------------------
    vl = 8'd16; vstart = 0; vsew = 0; vlmul = 0; vm = 1;
    vd = 5'd4; vs2 = 5'd8; vs1 = 5'd12;
    do_start();
    if (!busy || done) begin $display("FAIL start busy/done"); errors=errors+1; end
    chk_beat("e8 m1 b0", 8'd0, 8'd0, 8'hFF, 8'hA5, 8'hFF,
             5'd4, 5'd8, 5'd12, 2'd0, 2'd0, 2'd0, 5'd4, 2'd0, 6'd0, 1'b0);
    do_ack();
    chk_beat("e8 m1 b1", 8'd1, 8'd8, 8'hFF, 8'hA5, 8'hFF,
             5'd4, 5'd8, 5'd12, 2'd1, 2'd1, 2'd1, 5'd4, 2'd0, 6'd8, 1'b1);
    do_ack();
    if (!done || busy) begin $display("FAIL e8 m1 done"); errors=errors+1; end

    //--------------------------------------------------------------
    // e8, LMUL=1, vl=16, vstart=5, masked
    //--------------------------------------------------------------
    vl = 8'd16; vstart = 7'd5; vsew = 0; vlmul = 0; vm = 0;
    do_start();
    chk_beat("e8 m1 vstart5 b0", 8'd0, 8'd0, 8'hE0, 8'hA5, 8'hA0,
             5'd4, 5'd8, 5'd12, 2'd0, 2'd0, 2'd0, 5'd4, 2'd0, 6'd0, 1'b0);
    do_ack();
    chk_beat("e8 m1 vstart5 b1", 8'd1, 8'd8, 8'hFF, 8'hA5, 8'hA5,
             5'd4, 5'd8, 5'd12, 2'd1, 2'd1, 2'd1, 5'd4, 2'd0, 6'd8, 1'b1);
    do_ack();

    //--------------------------------------------------------------
    // e8, LMUL=1, vl=16, vstart=9, masked: starts at beat 1
    //--------------------------------------------------------------
    vl = 8'd16; vstart = 7'd9; vsew = 0; vlmul = 0; vm = 0;
    do_start();
    chk_beat("e8 m1 vstart9", 8'd1, 8'd8, 8'hFE, 8'hA5, 8'hA4,
             5'd4, 5'd8, 5'd12, 2'd1, 2'd1, 2'd1, 5'd4, 2'd0, 6'd8, 1'b1);
    do_ack();

    //--------------------------------------------------------------
    // e8, LMUL=8, vl=128: 16 beats; check the bank-crossing beats
    //--------------------------------------------------------------
    vl = 8'd128; vstart = 0; vsew = 0; vlmul = 3'd3; vm = 1;
    vd = 5'd24; vs2 = 5'd0; vs1 = 5'd8;
    do_start();
    chk_beat("e8 m8 b0", 8'd0, 8'd0, 8'hFF, 8'hA5, 8'hFF,
             5'd24, 5'd0, 5'd8, 2'd0, 2'd0, 2'd0, 5'd24, 2'd0, 6'd0, 1'b0);
    do_ack();
    chk_beat("e8 m8 b1", 8'd1, 8'd8, 8'hFF, 8'hA5, 8'hFF,
             5'd24, 5'd0, 5'd8, 2'd1, 2'd1, 2'd1, 5'd24, 2'd0, 6'd8, 1'b0);
    do_ack();
    chk_beat("e8 m8 b2", 8'd2, 8'd16, 8'hFF, 8'hA5, 8'hFF,
             5'd25, 5'd1, 5'd9, 2'd0, 2'd0, 2'd0, 5'd24, 2'd0, 6'd16, 1'b0);
    do_ack();
    // advance to beat 8 (element 64 -> v0 bank 1)
    repeat (5) do_ack();
    chk_beat("e8 m8 b8", 8'd8, 8'd64, 8'hFF, 8'h5A, 8'hFF,
             5'd28, 5'd4, 5'd12, 2'd0, 2'd0, 2'd0, 5'd24, 2'd1, 6'd0, 1'b0);
    // advance to the last beat (15)
    repeat (7) do_ack();
    chk_beat("e8 m8 b15", 8'd15, 8'd120, 8'hFF, 8'h5A, 8'hFF,
             5'd31, 5'd7, 5'd15, 2'd1, 2'd1, 2'd1, 5'd24, 2'd1, 6'd56, 1'b1);
    do_ack();
    if (!done || busy) begin $display("FAIL e8 m8 done"); errors=errors+1; end

    //--------------------------------------------------------------
    // e16, LMUL=2, vl=16: 4 beats, two registers
    //--------------------------------------------------------------
    vl = 8'd16; vstart = 0; vsew = 1; vlmul = 1; vm = 1;
    vd = 5'd8; vs2 = 5'd16; vs1 = 5'd24;
    do_start();
    chk_beat("e16 m2 b0", 8'd0, 8'd0, 8'h0F, 8'h05, 8'h0F,
             5'd8, 5'd16, 5'd24, 2'd0, 2'd0, 2'd0, 5'd8, 2'd0, 6'd0, 1'b0);
    do_ack();
    chk_beat("e16 m2 b1", 8'd1, 8'd4, 8'h0F, 8'h0A, 8'h0F,
             5'd8, 5'd16, 5'd24, 2'd1, 2'd1, 2'd1, 5'd8, 2'd0, 6'd4, 1'b0);
    do_ack();
    chk_beat("e16 m2 b2", 8'd2, 8'd8, 8'h0F, 8'h05, 8'h0F,
             5'd9, 5'd17, 5'd25, 2'd0, 2'd0, 2'd0, 5'd8, 2'd0, 6'd8, 1'b0);
    do_ack();
    chk_beat("e16 m2 b3", 8'd3, 8'd12, 8'h0F, 8'h0A, 8'h0F,
             5'd9, 5'd17, 5'd25, 2'd1, 2'd1, 2'd1, 5'd8, 2'd0, 6'd12, 1'b1);
    do_ack();

    //--------------------------------------------------------------
    // fractional LMUL: 1/2, 1/4, 1/8
    //--------------------------------------------------------------
    vl = 8'd8; vstart = 0; vsew = 0; vlmul = 3'd7; vm = 1;
    vd = 5'd4; vs2 = 5'd8; vs1 = 5'd12;
    do_start();
    chk_beat("e8 mf2", 8'd0, 8'd0, 8'hFF, 8'hA5, 8'hFF,
             5'd4, 5'd8, 5'd12, 2'd0, 2'd0, 2'd0, 5'd4, 2'd0, 6'd0, 1'b1);
    do_ack();

    vl = 8'd4; vlmul = 3'd6;
    do_start();
    chk_beat("e8 mf4", 8'd0, 8'd0, 8'h0F, 8'hA5, 8'h0F,
             5'd4, 5'd8, 5'd12, 2'd0, 2'd0, 2'd0, 5'd4, 2'd0, 6'd0, 1'b1);
    do_ack();

    vl = 8'd2; vlmul = 3'd5;
    do_start();
    chk_beat("e8 mf8", 8'd0, 8'd0, 8'h03, 8'hA5, 8'h03,
             5'd4, 5'd8, 5'd12, 2'd0, 2'd0, 2'd0, 5'd4, 2'd0, 6'd0, 1'b1);
    do_ack();

    //--------------------------------------------------------------
    // vl=0 and vstart>=vl: no beats, single done pulse
    //--------------------------------------------------------------
    vl = 8'd0; vstart = 0; vsew = 0; vlmul = 0; vm = 1;
    do_start();
    if (busy || !done) begin $display("FAIL vl0 done"); errors=errors+1; end
    @(posedge clk); #1;
    if (done) begin $display("FAIL vl0 done pulse not cleared"); errors=errors+1; end

    vl = 8'd8; vstart = 7'd8;
    do_start();
    if (busy || !done) begin $display("FAIL vstart>=vl"); errors=errors+1; end
    @(posedge clk); #1;

    //--------------------------------------------------------------
    // beat_ack stall: beat must not advance without ack
    //--------------------------------------------------------------
    vl = 8'd16; vstart = 0; vsew = 0; vlmul = 0; vm = 1;
    do_start();
    repeat (3) @(posedge clk);
    if (beat_idx !== 0) begin $display("FAIL ack stall beat=%0d", beat_idx); errors=errors+1; end
    do_ack();
    if (beat_idx !== 1) begin $display("FAIL ack advance beat=%0d", beat_idx); errors=errors+1; end
    do_ack();

    //--------------------------------------------------------------
    // flush aborts the sequence
    //--------------------------------------------------------------
    do_start();
    @(negedge clk); flush = 1'b1;
    @(posedge clk); #1; flush = 1'b0;
    if (busy || done) begin $display("FAIL flush busy=%b done=%b", busy, done); errors=errors+1; end


    //--------------------------------------------------------------
    // Mixed-EEW addressing (A1)
    //--------------------------------------------------------------
    // Widening vwadd at SEW=32/m1: vd e64/m2, vs2/vs1 e32/m1, vl=4.
    // One 64-bit beat of e32 sources covers two e64 destination beats.
    vl = 8'd4; vstart = 0; vm = 1;
    vsew = 3'd3; vlmul = 3'd1;              // legacy fields ignored
    vd = 5'd2; vs2 = 5'd8; vs1 = 5'd12;
    vd_eew = 3'd3;  vd_emul = 3'd1;         // e64/m2
    vs2_eew = 3'd2; vs2_emul = 3'd0;        // e32/m1
    vs1_eew = 3'd2; vs1_emul = 3'd0;
    launch();
    chk_beat("mixed widen b0", 8'd0, 8'd0, 8'h01, 8'h01, 8'h01,
             5'd2, 5'd8, 5'd12, 2'd0, 2'd0, 2'd0,
             5'd2, 2'd0, 6'd0, 1'b0);
    do_ack();
    chk_beat("mixed widen b1", 8'd1, 8'd1, 8'h01, 8'h00, 8'h01,
             5'd2, 5'd8, 5'd12, 2'd1, 2'd0, 2'd0,
             5'd2, 2'd0, 6'd1, 1'b0);
    do_ack();
    chk_beat("mixed widen b2", 8'd2, 8'd2, 8'h01, 8'h01, 8'h01,
             5'd3, 5'd8, 5'd12, 2'd0, 2'd1, 2'd1,
             5'd2, 2'd0, 6'd2, 1'b0);
    do_ack();
    chk_beat("mixed widen b3", 8'd3, 8'd3, 8'h01, 8'h00, 8'h01,
             5'd3, 5'd8, 5'd12, 2'd1, 2'd1, 2'd1,
             5'd2, 2'd0, 6'd3, 1'b1);
    do_ack();
    if (!done || busy) begin $display("FAIL mixed widen done"); errors=errors+1; end

    // Narrowing vnsrl at SEW=32/m1: vd e32/m1, vs2 e64/m2, vl=4.
    // Destination beat b takes the source beat b<<1 (the second beat of the
    // pair is gathered by the beat converter).
    vl = 8'd4; vstart = 0; vm = 1;
    vd = 5'd4; vs2 = 5'd2; vs1 = 5'd8;
    vd_eew = 3'd2;  vd_emul = 3'd0;         // e32/m1
    vs2_eew = 3'd3; vs2_emul = 3'd1;        // e64/m2
    vs1_eew = 3'd2; vs1_emul = 3'd0;
    launch();
    chk_beat("mixed narrow b0", 8'd0, 8'd0, 8'h03, 8'h01, 8'h03,
             5'd4, 5'd2, 5'd8, 2'd0, 2'd0, 2'd0,
             5'd4, 2'd0, 6'd0, 1'b0);
    do_ack();
    chk_beat("mixed narrow b1", 8'd1, 8'd2, 8'h03, 8'h01, 8'h03,
             5'd4, 5'd3, 5'd8, 2'd1, 2'd0, 2'd1,
             5'd4, 2'd0, 6'd2, 1'b1);
    do_ack();
    if (!done || busy) begin $display("FAIL mixed narrow done"); errors=errors+1; end

    // Fractional source EMUL: vzext.vf4 has source e8/mf4, so the source
    // address stays at its base register, bank 0, beat 0 for every beat.
    vl = 8'd4; vstart = 0; vm = 1;
    vd = 5'd4; vs2 = 5'd2; vs1 = 5'd8;
    vd_eew = 3'd2;  vd_emul = 3'd0;         // e32/m1
    vs2_eew = 3'd0; vs2_emul = 3'd6;        // e8/mf4
    vs1_eew = 3'd2; vs1_emul = 3'd0;
    launch();
    chk_beat("mixed frac b0", 8'd0, 8'd0, 8'h03, 8'h01, 8'h03,
             5'd4, 5'd2, 5'd8, 2'd0, 2'd0, 2'd0,
             5'd4, 2'd0, 6'd0, 1'b0);
    do_ack();
    chk_beat("mixed frac b1", 8'd1, 8'd2, 8'h03, 8'h01, 8'h03,
             5'd4, 5'd2, 5'd8, 2'd1, 2'd0, 2'd1,
             5'd4, 2'd0, 6'd2, 1'b1);
    do_ack();
    if (!done || busy) begin $display("FAIL mixed frac done"); errors=errors+1; end

    // Destination EEW drives body/mask geometry: widening vwadd at SEW=8,
    // vd e16/m2, vs2/vs1 e8/m1, vl=8 masked by v0.
    vl = 8'd8; vstart = 0; vm = 0;
    vd = 5'd2; vs2 = 5'd8; vs1 = 5'd12;
    vd_eew = 3'd1;  vd_emul = 3'd1;         // e16/m2
    vs2_eew = 3'd0; vs2_emul = 3'd0;        // e8/m1
    vs1_eew = 3'd0; vs1_emul = 3'd0;
    launch();
    chk_beat("mixed dest-e16 b0", 8'd0, 8'd0, 8'h0F, 8'h05, 8'h05,
             5'd2, 5'd8, 5'd12, 2'd0, 2'd0, 2'd0,
             5'd2, 2'd0, 6'd0, 1'b0);
    do_ack();
    chk_beat("mixed dest-e16 b1", 8'd1, 8'd4, 8'h0F, 8'h0A, 8'h0A,
             5'd2, 5'd8, 5'd12, 2'd1, 2'd0, 2'd0,
             5'd2, 2'd0, 6'd4, 1'b1);
    do_ack();
    if (!done || busy) begin $display("FAIL mixed dest-e16 done"); errors=errors+1; end

    // Fractional destination EMUL: all roles stay at their base register
    // even though the destination beat index advances (only one beat).
    vl = 8'd4; vstart = 0; vm = 1;
    vd = 5'd4; vs2 = 5'd8; vs1 = 5'd12;
    vd_eew = 3'd1;  vd_emul = 3'd7;         // e16/mf2
    vs2_eew = 3'd1; vs2_emul = 3'd7;
    vs1_eew = 3'd1; vs1_emul = 3'd7;
    launch();
    chk_beat("mixed frac dst", 8'd0, 8'd0, 8'h0F, 8'h05, 8'h0F,
             5'd4, 5'd8, 5'd12, 2'd0, 2'd0, 2'd0,
             5'd4, 2'd0, 6'd0, 1'b1);
    do_ack();
    if (!done || busy) begin $display("FAIL mixed frac dst done"); errors=errors+1; end

    //--------------------------------------------------------------
    // Mask-logical mode: whole VLEN mask register, 2 64-bit beats, bits
    // [vstart, vl) independent of SEW/LMUL, no v0 mask.
    //--------------------------------------------------------------
    // vl=80 crosses the 64-bit beat boundary; e32/m2 metadata is ignored.
    vl = 8'd80; vstart = 7'd0; vm = 1; mask_mode = 1;
    vsew = 3'd2; vlmul = 3'd1;
    vd = 5'd4; vs2 = 5'd8; vs1 = 5'd12;
    vd_eew = 3'd2;  vd_emul = 3'd0;
    vs2_eew = 3'd3; vs2_emul = 3'd1;
    vs1_eew = 3'd0; vs1_emul = 3'd7;
    launch();
    chk_beat("masklog b0", 8'd0, 8'd0, 8'h00, 8'h00, 8'h00,
             5'd4, 5'd8, 5'd12, 2'd0, 2'd0, 2'd0,
             5'd4, 2'd0, 6'd0, 1'b0);
    chk_m64("masklog b0", 64'hFFFF_FFFF_FFFF_FFFF, 64'hFFFF_FFFF_FFFF_FFFF);
    do_ack();
    chk_beat("masklog b1", 8'd1, 8'd64, 8'h00, 8'h00, 8'h00,
             5'd4, 5'd8, 5'd12, 2'd1, 2'd1, 2'd1,
             5'd4, 2'd1, 6'd0, 1'b1);
    chk_m64("masklog b1", 64'h0000_0000_0000_FFFF, 64'h0000_0000_0000_FFFF);
    do_ack();
    if (!done || busy) begin $display("FAIL masklog vl80 done"); errors=errors+1; end

    // vstart=70, vl=100 starts at beat 1 with bits 6..35 of that beat active.
    vl = 8'd100; vstart = 7'd70; vm = 1; mask_mode = 1;
    launch();
    chk_beat("masklog vstart70", 8'd1, 8'd64, 8'h00, 8'h00, 8'h00,
             5'd4, 5'd8, 5'd12, 2'd1, 2'd1, 2'd1,
             5'd4, 2'd1, 6'd0, 1'b1);
    chk_m64("masklog vstart70", 64'h0000_000F_FFFF_FFC0, 64'h0000_000F_FFFF_FFC0);
    do_ack();
    if (!done || busy) begin $display("FAIL masklog vstart70 done"); errors=errors+1; end

    // vl=64 is a single beat; vl=128 spans both beats.
    vl = 8'd64; vstart = 7'd0; vm = 1; mask_mode = 1;
    launch();
    chk_beat("masklog vl64", 8'd0, 8'd0, 8'h00, 8'h00, 8'h00,
             5'd4, 5'd8, 5'd12, 2'd0, 2'd0, 2'd0,
             5'd4, 2'd0, 6'd0, 1'b1);
    chk_m64("masklog vl64", 64'hFFFF_FFFF_FFFF_FFFF, 64'hFFFF_FFFF_FFFF_FFFF);
    do_ack();
    if (!done || busy) begin $display("FAIL masklog vl64 done"); errors=errors+1; end

    vl = 8'd128; vstart = 7'd0; vm = 1; mask_mode = 1;
    launch();
    chk_beat("masklog vl128 b0", 8'd0, 8'd0, 8'h00, 8'h00, 8'h00,
             5'd4, 5'd8, 5'd12, 2'd0, 2'd0, 2'd0,
             5'd4, 2'd0, 6'd0, 1'b0);
    chk_m64("masklog vl128 b0", 64'hFFFF_FFFF_FFFF_FFFF, 64'hFFFF_FFFF_FFFF_FFFF);
    do_ack();
    chk_beat("masklog vl128 b1", 8'd1, 8'd64, 8'h00, 8'h00, 8'h00,
             5'd4, 5'd8, 5'd12, 2'd1, 2'd1, 2'd1,
             5'd4, 2'd1, 6'd0, 1'b1);
    chk_m64("masklog vl128 b1", 64'hFFFF_FFFF_FFFF_FFFF, 64'hFFFF_FFFF_FFFF_FFFF);
    do_ack();
    if (!done || busy) begin $display("FAIL masklog vl128 done"); errors=errors+1; end

    // vl=0 and vstart>=vl are defined no-ops with a single done pulse.
    vl = 8'd0; vstart = 7'd0; vm = 1; mask_mode = 1;
    launch();
    if (busy || !done) begin $display("FAIL masklog vl0 done"); errors=errors+1; end
    @(posedge clk); #1;

    vl = 8'd64; vstart = 7'd64; vm = 1; mask_mode = 1;
    launch();
    if (busy || !done) begin $display("FAIL masklog vstart=vl done"); errors=errors+1; end
    @(posedge clk); #1;

    vl = 8'd70; vstart = 7'd70; vm = 1; mask_mode = 1;
    launch();
    if (busy || !done) begin $display("FAIL masklog vstart>=vl done"); errors=errors+1; end
    @(posedge clk); #1;

    // vm=0 suppresses the active mask but not the body mask.
    vl = 8'd4; vstart = 7'd0; vm = 0; mask_mode = 1;
    launch();
    chk_beat("masklog vm0", 8'd0, 8'd0, 8'h00, 8'h00, 8'h00,
             5'd4, 5'd8, 5'd12, 2'd0, 2'd0, 2'd0,
             5'd4, 2'd0, 6'd0, 1'b1);
    chk_m64("masklog vm0", 64'h0000_0000_0000_000F, 64'h0);
    do_ack();
    if (!done || busy) begin $display("FAIL masklog vm0 done"); errors=errors+1; end
    mask_mode = 0;

    if (errors == 0) $display("PASS: aq_rvv_beat_seq");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

always #5 clk = ~clk;

endmodule
