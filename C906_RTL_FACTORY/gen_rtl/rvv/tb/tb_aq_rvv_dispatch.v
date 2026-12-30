`timescale 1ns/1ps
module tb_aq_rvv_dispatch;
localparam VLEN=128, NBEATS=2, ROW_W=6;
reg clk, cpurst_b, flush, uop_valid;
reg [7:0] uop_op; reg [2:0] uop_sew; reg [7:0] uop_vl; reg [6:0] uop_vstart; reg [2:0] uop_vlmul; reg uop_vm;
reg [2:0] frm; wire [2:0] eng_frm;
reg [4:0] uop_vd,uop_vs2,uop_vs1; reg [63:0] uop_pc; reg [31:0] uop_inst;
reg [2:0] uop_vd_eew,uop_vd_emul,uop_vs2_eew,uop_vs2_emul,uop_vs1_eew,uop_vs1_emul;
wire uop_ready,uop_done,uop_exc,busy; wire [1:0] uop_exc_code; wire [3:0] exc_cause; wire [63:0] exc_tval,exc_pc;
reg [3:0] ext_we,ext_rd_en; reg [23:0] ext_wr_row,ext_rd_row; reg [255:0] ext_wr_data; wire [255:0] ext_rd_data;
reg ext_v0_we; reg [1:0] ext_v0_beat; reg [63:0] ext_v0_data;
integer errors;
reg first_done_seen;


// A6: engine RF is external to the engine; this bench keeps the old
// internal-RF behavior by instantiating the reference banked model.
wire [3:0] rf_rd_en, rf_we;
wire [4*ROW_W-1:0] rf_rd_row, rf_wr_row;
wire [255:0] rf_rd_data, rf_wr_data;
aq_rvv_dispatch #(.VLEN(VLEN),.NBEATS(NBEATS),.ROW_W(ROW_W)) dut(
    .rvv_clk(clk), .cpurst_b(cpurst_b), .flush(flush),
    .uop_valid(uop_valid), .uop_ready(uop_ready), .uop_op(uop_op), .uop_sew(uop_sew),
    .uop_vl(uop_vl), .uop_vstart(uop_vstart), .uop_vlmul(uop_vlmul), .uop_vm(uop_vm),
    .uop_vd(uop_vd), .uop_vs2(uop_vs2), .uop_vs1(uop_vs1), .uop_pc(uop_pc), .uop_inst(uop_inst),
    .uop_vd_eew(uop_vd_eew), .uop_vd_emul(uop_vd_emul),
    .uop_vs2_eew(uop_vs2_eew), .uop_vs2_emul(uop_vs2_emul),
    .uop_vs1_eew(uop_vs1_eew), .uop_vs1_emul(uop_vs1_emul),
    .vxrm(2'b0), .frm(frm), .eng_frm(eng_frm),
    .uop_scalar_en(1'b0), .uop_scalar(64'b0),
    .mdu_req_valid(), .mdu_req_ready(1'b0), .mdu_req_op(), .mdu_req_sew(),
    .mdu_req_a(), .mdu_req_b(), .mdu_req_c(),
    .mdu_resp_valid(1'b0), .mdu_resp_ready(), .mdu_resp_data(64'b0),
 .vf_req_valid(), .vf_req_ready(1'b0), .vf_req_mode(),
 .vf_req_a(), .vf_req_b(),
 .rf_rd_en(rf_rd_en), .rf_rd_row(rf_rd_row), .rf_rd_data(rf_rd_data),
 .rf_we(rf_we), .rf_wr_row(rf_wr_row), .rf_wr_data(rf_wr_data),
 .vf_resp_valid(1'b0), .vf_resp_ready(), .vf_resp_prod(128'b0),
    .uop_done(uop_done), .uop_exc(uop_exc), .uop_exc_code(uop_exc_code),
    .exc_cause(exc_cause), .exc_tval(exc_tval), .exc_pc(exc_pc), .busy(busy),
    .ext_we(ext_we), .ext_wr_row(ext_wr_row), .ext_wr_data(ext_wr_data),
    .ext_rd_en(ext_rd_en), .ext_rd_row(ext_rd_row), .ext_rd_data(ext_rd_data),
    .ext_v0_we(ext_v0_we), .ext_v0_beat(ext_v0_beat), .ext_v0_data(ext_v0_data));
aq_rvv_math_rf #(.VLEN(VLEN), .NBEATS(NBEATS), .ROWS(8+8*NBEATS), .ROW_W(ROW_W))
  test_rf (
  .rvv_clk(clk), .rd_en(rf_rd_en), .rd_row(rf_rd_row), .rd_data(rf_rd_data),
  .we(rf_we), .wr_row(rf_wr_row), .wr_data(rf_wr_data));


function [1:0] fbank; input [4:0] r; input [1:0] bt;
  begin fbank=r[1:0]^r[3:2]^{1'b0,r[4]}^{1'b0,bt[0]}; end
endfunction
function [5:0] frow; input [4:0] r; input [1:0] bt;
  begin frow=8+r[4:2]*NBEATS+bt; end
endfunction
task ext_write; input [4:0] r; input [1:0] bt; input [63:0] d;
  reg [1:0] bk; reg [5:0] rw;
  begin
    bk=fbank(r,bt); rw=frow(r,bt);
    @(negedge clk); ext_we=4'b0001<<bk; ext_wr_row={18'b0,rw}<<(bk*ROW_W);
    ext_wr_data=0; ext_wr_data[bk*64+:64]=d; @(posedge clk); #1; ext_we=0;
  end
endtask
task ext_read; input [4:0] r; input [1:0] bt; output [63:0] d;
  reg [1:0] bk; reg [5:0] rw;
  begin
    bk=fbank(r,bt); rw=frow(r,bt);
    ext_rd_en=4'b0001<<bk; ext_rd_row={18'b0,rw}<<(bk*ROW_W);
    #1; d=ext_rd_data[bk*64+:64]; ext_rd_en=0;
  end
endtask
task send_uop; input [4:0] o; input [2:0] s; input [7:0] l; input [6:0] vs;
  input [2:0] lm; input m; input [4:0] d,s2,s1; input [63:0] pc; input [31:0] inst;
  integer cyc;
  begin
    @(negedge clk);
    uop_valid=1; uop_op=o; uop_sew=s; uop_vl=l; uop_vstart=vs; uop_vlmul=lm;
    uop_vm=m; uop_vd=d; uop_vs2=s2; uop_vs1=s1; uop_pc=pc; uop_inst=inst;
    while (!uop_ready) @(negedge clk);
    @(posedge clk); #1; uop_valid=0;
    cyc=0;
    while (!uop_done && !uop_exc && cyc<400) begin @(posedge clk); #1; cyc=cyc+1; end
    if (!uop_done && !uop_exc) begin $display("FAIL dispatch timeout"); errors=errors+1; end
  end
endtask

integer i; reg [63:0] got;
initial begin
  clk=0; cpurst_b=0; flush=0; uop_valid=0; uop_op=0; uop_sew=0; uop_vl=0; uop_vstart=0;
  uop_vlmul=0; uop_vm=1; uop_vd=0; uop_vs2=0; uop_vs1=0; uop_pc=0; uop_inst=0;
  uop_vd_eew=0; uop_vd_emul=0; uop_vs2_eew=0; uop_vs2_emul=0;
  uop_vs1_eew=0; uop_vs1_emul=0; frm=0;
  ext_we=0; ext_rd_en=0; ext_wr_row=0; ext_rd_row=0; ext_wr_data=0;
  ext_v0_we=0; ext_v0_beat=0; ext_v0_data=0; errors=0; first_done_seen=0;
  repeat(3) @(posedge clk); cpurst_b=1; repeat(2) @(posedge clk);

  // preload vd4=0, vs2=8=01.., vs1=12=02..
  for (i=0;i<2;i=i+1) begin ext_write(5'd4,i[1:0],64'h0); ext_write(5'd8,i[1:0],64'h0101010101010101);
    ext_write(5'd12,i[1:0],64'h0202020202020202); end

  // launch first uop without waiting for completion
  first_done_seen=0;
  @(negedge clk);
  uop_valid=1; uop_op=5'd0; uop_sew=3'd0; uop_vl=8'd16; uop_vstart=0; uop_vlmul=0; uop_vm=1;
  uop_vd=5'd4; uop_vs2=5'd8; uop_vs1=5'd12; uop_pc=64'h8000_0000; uop_inst=32'h0000_0000;
  while (!uop_ready) @(negedge clk);
  @(posedge clk); #1; uop_valid=0;
  @(posedge clk); #1;
  if (uop_ready) begin $display("FAIL dispatch busy ready"); errors=errors+1; end
  // second uop while the first is executing must be backpressured
  @(negedge clk);
  uop_valid=1; uop_op=5'd0; uop_sew=0; uop_vl=8'd16; uop_vstart=0; uop_vlmul=0; uop_vm=1;
  uop_vd=5'd4; uop_vs2=5'd8; uop_vs1=5'd12; uop_pc=64'h8000_0004; uop_inst=32'h0000_0000;
  #1; if (uop_ready) begin $display("FAIL dispatch backpressure"); errors=errors+1; end
  uop_valid=0;
  while (busy) @(posedge clk); #1;
  if (!first_done_seen) begin $display("FAIL dispatch first done not seen"); errors=errors+1; end
  for (i=0;i<2;i=i+1) begin ext_read(5'd4,i[1:0],got);
    if (got !== 64'h0303030303030303) begin $display("FAIL dispatch add beat=%0d got=%h",i,got); errors=errors+1; end
  end
  // a second accepted uop after the first completes
  send_uop(5'd0,3'd0,8'd16,7'd0,3'd0,1'b1,5'd4,5'd8,5'd12,64'h8000_0008,32'h0000_0000);
  if (!uop_done || uop_exc) begin $display("FAIL dispatch second done"); errors=errors+1; end

  // unsupported op reports exception
  send_uop(5'd20,3'd0,8'd16,7'd0,3'd0,1'b1,5'd4,5'd8,5'd12,64'h8000_1000,32'hDEAD_BEEF);
  if (!uop_exc || uop_exc_code !== 2'd1 || exc_cause !== 4'd2 ||
      exc_tval !== 64'h0000_0000_DEAD_BEEF || exc_pc !== 64'h8000_1000) begin
    $display("FAIL dispatch exc=%b code=%0d cause=%0d tval=%h pc=%h",uop_exc,uop_exc_code,exc_cause,exc_tval,exc_pc); errors=errors+1;
  end
  if (!uop_ready) begin $display("FAIL dispatch ready after exc"); errors=errors+1; end

  // A1 metadata: per-operand eew/emul is latched with the accepted uop,
  // reaches the engine instance, and a flush cancels the uop.
  @(negedge clk);
  uop_valid=1; uop_op=5'd0; uop_sew=3'd1; uop_vl=8'd8; uop_vstart=0; uop_vlmul=0; uop_vm=1;
  uop_vd=5'd4; uop_vs2=5'd8; uop_vs1=5'd12; uop_pc=64'h8000_2000; uop_inst=32'h0;
  uop_vd_eew=3'd1; uop_vd_emul=3'd2;
  uop_vs2_eew=3'd0; uop_vs2_emul=3'd7;
  uop_vs1_eew=3'd2; uop_vs1_emul=3'd3;
  frm=3'd5;
  while (!uop_ready) @(negedge clk);
  @(posedge clk); #1; uop_valid=0;
  if (dut.vd_eew_r !== 3'd1 || dut.vd_emul_r !== 3'd2 ||
      dut.vs2_eew_r !== 3'd0 || dut.vs2_emul_r !== 3'd7 ||
      dut.vs1_eew_r !== 3'd2 || dut.vs1_emul_r !== 3'd3) begin
    $display("FAIL dispatch metadata latch vd=%0d/%0d vs2=%0d/%0d vs1=%0d/%0d",
             dut.vd_eew_r, dut.vd_emul_r, dut.vs2_eew_r, dut.vs2_emul_r,
             dut.vs1_eew_r, dut.vs1_emul_r);
    errors=errors+1;
  end
  if (dut.frm_r !== 3'd5 || eng_frm !== 3'd5) begin
    $display("FAIL dispatch frm capture frm_r=%0d eng_frm=%0d (expected 5)",
             dut.frm_r, eng_frm);
    errors=errors+1;
  end
  if (dut.eng.vd_eew !== 3'd1 || dut.eng.vd_emul !== 3'd2 ||
      dut.eng.vs2_eew !== 3'd0 || dut.eng.vs2_emul !== 3'd7 ||
      dut.eng.vs1_eew !== 3'd2 || dut.eng.vs1_emul !== 3'd3) begin
    $display("FAIL dispatch metadata not wired to engine");
    errors=errors+1;
  end
  flush=1;
  @(posedge clk); #1; flush=0;
  @(posedge clk); #1;
  if (!uop_ready || busy) begin
    $display("FAIL dispatch flush metadata uop ready=%b busy=%b", uop_ready, busy);
    errors=errors+1;
  end
  uop_vd_eew=0; uop_vd_emul=0;
  uop_vs2_eew=0; uop_vs2_emul=0;
  uop_vs1_eew=0; uop_vs1_emul=0; frm=0;

  if (errors==0) $display("PASS: aq_rvv_dispatch (P2g-3a)");
  else $display("FAIL: aq_rvv_dispatch %0d errors", errors);
  $finish;
end
always @(posedge clk) if (uop_done) first_done_seen <= 1'b1;
always #5 clk=~clk;
endmodule
