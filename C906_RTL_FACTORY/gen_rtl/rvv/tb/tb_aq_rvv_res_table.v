`timescale 1ns/1ps
//------------------------------------------------------------------------------
// Resource Reservation Table / profile unit test (P2v-1)
//
// Checks that single-issue does not over-reserve fused resources:
//  - back-to-back integer ALU ops issue
//  - overlapping FP pipelines with a shared adder/shifter/LZC stall
//  - blocked DIV/SQRT and flush release
//------------------------------------------------------------------------------
module tb_aq_rvv_res_table;

reg         clk, cpurst_b, flush, issue_valid, block;
reg  [3:0]  op_class;
wire [47:0] need;
wire        issue_ok;
integer errors;
reg         last_ok;

localparam [3:0] C_INT_ADD  = 4'd0,
                 C_INT_SHIFT= 4'd1,
                 C_AVG      = 4'd2,
                 C_FP_ADD   = 4'd3,
                 C_FP_MUL   = 4'd4,
                 C_FP_FMA   = 4'd5;

aq_rvv_res_table #(.STAGES(6), .RES(8)) dut (
    .rvv_clk(clk), .cpurst_b(cpurst_b), .flush(flush),
    .issue_valid(issue_valid), .block(block), .need(need), .issue_ok(issue_ok));

aq_rvv_res_profile #(.STAGES(6), .RES(8)) prof (
    .op_class(op_class), .need(need));

task try_issue;
    input [3:0] cls;
    begin
        @(negedge clk);
        op_class = cls;
        issue_valid = 1'b1;
        #1;
        last_ok = issue_ok;
        @(posedge clk);
        #1;
        issue_valid = 1'b0;
    end
endtask

task expect_issue;
    input [3:0] cls;
    input       exp;
    begin
        try_issue(cls);
        if (last_ok !== exp) begin
            $display("FAIL class=%0d issue_ok=%b exp=%b", cls, last_ok, exp);
            errors = errors + 1;
        end
    end
endtask

task reset_table;
    begin
        @(negedge clk);
        flush = 1'b1;
        @(posedge clk);
        #1;
        flush = 1'b0;
        @(negedge clk);
    end
endtask

initial begin
    clk = 0; cpurst_b = 0; flush = 0; issue_valid = 0; block = 0;
    op_class = 0; errors = 0;
    repeat (3) @(posedge clk);
    cpurst_b = 1;
    repeat (2) @(posedge clk);
    #1;

    // back-to-back integer ALU: no fixed-latency overlap
    reset_table();
    expect_issue(C_INT_ADD, 1'b1);
    expect_issue(C_INT_ADD, 1'b1);
    expect_issue(C_INT_SHIFT, 1'b1);

    // FADD reserves adder at stage 1; the next-cycle IADD needs it now
    reset_table();
    expect_issue(C_FP_ADD, 1'b1);
    expect_issue(C_INT_ADD, 1'b0);
    expect_issue(C_INT_ADD, 1'b1);

    // two FADDs can overlap because the shared shifter is used in different
    // cycles (align stage 0 vs normalize stage 2)
    reset_table();
    expect_issue(C_FP_ADD, 1'b1);
    expect_issue(C_FP_ADD, 1'b1);

    // FMA reserves LZC/normalize/round at the same future cycle as a
    // following FADD; the second instruction must wait
    reset_table();
    expect_issue(C_FP_FMA, 1'b1);
    expect_issue(C_FP_ADD, 1'b0);
    expect_issue(C_FP_ADD, 1'b1);

    // FP_MUL's future round stage does not collide with AVG's earlier
    // adder/round stage; both can issue in consecutive cycles.
    reset_table();
    expect_issue(C_FP_MUL, 1'b1);
    expect_issue(C_AVG, 1'b1);

    // DIV/SQRT hold block through their own ready; no fixed profile
    reset_table();
    @(negedge clk); block = 1'b1;
    expect_issue(C_INT_ADD, 1'b0);
    @(negedge clk); block = 1'b0;
    expect_issue(C_INT_ADD, 1'b1);

    // flush drops all reservations
    reset_table();
    expect_issue(C_FP_ADD, 1'b1);
    @(negedge clk); flush = 1'b1;
    @(posedge clk); #1; flush = 1'b0;
    @(negedge clk);
    expect_issue(C_INT_ADD, 1'b1);

    if (errors == 0) $display("PASS: aq_rvv_res_table (P2v-1)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

always #5 clk = ~clk;

endmodule
