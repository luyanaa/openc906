`timescale 1ns/1ps
module tb_aq_rvv_mem_unit;
reg clk=0, rst_b=0, issue=0, flush=0;
reg [31:0] inst=0;
reg [63:0] base=0;
reg [7:0] vl=0;
reg [6:0] vstart=0;
reg [2:0] sew=2, vlmul=0;
wire busy, done, trap;
wire [3:0] rf_we, rf_rd_en;
wire [23:0] rf_wr_row, rf_rd_row;
wire [255:0] rf_wr_data, rf_rd_data;
wire rf_v0_we;
wire [1:0] rf_v0_beat;
wire [63:0] rf_v0_data, shadow_data;
reg shadow_beat=0, init_beat=0;
reg [63:0] init_value=0;
wire mem_req, mem_we;
wire [39:0] mem_addr;
wire [63:0] mem_wdata;
wire [7:0] mem_wstrb;
wire mem_ready, mem_rvalid;
wire [63:0] mem_rdata;
reg [63:0] mem [0:127], expected_mem [0:127];
reg direct_response=0, pending=0;
reg [63:0] pending_data=0;
integer delay_count=0, cycles=0, transfers=0;
reg [3:0] init_we=0, inspect_en=0;
reg [23:0] init_row=0, inspect_row=0;
reg [255:0] init_data=0;
wire [255:0] bank_data;
integer j,l,s,off,st,direct,n,rg;
reg [63:0] old0,old1,expected0,expected1,got;

aq_rvv_mem_unit dut(
 .rvv_clk(clk), .cpurst_b(rst_b), .flush(flush), .issue(issue),
 .inst(inst), .base(base), .vl(vl), .vstart(vstart), .sew(sew), .vlmul(vlmul),
 .busy(busy), .done(done), .trap(trap),
 .rf_we(rf_we), .rf_wr_row(rf_wr_row), .rf_wr_data(rf_wr_data),
 .rf_rd_en(rf_rd_en), .rf_rd_row(rf_rd_row), .rf_rd_data(rf_rd_data),
 .rf_v0_we(rf_v0_we), .rf_v0_beat(rf_v0_beat), .rf_v0_data(rf_v0_data),
 .mem_req(mem_req), .mem_we(mem_we), .mem_addr(mem_addr),
 .mem_wdata(mem_wdata), .mem_wstrb(mem_wstrb),
 .mem_ready(mem_ready), .mem_rdata(mem_rdata), .mem_rvalid(mem_rvalid));
aq_rvv_math_rf #(.VLEN(128),.NBEATS(2),.ROWS(24),.ROW_W(6)) rf(
 .rvv_clk(clk), .we(init_we|rf_we), .wr_row(init_we?init_row:rf_wr_row),
 .wr_data(init_we?init_data:rf_wr_data), .rd_en(inspect_en|rf_rd_en),
 .rd_row(inspect_en?inspect_row:rf_rd_row), .rd_data(bank_data));
assign rf_rd_data=bank_data;
aq_rvv_v0_shadow shadow(
 .rvv_clk(clk), .we(rf_v0_we || (rg==0 && |init_we)),
 .wr_beat(rf_v0_we?rf_v0_beat[0]:init_beat),
 .wr_data(rf_v0_we?rf_v0_data:init_value),
 .rd_beat(shadow_beat), .rd_data(shadow_data));
assign mem_ready=mem_req && (cycles%3==0);
assign mem_rvalid=direct_response ? (mem_req && mem_ready && !mem_we)
                                 : (pending && delay_count==0);
assign mem_rdata=direct_response ? mem[mem_addr[9:3]] : pending_data;
always #5 clk=~clk;
always @(posedge clk) begin
 if(!rst_b) begin cycles<=0; pending<=0; delay_count<=0; transfers<=0; end
 else begin
  cycles<=cycles+1;
  if(pending && delay_count>0) delay_count<=delay_count-1;
  if(pending && mem_rvalid) pending<=0;
  if(mem_req && mem_ready) begin
   transfers<=transfers+1;
   if(mem_we) begin
    for(integer k=0;k<8;k=k+1)
     if(mem_wstrb[k]) mem[mem_addr[9:3]][8*k+:8]<=mem_wdata[8*k+:8];
   end else if(!direct_response) begin
    if(pending) $fatal(1,"duplicate read before response");
    pending<=1; delay_count<=2; pending_data<=mem[mem_addr[9:3]];
   end
  end
 end
end
function integer bank;
 input integer regid,beat;
 begin bank=(regid&3)^((regid>>2)&3)^((regid>>4)&1)^beat; end
endfunction
task put_rf;
 input integer beat;
 input [63:0] value;
 integer k;
 begin
  k=bank(rg,beat);
  @(negedge clk); init_we=1<<k; init_row=(8+beat)<<(6*k);
  init_beat=beat; init_value=value;
  init_data=0; init_data[64*k+:64]=value;
  @(negedge clk); init_we=0;
 end
endtask
task get_rf;
 input integer beat;
 output [63:0] value;
 integer k;
 begin
  k=bank(rg,beat); inspect_en=1<<k; inspect_row=(8+beat)<<(6*k);
  #1; value=bank_data[64*k+:64]; inspect_en=0;
 end
endtask
task run;
 input integer store_op,length,start,offset,immediate;
 integer t,e,index,first;
 reg [31:0] value;
 begin
  direct_response=immediate;
  old0=64'hb2b2b2b2a1a1a1a1; old1=64'hd4d4d4d4c3c3c3c3;
  put_rf(0,old0); put_rf(1,old1);
  for(t=0;t<128;t=t+1) begin
   mem[t]={32'h10000000+t,32'h20000000+t}; expected_mem[t]=mem[t];
  end
  expected0=old0; expected1=old1;
  for(e=start;e<length;e=e+1) begin
   index=(64+offset+4*e)/8;
   if(store_op) begin
    case(e)
    0:value=old0[31:0]; 1:value=old0[63:32]; 2:value=old1[31:0]; default:value=old1[63:32];
    endcase
    if((offset+4*e)%8) expected_mem[index][63:32]=value;
    else expected_mem[index][31:0]=value;
   end else begin
    value=((offset+4*e)%8)?mem[index][63:32]:mem[index][31:0];
    case(e)
    0:expected0[31:0]=value; 1:expected0[63:32]=value;
    2:expected1[31:0]=value; 3:expected1[63:32]=value;
    endcase
   end
  end
  first=transfers;
  @(negedge clk); base=64+offset; vl=length; vstart=start;
  inst=store_op?32'h0205e1a7:32'h02056187; issue=1;
  inst[11:7]=rg;
  @(negedge clk); issue=0;
  t=0; while(!done && !trap && t<120) begin @(negedge clk); t=t+1; end
  if(!done || trap) $fatal(1,"memory completion store=%0d vl=%0d start=%0d",store_op,length,start);
  if(transfers-first != (start<length?length-start:0))
   $fatal(1,"memory repeated or skipped transfer");
  get_rf(0,got); if(got!==expected0) $fatal(1,"RF beat0 vl=%0d start=%0d offset=%0d got=%h expected=%h",length,start,offset,got,expected0);
  get_rf(1,got); if(got!==expected1) $fatal(1,"RF beat1 vl=%0d start=%0d offset=%0d got=%h expected=%h",length,start,offset,got,expected1);
  if(rg==0) begin
   shadow_beat=0; #1; if(shadow_data!==expected0) $fatal(1,"loaded mask beat0 stale");
   shadow_beat=1; #1; if(shadow_data!==expected1) $fatal(1,"loaded mask beat1 stale");
  end
  for(t=0;t<128;t=t+1) if(mem[t]!==expected_mem[t]) $fatal(1,"memory tail/clobber index=%0d",t);
 end
endtask
initial begin
 repeat(3) @(negedge clk); rst_b=1;
 for(rg=0;rg<=3;rg=rg+3)
 for(direct=0;direct<2;direct=direct+1)
  for(st=0;st<2;st=st+1) for(off=0;off<=4;off=off+4)
   for(l=0;l<=4;l=l+1) for(s=0;s<=5;s=s+1) run(st,l,s,off,direct);
 // Unsupported mask/mop/segment modes must trap without touching memory.
 for(j=0;j<4;j=j+1) begin
  @(negedge clk); inst=32'h02056187; vl=4; vstart=0; base=64;
  case(j)
  0:inst[25]=0; 1:inst[27:26]=1; 2:inst[31:29]=1; 3:inst[24:20]=1;
  endcase
  n=transfers; issue=1;
  @(negedge clk); issue=0;
  if(!trap || busy || mem_req || transfers!=n) $fatal(1,"unsupported memory form accepted");
 end
 $display("PASS: aq_rvv_mem_unit e32 delayed/zero-latency response, VL/VSTART/tails");
 $finish;
end
endmodule
