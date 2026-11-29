`timescale 1ns/1ps
module tb_aq_rvv_sig_align;
reg [63:0] sig;
reg [6:0] shift;
reg dir;
wire [63:0] aligned;
wire sticky;
integer errors, n, s;
reg [63:0] exp;
reg exp_sticky;

aq_rvv_sig_align dut(.sig(sig), .shift(shift), .dir(dir), .aligned(aligned), .sticky(sticky));

task check;
    input [127:0] nm;
    begin
        #1;
        if (aligned !== exp || sticky !== exp_sticky) begin
            $display("FAIL %0s sig=%h shift=%0d dir=%b got=%h/%b exp=%h/%b",
                     nm, sig, shift, dir, aligned, sticky, exp, exp_sticky);
            errors = errors + 1;
        end
    end
endtask

initial begin
    errors = 0; sig = 0; shift = 0; dir = 0;

    // right alignment with sticky
    dir = 0;
    sig = 64'h0123456789ABCDEF; shift = 0;
    exp = sig; exp_sticky = 0; check("right 0");
    sig = 64'h8000000000000000; shift = 1;
    exp = 64'h4000000000000000; exp_sticky = 0; check("right 1");
    sig = 64'h8000000000000001; shift = 1;
    exp = 64'h4000000000000000; exp_sticky = 1; check("right sticky");
    sig = 64'hFFFFFFFFFFFFFFFF; shift = 63;
    exp = 64'h1; exp_sticky = 1; check("right 63");
    sig = 64'hFFFFFFFFFFFFFFFF; shift = 64;
    exp = 64'h0; exp_sticky = 1; check("right 64");
    sig = 64'h0; shift = 7;
    exp = 64'h0; exp_sticky = 0; check("right zero");

    // left normalization
    dir = 1;
    sig = 64'h1; shift = 1;
    exp = 64'h2; exp_sticky = 0; check("left 1");
    sig = 64'h8000000000000000; shift = 1;
    exp = 64'h0; exp_sticky = 0; check("left overflow");
    sig = 64'h1; shift = 63;
    exp = 64'h8000000000000000; exp_sticky = 0; check("left 63");
    sig = 64'hFFFFFFFFFFFFFFFF; shift = 64;
    exp = 64'h0; exp_sticky = 0; check("left 64");

    // random both directions
    for (s = 0; s < 2; s = s + 1) begin
        dir = s[0];
        for (n = 0; n < 300; n = n + 1) begin
            sig = {$random, $random};
            shift = $random;
            if (dir) begin
                exp = (shift >= 64) ? 64'b0 : (sig << shift);
                exp_sticky = 0;
            end else if (shift == 0) begin
                exp = sig; exp_sticky = 0;
            end else if (shift >= 64) begin
                exp = 64'b0; exp_sticky = |sig;
            end else begin
                exp = sig >> shift;
                exp_sticky = |(sig & ((64'b1 << shift) - 1));
            end
            check("random");
        end
    end

    if (errors == 0) $display("PASS: aq_rvv_sig_align (P2v-2)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end
endmodule
