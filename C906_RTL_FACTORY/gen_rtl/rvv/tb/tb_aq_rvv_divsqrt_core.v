`timescale 1ns/1ps
module tb_aq_rvv_divsqrt_core;
reg clk, rst_b, flush, start32, start64, start128;
reg mode32, mode64, mode128;
reg [31:0] a32,b32;
reg [63:0] a64,b64;
reg [127:0] a128,b128;
wire [31:0] q32,r32;
wire [63:0] q64,r64;
wire [127:0] q128,r128;
wire v32,busy32,v64,busy64,v128,busy128;
integer errors, n, cyc;
reg [127:0] exp_q, exp_r;
reg [63:0] root;
reg [127:0] sq;
reg [127:0] qtmp, rtmp;

aq_rvv_divsqrt_core #(.W(32), .CW(6)) u32(
    .rvv_clk(clk), .cpurst_b(rst_b), .flush(flush), .start(start32), .mode(mode32),
    .dividend(a32), .divisor(b32), .quotient(q32), .remainder(r32),
    .valid(v32), .busy(busy32), .start_ready());
aq_rvv_divsqrt_core #(.W(64), .CW(6)) u64(
    .rvv_clk(clk), .cpurst_b(rst_b), .flush(flush), .start(start64), .mode(mode64),
    .dividend(a64), .divisor(b64), .quotient(q64), .remainder(r64),
    .valid(v64), .busy(busy64), .start_ready());
aq_rvv_divsqrt_core #(.W(128), .CW(6)) u128(
    .rvv_clk(clk), .cpurst_b(rst_b), .flush(flush), .start(start128), .mode(mode128),
    .dividend(a128), .divisor(b128), .quotient(q128), .remainder(r128),
    .valid(v128), .busy(busy128), .start_ready());

function [63:0] isqrt;
    input [127:0] x;
    reg [129:0] rem;
    reg [63:0]  root;
    reg [127:0] work;
    reg [1:0]   bits;
    reg [65:0]  trial;
    integer i;
    begin
        rem = 0; root = 0; work = x;
        for (i = 0; i < 64; i = i + 1) begin
            bits = work[127:126];
            work = work << 2;
            rem = (rem << 2) | bits;
            trial = (root << 2) | 1;
            if (rem >= trial) begin
                rem = rem - trial;
                root = (root << 1) | 1;
            end
            else root = root << 1;
        end
        isqrt = root;
    end
endfunction

task run_div32;
    input [31:0] av, bv;
    input [31:0] eq, er;
    begin
        @(negedge clk); mode32=1'b0; a32=av; b32=bv; start32=1'b1;
        @(posedge clk); #1; start32=1'b0;
        cyc=0; while(!v32 && cyc<40) begin @(posedge clk); #1; cyc=cyc+1; end
        if (!v32 || q32!==eq || r32!==er) begin
            $display("FAIL div32 a=%h b=%h q=%h/%h r=%h/%h cyc=%0d",av,bv,q32,eq,r32,er,cyc);
            errors=errors+1;
        end
        @(posedge clk); #1;
    end
endtask
task run_sqrt32;
    input [31:0] av;
    begin
        @(negedge clk); mode32=1'b1; a32=av; b32=0; start32=1'b1;
        @(posedge clk); #1; start32=1'b0;
        cyc=0; while(!v32 && cyc<40) begin @(posedge clk); #1; cyc=cyc+1; end
        root = isqrt({96'b0, av});
        if (!v32 || q32[15:0]!==root[15:0] || r32!==(av - root[15:0]*root[15:0])) begin
            $display("FAIL sqrt32 a=%h q=%h/%h r=%h/%h cyc=%0d",av,q32,root,r32,av-root*root,cyc);
            errors=errors+1;
        end
        @(posedge clk); #1;
    end
endtask
task run_div64;
    input [63:0] av, bv;
    begin
        @(negedge clk); mode64=1'b0; a64=av; b64=bv; start64=1'b1;
        @(posedge clk); #1; start64=1'b0;
        cyc=0; while(!v64 && cyc<80) begin @(posedge clk); #1; cyc=cyc+1; end
        if (!v64 || q64!==(av/bv) || r64!==(av%bv)) begin
            $display("FAIL div64 a=%h b=%h q=%h/%h r=%h/%h cyc=%0d",av,bv,q64,av/bv,r64,av%bv,cyc);
            errors=errors+1;
        end
        @(posedge clk); #1;
    end
endtask
task run_sqrt64;
    input [63:0] av;
    begin
        @(negedge clk); mode64=1'b1; a64=av; b64=0; start64=1'b1;
        @(posedge clk); #1; start64=1'b0;
        cyc=0; while(!v64 && cyc<80) begin @(posedge clk); #1; cyc=cyc+1; end
        root = isqrt({64'b0, av});
        if (!v64 || q64[31:0]!==root[31:0] || r64!==(av - root[31:0]*root[31:0])) begin
            $display("FAIL sqrt64 a=%h q=%h/%h r=%h/%h cyc=%0d",av,q64,root,r64,av-root[31:0]*root[31:0],cyc);
            errors=errors+1;
        end
        @(posedge clk); #1;
    end
endtask
task run_div128;
    input [127:0] av, bv;
    begin
        @(negedge clk); mode128=1'b0; a128=av; b128=bv; start128=1'b1;
        @(posedge clk); #1; start128=1'b0;
        cyc=0; while(!v128 && cyc<140) begin @(posedge clk); #1; cyc=cyc+1; end
        if (!v128 || q128!==(av/bv) || r128!==(av%bv)) begin
            $display("FAIL div128 a=%h b=%h q=%h/%h r=%h/%h cyc=%0d",av,bv,q128,av/bv,r128,av%bv,cyc);
            errors=errors+1;
        end
        @(posedge clk); #1;
    end
endtask
task run_sqrt128;
    input [127:0] av;
    begin
        @(negedge clk); mode128=1'b1; a128=av; b128=0; start128=1'b1;
        @(posedge clk); #1; start128=1'b0;
        cyc=0; while(!v128 && cyc<140) begin @(posedge clk); #1; cyc=cyc+1; end
        root = isqrt(av);
        sq = {64'b0, root} * {64'b0, root};
        if (!v128 || q128[63:0]!==root || r128!==(av - sq)) begin
            $display("FAIL sqrt128 a=%h q=%h/%h r=%h/%h cyc=%0d",av,q128,root,r128,av-sq,cyc);
            errors=errors+1;
        end
        @(posedge clk); #1;
    end
endtask

initial begin
    clk=0; rst_b=0; flush=0; start32=0;start64=0;start128=0;
    mode32=0;mode64=0;mode128=0; a32=0;b32=0;a64=0;b64=0;a128=0;b128=0; errors=0;
    repeat(3) @(posedge clk); rst_b=1; repeat(2) @(posedge clk); #1;
    run_div32(32'd100, 32'd7, 32'd14, 32'd2);
    run_div32(32'hFFFFFFFF, 32'h12345, 32'hFFFFFFFF/32'h12345, 32'hFFFFFFFF%32'h12345);
    run_sqrt32(32'd0); run_sqrt32(32'd1); run_sqrt32(32'd2); run_sqrt32(32'hFFFFFFFF);
    run_div64(64'd1000000007, 64'd99991);
    run_div64(64'hFFFFFFFFFFFFFFFF, 64'h123456789);
    run_sqrt64(64'd0); run_sqrt64(64'd1); run_sqrt64(64'hFFFFFFFFFFFFFFFF);
    run_div128(128'd100000000000000000000, 128'd123456789);
    run_div128({128{1'b1}}, 128'h123456789ABCDEF);
    run_sqrt128(128'd0); run_sqrt128(128'd1);
    run_sqrt128({128{1'b1}});
    // random with expected computed inside the loop
    for (n=0;n<20;n=n+1) begin
        a32=$random; b32=($random|32'h1);
        run_div32(a32,b32,a32/b32,a32%b32);
        a64={$random,$random}; b64={$random,$random}|64'h1;
        run_div64(a64,b64);
        a128={$random,$random,$random,$random}; b128={$random,$random,$random,$random}|128'h1;
        run_div128(a128,b128);
        a32={$random}; run_sqrt32(a32);
        a64={$random,$random}; run_sqrt64(a64);
        a128={$random,$random,$random,$random}; run_sqrt128(a128);
    end
    if(errors==0)$display("PASS: aq_rvv_divsqrt_core (P2v-4)"); else $display("FAIL %0d",errors);
    $finish;
end
always #5 clk=~clk;
endmodule
