`timescale 1ns/1ps
module tb_aq_rvv_add_wide;
localparam W = 162;
reg [W-1:0] a,b;
reg sub;
wire [W-1:0] sum;
wire carry;
integer errors, n;
reg [W:0] exp;
aq_rvv_add_wide #(.W(W)) dut(.a(a), .b(b), .sub(sub), .sum(sum), .carry(carry));
task check;
    input [127:0] nm;
    begin
        #1;
        if ({carry,sum} !== exp) begin
            $display("FAIL %0s a=%h b=%h sub=%b got=%b/%h exp=%b/%h", nm, a, b, sub, carry, sum, exp[W], exp[W-1:0]);
            errors = errors + 1;
        end
    end
endtask
initial begin
    errors = 0; a = 0; b = 0; sub = 0;
    a = {W{1'b1}}; b = 1; sub = 0; exp = {1'b1, {W{1'b0}}}; check("carry");
    a = 0; b = 1; sub = 1; exp = {W{1'b1}}; check("borrow");
    a = 5; b = 3; sub = 1; exp = 0; exp[W] = 1; exp[1:0] = 2'b10; check("sub no borrow");
    for (n = 0; n < 300; n = n + 1) begin
        a = {$random, $random, $random, $random, $random, $random};
        b = {$random, $random, $random, $random, $random, $random};
        sub = n[0];
        exp = sub ? ({1'b0,a} + {1'b0,~b} + {{W{1'b0}},1'b1}) : ({1'b0,a} + {1'b0,b});
        check("random");
    end
    if (errors == 0) $display("PASS: aq_rvv_add_wide (P2v-3b)");
    else $display("FAIL: %0d checks failed", errors);
    $finish;
end
endmodule
