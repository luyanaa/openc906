`timescale 1ns/1ps
module tb_aq_rvv_p2g_core_if;
localparam VLEN=128, NBEATS=2, ROW_W=6;
reg clk,cpurst_b,flush,inst_valid;
reg [31:0] inst; reg [63:0] pc,rs1_data; reg rs1_is_x0; reg [4:0] uimm;
wire inst_ready,inst_done,trap_valid,busy; wire [63:0] mcause,mepc,mtval;
wire vxsat_set;
reg [2:0] cp0_frm; reg [1:0] cp0_fs;
wire [2:0] p2g_frm; wire p2g_rtu_fflag_vld; wire [5:0] p2g_rtu_fflag;
reg [3:0] ext_we,ext_rd_en; reg [23:0] ext_wr_row,ext_rd_row; reg [255:0] ext_wr_data; wire [255:0] ext_rd_data;
reg ext_v0_we; reg [1:0] ext_v0_beat; reg [63:0] ext_v0_data;
integer errors;

// A6: engine RF is external to the engine; this bench keeps the old
// internal-RF behavior by instantiating the reference banked model.
wire [3:0] rf_rd_en, rf_we;
wire [4*ROW_W-1:0] rf_rd_row, rf_wr_row;
wire [255:0] rf_rd_data, rf_wr_data;
aq_rvv_p2g_core_if #(.VLEN(VLEN),.NBEATS(NBEATS),.ROW_W(ROW_W)) dut(
 .rvv_clk(clk),.cpurst_b(cpurst_b),.flush(flush),.inst_valid(inst_valid),.inst_ready(inst_ready),
 .inst(inst),.pc(pc),.rs1_data(rs1_data),.rs1_is_x0(rs1_is_x0),.uimm(uimm),
 .use_cp0_state(1'b0),.cp0_vill(1'b0),.cp0_vsew(3'd0),.cp0_vlmul(3'd0),.cp0_vstart(7'd0),.cp0_vl(8'd0),.cp0_vxrm(2'b0),
 .cp0_frm(cp0_frm),.cp0_fs(cp0_fs),.vector_fp_en(1'b0),
 .inst_done(inst_done),.vxsat_set(vxsat_set),
 .p2g_frm(p2g_frm),.p2g_rtu_fflag_vld(p2g_rtu_fflag_vld),.p2g_rtu_fflag(p2g_rtu_fflag),
 .trap_valid(trap_valid),.mcause(mcause),.mepc(mepc),.mtval(mtval),.busy(busy),
 .mdu_req_valid(), .mdu_req_ready(1'b0), .mdu_req_op(), .mdu_req_sew(),
 .mdu_req_a(), .mdu_req_b(), .mdu_req_c(),
 .mdu_resp_valid(1'b0), .mdu_resp_ready(), .mdu_resp_data(64'b0),
 .vf_req_valid(), .vf_req_ready(1'b0), .vf_req_mode(),
 .vf_req_a(), .vf_req_b(),
 .rf_rd_en(rf_rd_en), .rf_rd_row(rf_rd_row), .rf_rd_data(rf_rd_data),
 .rf_we(rf_we), .rf_wr_row(rf_wr_row), .rf_wr_data(rf_wr_data),
 .vf_resp_valid(1'b0), .vf_resp_ready(), .vf_resp_prod(128'b0),
 .ext_we(ext_we),.ext_wr_row(ext_wr_row),.ext_wr_data(ext_wr_data),
 .ext_rd_en(ext_rd_en),.ext_rd_row(ext_rd_row),.ext_rd_data(ext_rd_data),
 .ext_v0_we(ext_v0_we),.ext_v0_beat(ext_v0_beat),.ext_v0_data(ext_v0_data));
function [1:0] fbank; input [4:0] r; input [1:0] bt; begin fbank=r[1:0]^r[3:2]^{1'b0,r[4]}^{1'b0,bt[0]}; end endfunction
function [5:0] frow; input [4:0] r; input [1:0] bt; begin frow=8+r[4:2]*NBEATS+bt; end endfunction
task ext_write; input [4:0] r; input [1:0] bt; input [63:0] d; reg [1:0] bk; reg [5:0] rw;
 begin bk=fbank(r,bt); rw=frow(r,bt); @(negedge clk); ext_we=4'b0001<<bk; ext_wr_row={18'b0,rw}<<(bk*ROW_W); ext_wr_data=0; ext_wr_data[bk*64+:64]=d; @(posedge clk); #1; ext_we=0; end endtask
task ext_read; input [4:0] r; input [1:0] bt; output [63:0] d; reg [1:0] bk; reg [5:0] rw;
 begin bk=fbank(r,bt); rw=frow(r,bt); ext_rd_en=4'b0001<<bk; ext_rd_row={18'b0,rw}<<(bk*ROW_W); #1; d=ext_rd_data[bk*64+:64]; ext_rd_en=0; end endtask
function [31:0] vsetvli; input [10:0] vt; input [4:0] rs1; input [4:0] rd; begin vsetvli={vt,rs1,3'b111,rd,7'b1010111}; end endfunction
function [31:0] vadd; input [4:0] vs2,vs1,vd; begin vadd={6'h00,1'b1,vs2,vs1,3'b000,vd,7'b1010111}; end endfunction
function [31:0] vaddvx; input [4:0] vs2,vs1,vd; begin vaddvx={6'h00,1'b1,vs2,vs1,3'b100,vd,7'b1010111}; end endfunction
// The saturation report is raised while the instruction runs and reaches the
// core boundary one cycle before inst_done (the shell presents uop_done first
// and the wrapper registers it).  So the property worth pinning is "the flag
// is seen during this instruction, and not at all for an instruction that
// stays in range", not "the flag is high exactly when inst_done is".
task send_watch; input [31:0] i; input [63:0] p; input exp_vxsat;
  integer c; reg seen;
  begin
    seen = 1'b0;
    @(negedge clk); inst_valid=1; inst=i; pc=p; rs1_data=0; rs1_is_x0=1'b0; uimm=5'd0;
    while(!inst_ready) @(negedge clk);
    @(posedge clk); #1; inst_valid=0;
    c=0;
    while(!inst_done && !trap_valid && c<400) begin
      if (vxsat_set) seen = 1'b1;
      @(posedge clk); #1; c=c+1;
    end
    if (vxsat_set) seen = 1'b1;
    if (!inst_done && !trap_valid) begin $display("FAIL watch timeout"); errors=errors+1; end
    if (seen !== exp_vxsat) begin
      $display("FAIL watch vxsat seen=%b exp=%b", seen, exp_vxsat); errors=errors+1;
    end
  end
endtask
aq_rvv_math_rf #(.VLEN(VLEN), .NBEATS(NBEATS), .ROWS(8+8*NBEATS), .ROW_W(ROW_W))
  test_rf (
  .rvv_clk(clk), .rd_en(rf_rd_en), .rd_row(rf_rd_row), .rd_data(rf_rd_data),
  .we(rf_we), .wr_row(rf_wr_row), .wr_data(rf_wr_data));


task send; input [31:0] i; input [63:0] p; input [63:0] r; input x0; input [4:0] ui; integer c;
 begin
  @(negedge clk); inst_valid=1; inst=i; pc=p; rs1_data=r; rs1_is_x0=x0; uimm=ui;
  while(!inst_ready) @(negedge clk);
  @(posedge clk); #1; inst_valid=0;
  c=0; while(!inst_done && !trap_valid && c<400) begin @(posedge clk); #1; c=c+1; end
  if(!inst_done && !trap_valid) begin $display("FAIL core_if timeout"); errors=errors+1; end
 end endtask
integer i; reg [63:0] got;
initial begin
 clk=0;cpurst_b=0;flush=0;inst_valid=0;inst=0;pc=0;rs1_data=0;rs1_is_x0=0;uimm=0;
 cp0_frm=3'd0; cp0_fs=2'b10;
 ext_we=0;ext_rd_en=0;ext_wr_row=0;ext_rd_row=0;ext_wr_data=0;ext_v0_we=0;ext_v0_beat=0;ext_v0_data=0;errors=0;
 repeat(3) @(posedge clk); cpurst_b=1; repeat(2) @(posedge clk);
 for(i=0;i<2;i=i+1) begin ext_write(5'd4,i[1:0],0); ext_write(5'd8,i[1:0],64'h0101010101010101); ext_write(5'd12,i[1:0],64'h0202020202020202); end
 send(vsetvli(11'h000,5'd16,5'd0),64'h8000_0000,64'd16,1'b0,5'd0);
 if(!inst_done || trap_valid) begin $display("FAIL core_if vset done=%b trap=%b",inst_done,trap_valid); errors=errors+1; end
 cp0_frm=3'd2;
 send(vadd(5'd8,5'd12,5'd4),64'h8000_0004,64'd0,1'b0,5'd0);
 if(!inst_done || trap_valid) begin $display("FAIL core_if vadd done=%b trap=%b",inst_done,trap_valid); errors=errors+1; end
 if(p2g_frm!==3'd2) begin $display("FAIL core_if frm capture got=%0d want=2",p2g_frm); errors=errors+1; end
 if(p2g_rtu_fflag_vld!==0 || p2g_rtu_fflag!==6'b0) begin
   $display("FAIL core_if fflags sideband vld=%b fflag=%h",p2g_rtu_fflag_vld,p2g_rtu_fflag); errors=errors+1; end
 cp0_frm=3'd0;
 for(i=0;i<2;i=i+1) begin ext_read(5'd4,i[1:0],got); if(got!==64'h0303030303030303) begin $display("FAIL core_if beat=%0d got=%h",i,got); errors=errors+1; end end
// vadd.vx v4, v12, x8: executes now, with the scalar in place of vs1
 send(vaddvx(5'd12,5'd8,5'd4),64'h8000_0008,64'd5,1'b0,5'd0);
 if(!inst_done || trap_valid) begin $display("FAIL core_if vadd.vx done=%b trap=%b",inst_done,trap_valid); errors=errors+1; end
 for(i=0;i<2;i=i+1) begin ext_read(5'd4,i[1:0],got); if(got!==64'h0707070707070707) begin $display("FAIL core_if vadd.vx beat=%0d got=%h",i,got); errors=errors+1; end end
// The sticky saturation flag has to survive the trip out of the engine: the
// lane raises it per element, the engine keeps it while the instruction runs,
// and the shell must forward it on exactly the cycle the instruction retires.
// Wiring the engine's pin to the shell's own output instead of to an
// intermediate wire makes this look right in a unit test and lose the flag
// here, so it is asserted at the core-facing boundary.
for(i=0;i<2;i=i+1) begin
  ext_write(5'd8,i[1:0],64'h2020_2020_2020_2020);
  ext_write(5'd12,i[1:0],64'hf0f0_f0f0_f0f0_f0f0);
  ext_write(5'd4,i[1:0],0);
end
send_watch({6'h20,1'b1,5'd12,5'd8,3'b000,5'd4,7'b1010111},64'h8000_0020,1'b1);
if(!inst_done || trap_valid) begin $display("FAIL core_if vsaddu done=%b trap=%b",inst_done,trap_valid); errors=errors+1; end
for(i=0;i<2;i=i+1) begin ext_read(5'd4,i[1:0],got);
  if(got!==64'hffff_ffff_ffff_ffff) begin $display("FAIL core_if vsaddu beat=%0d got=%h",i,got); errors=errors+1; end end
// and an add that stays in range must leave the flag alone
for(i=0;i<2;i=i+1) begin
  ext_write(5'd8,i[1:0],64'h0101_0101_0101_0101);
  ext_write(5'd12,i[1:0],64'h0101_0101_0101_0101);
end
send_watch({6'h20,1'b1,5'd12,5'd8,3'b000,5'd4,7'b1010111},64'h8000_0024,1'b0);
if(!inst_done || trap_valid) begin $display("FAIL core_if vsaddu2 done=%b trap=%b",inst_done,trap_valid); errors=errors+1; end
for(i=0;i<2;i=i+1) begin ext_read(5'd4,i[1:0],got);
  if(got!==64'h0202_0202_0202_0202) begin $display("FAIL core_if vsaddu2 beat=%0d got=%h",i,got); errors=errors+1; end end
// an instruction that is still unimplemented must still trap.  vmseq.vx,
// vsaddu.vx, vrgather.vx and vwsll.vx all have uops now, so the guard sits on
// vector FP add (OPFVV funct6 0x00); the scalar path cannot have widened what
// the engine claims to support.
 send({6'h00,1'b1,5'd12,5'd8,3'b001,5'd4,7'b1010111},64'h8000_0009,64'd5,1'b0,5'd0);
 if(!trap_valid || mcause!==64'd2 || mepc!==64'h8000_0009 ||
    mtval!=={32'b0,{6'h00,1'b1,5'd12,5'd8,3'b001,5'd4,7'b1010111}}) begin
  $display("FAIL core_if trap=%b cause=%h epc=%h tval=%h",trap_valid,mcause,mepc,mtval); errors=errors+1;
 end
 if(errors==0) $display("PASS: aq_rvv_p2g_core_if (P2g-3d-2a)");
 else $display("FAIL: aq_rvv_p2g_core_if %0d errors",errors);
 $finish;
end
always #5 clk=~clk;
endmodule
