`timescale 1ns/1ps
module tb_aq_rvv_align_wide;
localparam W = 162, SHW = 8;
reg [W-1:0] x;
reg [SHW-1:0] shift;
reg dir;
wire [W-1:0] aligned;
wire sticky;
integer errors, n, d;
reg [W-1:0] exp;
reg exp_sticky;
aq_rvv_align_wide #(.W(W), .SHW(SHW)) dut(.x(x), .shift(shift), .dir(dir), .aligned(aligned), .sticky(sticky));
task check;
    input [127:0] nm;
    begin
        #1;
        if (aligned !== exp || sticky !== exp_sticky) begin
            $display("FAIL %0s x=%h sh=%0d dir=%b got=%h/%b exp=%h/%b", nm, x, shift, dir, aligned, sticky, exp, exp_sticky);
            errors = errors + 1;
        end
    end
endtask
initial begin
    errors = 0; x = 0; shift = 0; dir = 0;
    dir = 0; x = {W{1'b1}}; shift = 0; exp = x; exp_sticky = 0; check("r0");
    shift = 1; exp = {W{1'b1}} >> 1; exp_sticky = 1; check("r1");
    shift = W-1; exp = 1; exp_sticky = 1; check("r161");
    shift = W; exp = 0; exp_sticky = 1; check("r162");
    shift = W+1; exp = 0; exp_sticky = 1; check("r163");
    dir = 1; shift = 0; exp = x; exp_sticky = 0; check("l0");
    shift = 1; exp = (x << 1); exp_sticky = 0; check("l1");
    shift = W; exp = 0; exp_sticky = 0; check("l162");
    for (d = 0; d < 2; d = d + 1) begin
        dir = d[0];
        for (n = 0; n < 300; n = n + 1) begin
            x = {$random, $random, $random, $random, $random, $random};
            shift = $random;
            if (shift >= W) begin
                exp = 0; exp_sticky = dir ? 0 : |x;
            end else if (dir) begin
                exp = x << shift; exp_sticky = 0;
            end else if (shift == 0) begin
                exp = x; exp_sticky = 0;
            end else begin
                exp = x >> shift;
                exp_sticky = |(x & (({{(W-1){1'b0}},1'b1} << shift) - 1));
            end
            check("random");
        end
    end
    if (errors == 0) $display("PASS: aq_rvv_align_wide (P2v-3b)");
    else $display("FAIL: %0d checks failed", errors);
    $finish;
end
endmodule
