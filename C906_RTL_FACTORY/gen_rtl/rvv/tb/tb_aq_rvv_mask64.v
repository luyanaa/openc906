`timescale 1ns/1ps
//======================================================================
// tb_aq_rvv_mask64.v -- staged 8-bit and 64-bit mask network checks
//
// Exhaustive over all 256 8-bit inputs and directed/random 64-bit inputs.
// The reference model uses the old ripple loops; the DUTs are the staged
// networks.  Checks exclusive/inclusive prefix OR, popcount and ctz.
//======================================================================
module tb_aq_rvv_mask64;
    reg  [7:0]  x8;
    wire [3:0]  pop8;
    wire [31:0] pref8;
    reg  [63:0] x64;
    wire [63:0] pinc, pprev;
    wire [7:0]  pop64;
    wire [6:0]  ctz64;
    wire        ctz_v;

    aq_rvv_mask8  u8 (.x(x8), .pop(pop8), .prefix(pref8));
    aq_rvv_mask64 u64 (.x(x64), .prefix_inc(pinc), .prefix_prev(pprev),
                       .pop(pop64), .ctz(ctz64), .ctz_valid(ctz_v));

    integer errors, checks, i, j, k;
    reg [3:0]  epop;
    reg [3:0]  epref;
    reg [63:0] einc, eprev;
    reg [7:0]  epop64;
    reg [6:0]  ectz;
    reg        ev;
    reg [63:0] rnd;
    reg [31:0] lfsr;

    task chk8;
        input [7:0] v;
        begin
            x8 = v; #1;
            epop = 0;
            for (i = 0; i < 8; i = i + 1) epop = epop + v[i];
            if (pop8 !== epop) begin
                $display("FAIL mask8 pop x=%02x got=%0d exp=%0d", v, pop8, epop);
                errors = errors + 1;
            end
            for (j = 0; j < 8; j = j + 1) begin
                epref = 0;
                for (i = 0; i < j; i = i + 1) epref = epref + v[i];
                if (pref8[j*4 +: 4] !== epref) begin
                    $display("FAIL mask8 pref x=%02x i=%0d got=%0d exp=%0d",
                             v, j, pref8[j*4 +: 4], epref);
                    errors = errors + 1;
                end
            end
            checks = checks + 9;
        end
    endtask

    task chk64;
        input [63:0] v;
        begin
            x64 = v; #1;
            einc = 64'd0; eprev = 64'd0;
            epop64 = 8'd0;
            ectz = 7'd0; ev = 1'b0;
            for (i = 0; i < 64; i = i + 1) begin
                if (i > 0) eprev[i] = eprev[i-1] | v[i-1];
                if (i == 0) eprev[0] = 1'b0;
                einc[i] = eprev[i] | v[i];
                epop64 = epop64 + v[i];
                if (!ev && v[i]) begin ectz = i[6:0]; ev = 1'b1; end
            end
            if (pinc !== einc) begin
                $display("FAIL mask64 pinc x=%016x got=%016x exp=%016x", v, pinc, einc);
                errors = errors + 1;
            end
            if (pprev !== eprev) begin
                $display("FAIL mask64 pprev x=%016x got=%016x exp=%016x", v, pprev, eprev);
                errors = errors + 1;
            end
            if (pop64 !== epop64) begin
                $display("FAIL mask64 pop x=%016x got=%0d exp=%0d", v, pop64, epop64);
                errors = errors + 1;
            end
            if (ctz_v !== ev || (ev && ctz64 !== ectz)) begin
                $display("FAIL mask64 ctz x=%016x got=%0d/%b exp=%0d/%b",
                         v, ctz64, ctz_v, ectz, ev);
                errors = errors + 1;
            end
            checks = checks + 4;
        end
    endtask

    initial begin
        errors = 0; checks = 0; x8 = 0; x64 = 0;
        for (k = 0; k < 256; k = k + 1) chk8(k[7:0]);
        chk64(64'd0);
        chk64(64'hffff_ffff_ffff_ffff);
        for (k = 0; k < 64; k = k + 1) chk64(64'd1 << k);
        chk64(64'h0123_4567_89ab_cdef);
        chk64(64'hffff_ffff_0000_0000);
        chk64(64'h0000_0000_ffff_ffff);
        lfsr = 32'h1bad_f00d;
        for (k = 0; k < 512; k = k + 1) begin
            lfsr = {lfsr[30:0], lfsr[31] ^ lfsr[21] ^ lfsr[1] ^ lfsr[0]};
            rnd = {lfsr, ~lfsr};
            chk64(rnd);
            chk64(rnd << (k % 64));
        end
        if (errors == 0) $display("PASS: aq_rvv_mask64 (%0d checks)", checks);
        else $display("FAIL: aq_rvv_mask64 (%0d errors / %0d checks)", errors, checks);
        $finish;
    end
endmodule
