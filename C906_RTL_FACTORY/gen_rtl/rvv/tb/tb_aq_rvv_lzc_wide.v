`timescale 1ns/1ps
module tb_aq_rvv_lzc_wide;
localparam W = 162, CW = 8;
reg [W-1:0] x;
reg mode;
wire [CW-1:0] count;
integer errors, i, n;
reg [CW-1:0] exp;
aq_rvv_lzc_wide #(.W(W), .CW(CW)) dut(.x(x), .mode(mode), .count(count));
function [CW-1:0] ref_count;
    input [W-1:0] v;
    input m;
    integer j;
    reg f;
    begin
        ref_count = 0; f = 0;
        for (j = W-1; j >= 0; j = j - 1)
            if (!f) begin
                if (v[j] === m) ref_count = ref_count + 1;
                else f = 1;
            end
    end
endfunction
task check;
    input [127:0] nm;
    begin
        #1;
        if (count !== exp) begin
            $display("FAIL %0s mode=%b got=%0d exp=%0d x=%h", nm, mode, count, exp, x);
            errors = errors + 1;
        end
    end
endtask
initial begin
    errors = 0; x = 0; mode = 0;
    x = {W{1'b0}}; mode = 0; exp = W; check("all zero");
    x = {W{1'b1}}; mode = 1; exp = W; check("all one");
    x = {W{1'b0}}; x[W-1] = 1; mode = 0; exp = 0; check("top one");
    x = {W{1'b0}}; x[0] = 1; mode = 0; exp = W-1; check("bit0");
    for (n = 0; n < 200; n = n + 1) begin
        x = {$random, $random, $random, $random, $random, $random};
        mode = n[0];
        exp = ref_count(x, mode);
        check("random");
    end
    if (errors == 0) $display("PASS: aq_rvv_lzc_wide (P2v-3b)");
    else $display("FAIL: %0d checks failed", errors);
    $finish;
end
endmodule
