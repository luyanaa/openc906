`timescale 1ns/1ps
module tb_aq_rvv_round_inc;
reg [63:0] sig;
reg sign, guard, round_bit, sticky, lsb, is_fp;
reg [2:0] rm;
reg [1:0] vxrm;
wire inc, carry, inexact, rod_set;
wire [63:0] rounded;
integer errors, n, s, r;
reg exp_inc, exp_carry, exp_inexact;
reg exp_rod;
reg [63:0] exp_rounded;
reg [64:0] sum65;

aq_rvv_round_inc dut(
    .sig(sig), .sign(sign), .guard(guard), .round_bit(round_bit),
    .sticky(sticky), .lsb(lsb), .is_fp(is_fp), .rm(rm), .vxrm(vxrm),
    .inc(inc), .rounded(rounded), .carry(carry),
    .inexact(inexact), .rod_set(rod_set));

task check;
    input [127:0] nm;
    begin
        #1;
        if (inc !== exp_inc || rounded !== exp_rounded || carry !== exp_carry ||
            inexact !== exp_inexact || rod_set !== exp_rod) begin
            $display("FAIL %0s sig=%h fp=%b rm=%0d vxrm=%0d g/r/s/l=%b%b%b%b got inc=%b rnd=%h c=%b inx=%b rod=%b exp %b/%h/%b/%b/%b",
                     nm, sig, is_fp, rm, vxrm, guard, round_bit, sticky, lsb,
                     inc, rounded, carry, inexact, rod_set,
                     exp_inc, exp_rounded, exp_carry, exp_inexact, exp_rod);
            errors = errors + 1;
        end
    end
endtask

task calc;
    input [63:0] sv;
    input sg, g, rb, st, l;
    input fp;
    input [2:0] rmode;
    input [1:0] vxm;
    begin
        exp_inexact = g | rb | st;
        exp_rod = (!fp) && (vxm == 2'b11) && exp_inexact;
        if (fp) begin
            case (rmode)
            3'b000: exp_inc = g & (rb | st | l);
            3'b001: exp_inc = 0;
            3'b010: exp_inc = sg & (g | rb | st);
            3'b011: exp_inc = (~sg) & (g | rb | st);
            3'b100: exp_inc = g;
            default: exp_inc = 0;
            endcase
        end else begin
            case (vxm)
            2'b00: exp_inc = g;
            2'b01: exp_inc = g & (st | l);
            2'b10: exp_inc = 0;
            default: exp_inc = 0;
            endcase
        end
        sum65 = {1'b0, sv} + {64'b0, exp_inc};
        exp_rounded = sum65[63:0] | {63'b0, exp_rod};
        exp_carry = sum65[64];
    end
endtask

initial begin
    errors = 0; sig = 0; sign=0; guard=0; round_bit=0; sticky=0; lsb=0;
    is_fp = 0; rm = 0; vxrm = 0;

    // exhaustive control combinations, two directed significands
    for (r = 0; r < 6; r = r + 1) begin
        for (s = 0; s < 32; s = s + 1) begin
            sign = s[0]; guard = s[1]; round_bit = s[2]; sticky = s[3]; lsb = s[4];
            sig = (r == 0) ? 64'h0123456789ABCDEF :
                  (r == 1) ? 64'hFFFFFFFFFFFFFFFF : {$random, $random};
            is_fp = (r < 5);
            rm = r[2:0]; vxrm = r[1:0];
            calc(sig, sign, guard, round_bit, sticky, lsb, is_fp, rm, vxrm);
            check("directed");
        end
    end

    // random significands across each rounding mode
    for (r = 0; r < 5; r = r + 1) begin
        for (n = 0; n < 100; n = n + 1) begin
            sig = {$random, $random};
            sign = $random; guard = $random; round_bit = $random;
            sticky = $random; lsb = $random;
            is_fp = 1; rm = r[2:0];
            calc(sig, sign, guard, round_bit, sticky, lsb, 1'b1, rm, 2'b00);
            check("fp random");
        end
    end
    for (r = 0; r < 4; r = r + 1) begin
        for (n = 0; n < 100; n = n + 1) begin
            sig = {$random, $random};
            sign = 0; guard = $random; round_bit = $random;
            sticky = $random; lsb = $random;
            is_fp = 0; vxrm = r[1:0];
            calc(sig, sign, guard, round_bit, sticky, lsb, 1'b0, 3'b000, vxrm);
            check("fixed random");
        end
    end

    if (errors == 0) $display("PASS: aq_rvv_round_inc (P2v-2)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end
endmodule
