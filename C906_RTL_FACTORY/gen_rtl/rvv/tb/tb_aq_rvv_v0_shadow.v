`timescale 1ns/1ps
module tb_aq_rvv_v0_shadow;
reg clk, we; reg [0:0] wr_beat, rd_beat; reg [63:0] wr_data; wire [63:0] rd_data;
aq_rvv_v0_shadow #(.NBEATS(2), .DW(64), .BEAT_W(1)) dut(
    .rvv_clk(clk), .we(we), .wr_beat(wr_beat), .wr_data(wr_data),
    .rd_beat(rd_beat), .rd_data(rd_data));
integer errors;
initial begin
    clk=0; we=0; wr_beat=0; rd_beat=0; wr_data=0; errors=0;
    @(negedge clk); we=1; wr_beat=1'b0; wr_data=64'h0123_4567_89AB_CDEF;
    @(posedge clk); #1; we=0; rd_beat=0; #1;
    if (rd_data !== 64'h0123_4567_89AB_CDEF) begin
        $display("FAIL v0 shadow beat0 got=%h", rd_data); errors=errors+1;
    end
    @(negedge clk); we=1; wr_beat=1'b1; wr_data=64'hFEDC_BA98_7654_3210;
    @(posedge clk); #1; we=0; rd_beat=1; #1;
    if (rd_data !== 64'hFEDC_BA98_7654_3210) begin
        $display("FAIL v0 shadow beat1 got=%h", rd_data); errors=errors+1;
    end
    rd_beat=0; #1;
    if (rd_data !== 64'h0123_4567_89AB_CDEF) begin
        $display("FAIL v0 shadow beat0 independence got=%h", rd_data); errors=errors+1;
    end
    // synchronous write: old data visible before the edge, new after
    @(negedge clk); we=1; wr_beat=0; wr_data=64'hA5A5_A5A5_5A5A_5A5A;
    #1; if (rd_data !== 64'h0123_4567_89AB_CDEF) begin
        $display("FAIL v0 shadow write-before-edge got=%h", rd_data); errors=errors+1;
    end
    @(posedge clk); #1; we=0;
    if (rd_data !== 64'hA5A5_A5A5_5A5A_5A5A) begin
        $display("FAIL v0 shadow write-after-edge got=%h", rd_data); errors=errors+1;
    end
    if (errors==0) $display("PASS: aq_rvv_v0_shadow (P2u-2)");
    else $display("FAIL: aq_rvv_v0_shadow %0d errors", errors);
    $finish;
end
always #5 clk=~clk;
endmodule
