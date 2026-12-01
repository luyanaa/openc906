/*Copyright 2020-2021 T-Head Semiconductor Co., Ltd.

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/
`define NOISA










`timescale 1ns/100ps
`define CLK_PERIOD          10
`define TCLK_PERIOD         40
`define MAX_RUN_TIME        700000000

`define SOC_TOP             tb.x_soc
`define RTL_MEM             tb.x_soc.x_axi_slave128.x_f_spsram_524288x128_L
`define RTL_MEM2            tb.x_soc.x_axi_slave128.x_f_spsram_524288x128_H



`define CPU_TOP             tb.x_soc.x_cpu_sub_system_axi.x_c906_wrapper.x_cpu_top
`define RVV_MEM             tb.x_soc.x_cpu_sub_system_axi.x_c906_wrapper.x_rvv_mem
`define tb_retire0          `CPU_TOP.core0_pad_retire
`define retire0_pc          `CPU_TOP.core0_pad_retire_pc[39:0]
`define CPU_CLK             `CPU_TOP.pll_core_cpuclk
`define CPU_RST             `CPU_TOP.pad_cpu_rst_b



module tb();
reg clk;
reg jclk;
reg rst_b;
reg jrst_b;
reg jtap_en;
wire jtg_tms;
wire jtg_tdi;
wire jtg_tdo;
wire  pad_yy_gate_clk_en_b;

static integer FILE;

wire uart0_sin;
wire [7:0]b_pad_gpio_porta;

assign pad_yy_gate_clk_en_b = 1'b1;


initial begin $display("TB_START"); $fflush(); end

initial
begin
  clk =0;
  forever begin
    #(`CLK_PERIOD/2) clk = ~clk;
  end
end

initial 
begin 
  jclk = 0;
  forever begin
    #(`TCLK_PERIOD/2) jclk = ~jclk;
  end
end


initial
begin
  rst_b = 1;
  #100;
  rst_b = 0;
  #100;
  rst_b = 1;
end

initial
begin
  jrst_b = 1;
  #400;
  jrst_b = 0;
  #400;
  jrst_b = 1;
end

integer i;
  bit [31:0] mem_inst_temp [65536];
  bit [31:0] mem_data_temp [65536];
  integer j;
  initial
  begin
    $display("\t********* Init Program *********");
    $display("\t********* Wipe memory to 0 *********");
    for(i=0; i < 32'h100; i=i+1)
    begin
      `RTL_MEM.ram0.mem[i][7:0] = 8'h0;
      `RTL_MEM.ram1.mem[i][7:0] = 8'h0;
      `RTL_MEM.ram2.mem[i][7:0] = 8'h0;
      `RTL_MEM.ram3.mem[i][7:0] = 8'h0;
      `RTL_MEM.ram4.mem[i][7:0] = 8'h0;
      `RTL_MEM.ram5.mem[i][7:0] = 8'h0;
      `RTL_MEM.ram6.mem[i][7:0] = 8'h0;
      `RTL_MEM.ram7.mem[i][7:0] = 8'h0;
      `RTL_MEM.ram8.mem[i][7:0] = 8'h0;
      `RTL_MEM.ram9.mem[i][7:0] = 8'h0;
      `RTL_MEM.ram10.mem[i][7:0] = 8'h0;
      `RTL_MEM.ram11.mem[i][7:0] = 8'h0;
      `RTL_MEM.ram12.mem[i][7:0] = 8'h0;
      `RTL_MEM.ram13.mem[i][7:0] = 8'h0;
      `RTL_MEM.ram14.mem[i][7:0] = 8'h0;
      `RTL_MEM.ram15.mem[i][7:0] = 8'h0;
    end
  
    $display("\t********* Read program *********");
    $readmemh("inst.pat", mem_inst_temp);
    $readmemh("data.pat", mem_data_temp);
  
    $display("\t********* Load program to memory *********");
    i=0;
    for(j=0;i<32'h100;i=j/4)
    begin
      `RTL_MEM.ram0.mem[i][7:0] = mem_inst_temp[j][31:24];
      `RTL_MEM.ram1.mem[i][7:0] = mem_inst_temp[j][23:16];
      `RTL_MEM.ram2.mem[i][7:0] = mem_inst_temp[j][15: 8];
      `RTL_MEM.ram3.mem[i][7:0] = mem_inst_temp[j][ 7: 0];
      j = j+1;
      `RTL_MEM.ram4.mem[i][7:0] = mem_inst_temp[j][31:24];
      `RTL_MEM.ram5.mem[i][7:0] = mem_inst_temp[j][23:16];
      `RTL_MEM.ram6.mem[i][7:0] = mem_inst_temp[j][15: 8];
      `RTL_MEM.ram7.mem[i][7:0] = mem_inst_temp[j][ 7: 0];
      j = j+1;
      `RTL_MEM.ram8.mem[i][7:0] = mem_inst_temp[j][31:24];
      `RTL_MEM.ram9.mem[i][7:0] = mem_inst_temp[j][23:16];
      `RTL_MEM.ram10.mem[i][7:0] = mem_inst_temp[j][15: 8];
      `RTL_MEM.ram11.mem[i][7:0] = mem_inst_temp[j][ 7: 0];
      j = j+1;
      `RTL_MEM.ram12.mem[i][7:0] = mem_inst_temp[j][31:24];
      `RTL_MEM.ram13.mem[i][7:0] = mem_inst_temp[j][23:16];
      `RTL_MEM.ram14.mem[i][7:0] = mem_inst_temp[j][15: 8];
      `RTL_MEM.ram15.mem[i][7:0] = mem_inst_temp[j][ 7: 0];
      j = j+1;
    end
    i=0;
    for(j=0;i<32'h100;i=j/4)
    begin
      `RTL_MEM.ram0.mem[i+32'h4000][7:0]  = mem_data_temp[j][31:24];
      `RTL_MEM.ram1.mem[i+32'h4000][7:0]  = mem_data_temp[j][23:16];
      `RTL_MEM.ram2.mem[i+32'h4000][7:0]  = mem_data_temp[j][15: 8];
      `RTL_MEM.ram3.mem[i+32'h4000][7:0]  = mem_data_temp[j][ 7: 0];
      j = j+1;
      `RTL_MEM.ram4.mem[i+32'h4000][7:0]  = mem_data_temp[j][31:24];
      `RTL_MEM.ram5.mem[i+32'h4000][7:0]  = mem_data_temp[j][23:16];
      `RTL_MEM.ram6.mem[i+32'h4000][7:0]  = mem_data_temp[j][15: 8];
      `RTL_MEM.ram7.mem[i+32'h4000][7:0]  = mem_data_temp[j][ 7: 0];
      j = j+1;
      `RTL_MEM.ram8.mem[i+32'h4000][7:0]   = mem_data_temp[j][31:24];
      `RTL_MEM.ram9.mem[i+32'h4000][7:0]   = mem_data_temp[j][23:16];
      `RTL_MEM.ram10.mem[i+32'h4000][7:0]  = mem_data_temp[j][15: 8];
      `RTL_MEM.ram11.mem[i+32'h4000][7:0]  = mem_data_temp[j][ 7: 0];
      j = j+1;
      `RTL_MEM.ram12.mem[i+32'h4000][7:0]  = mem_data_temp[j][31:24];
      `RTL_MEM.ram13.mem[i+32'h4000][7:0]  = mem_data_temp[j][23:16];
      `RTL_MEM.ram14.mem[i+32'h4000][7:0]  = mem_data_temp[j][15: 8];
      `RTL_MEM.ram15.mem[i+32'h4000][7:0]  = mem_data_temp[j][ 7: 0];
      j = j+1;
    end
  end









initial
begin
#`MAX_RUN_TIME;
  $display("**********************************************");
  $display("*   meeting max simulation time, stop!       *");
  $display("**********************************************");
  FILE = $fopen("run_case.report","a");
  $fwrite(FILE,"TEST FAIL");   
$finish;
end

reg [31:0] retire_inst_in_period;
reg [31:0] cycle_count;

`define LAST_CYCLE 50000
always @(posedge clk or negedge rst_b)
begin
  if(!rst_b)
    cycle_count[31:0] <= 32'b1;
  else 
    cycle_count[31:0] <= cycle_count[31:0] + 1'b1;
end


`ifndef NO_INACTIVITY
always @(posedge clk or negedge rst_b)
begin
  if(!rst_b) //reset to zero
    retire_inst_in_period[31:0] <= 32'b0;
  else if( (cycle_count[31:0] % `LAST_CYCLE) == 0)//check and reset retire_inst_in_period every 50000 cycles
  begin
    if(retire_inst_in_period[31:0] == 0)begin
      $display("*************************************************************");
      $display("* Error: There is no instructions retired in the last %d cycles! *", `LAST_CYCLE);
      $display("*              Simulation Fail and Finished!                *");
      $display("*************************************************************");
      #10;
      FILE = $fopen("run_case.report","a");
      $fwrite(FILE,"TEST FAIL");   

      $finish;
    end
    retire_inst_in_period[31:0] <= 32'b0;
  end
  else if(`tb_retire0)
    retire_inst_in_period[31:0] <= retire_inst_in_period[31:0] + 1'b1;
end

`endif



reg [39:0] cpu_awaddr;
reg [3:0]  cpu_awlen;
reg [15:0] cpu_wstrb;
reg        cpu_wvalid;
reg [63:0] value0;
reg [63:0] value1;


always @(posedge clk)
begin
  cpu_awlen[3:0]   <= `SOC_TOP.biu_pad_awlen[3:0];
  cpu_awaddr[31:0] <= `SOC_TOP.biu_pad_awaddr[31:0];
  cpu_wvalid       <= `SOC_TOP.biu_pad_wvalid;
  cpu_wstrb        <= `SOC_TOP.biu_pad_wstrb;
  value0           <= `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_rtu_top.x_aq_rtu_wb.wb_wb0_data[63:0];
  value1           <= `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_rtu_top.x_aq_rtu_wb.wb_wb1_data[63:0];
end

always @(posedge clk)
begin
  if((value0 == 64'h444333222) || (value1 == 64'h444333222))
  begin
   $display("\n**********************************************");
   $display("*    simulation finished successfully        *");
   $display("**********************************************");
  #10;
   FILE = $fopen("run_case.report","a");
   $fwrite(FILE,"TEST PASS");   
   $fclose(FILE);

   $finish;
  end
  else if ((value0 == 64'h2382348720) || (value1 == 64'h2382348720))
  begin
   $display("**********************************************");
   $display("*    simulation finished with error          *");
   $display("**********************************************");
   #10;
   FILE = $fopen("run_case.report","a");
   $fwrite(FILE,"TEST FAIL");   
   $fclose(FILE);

   $finish;
  end

  else if((cpu_awlen[3:0] == 4'b0) &&
     (cpu_awaddr[31:0] == 32'h10015000) &&
      cpu_wvalid)
  begin
   FILE = $fopen("run_case.report","a");
    if(cpu_wstrb[15:0] == 16'hf) begin
      $write("%c", `SOC_TOP.biu_pad_wdata[7:0]);
      $fwrite(FILE,"%c",`SOC_TOP.biu_pad_wdata[7:0]);
      $fclose(FILE);
   end
   else if(cpu_wstrb[15:0] == 16'hf0) begin
      $write("%c", `SOC_TOP.biu_pad_wdata[39:32]);
      $fwrite(FILE,"%c",`SOC_TOP.biu_pad_wdata[39:32]);
      $fclose(FILE);
   end
   else if(cpu_wstrb[15:0] == 16'hf00) begin
      $write("%c", `SOC_TOP.biu_pad_wdata[71:64]);
      $fwrite(FILE,"%c",`SOC_TOP.biu_pad_wdata[71:64]);
      $fclose(FILE);
   end
   else if(cpu_wstrb[15:0] == 16'hf000) begin
      $write("%c", `SOC_TOP.biu_pad_wdata[103:96]);
      $fwrite(FILE,"%c",`SOC_TOP.biu_pad_wdata[103:96]);
      $fclose(FILE);
   end
  end

end

`ifndef NO_DUMP
initial
begin
`ifdef NC_SIM
  $dumpfile("test.vcd");
  $dumpvars;  
`else
   `ifdef IVERILOG_SIM
     $dumpfile("test.vcd");
     $dumpvars;  
   `else
     $display("######time:%d, Dump start######",$time);
     $fsdbDumpvars();
   `endif
`endif
end
`endif


assign jtg_tdi = 1'b0;
assign jtg_tms = 1'b0;

assign uart0_sin = 1'b1;


soc x_soc(
  .i_pad_clk           ( clk                  ),
  .b_pad_gpio_porta    ( b_pad_gpio_porta     ),
  .i_pad_jtg_trst_b    ( jrst_b               ),
  .i_pad_jtg_nrst_b    ( rst_b                ),
  .i_pad_jtg_tclk      ( jclk                 ),
  .i_pad_jtg_tdi       ( jtg_tdi              ),
  .i_pad_jtg_tms       ( jtg_tms              ),
  .i_pad_uart0_sin     ( uart0_sin            ),
  .o_pad_jtg_tdo       ( jtg_tdo              ),
  .o_pad_uart0_sout    ( uart0_sout           ),
  .i_pad_rst_b         ( rst_b                )
);




// Explicit opt-in keeps the generic smart_run testbench usable by scalar tests.
`ifdef RVV_R2_SMOKE
reg vset_dirty_seen = 1'b0;
always @(posedge clk) begin
  if (`CPU_TOP.x_aq_top_0.x_aq_core.cp0_rtu_ex1_cmplt &&
      `CPU_TOP.x_aq_top_0.x_aq_core.cp0_rtu_ex1_vs_dirty &&
      !`CPU_TOP.x_aq_top_0.x_aq_core.cp0_rtu_ex1_vs_dirty_dp) begin
    #1;
    if (`CPU_TOP.x_aq_top_0.x_aq_core.cp0_idu_vs !== 2'b11)
      $fatal(1, "RVV vset immediate completion did not set VS Dirty");
    vset_dirty_seen = 1'b1;
  end
end

// Opt-in with +RVV_DBG.
wire [546:0] dbg_v = {
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_func,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_src0_data,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_src1_data,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_create_offset,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_pipe_src0_data,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_pipe_addr_offset,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_addr,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_pipe_sel,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_pipe_base_sel,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_req_buffer_vld,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_req_buffer_vld_rep1,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_req_buffer_vld_rep2,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_req_buffer_create_vld,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_req_buffer_src0_data,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_req_buffer_src1_data,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.vsplit_busy,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_pipe_vls,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_pipe_inst_vld,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_stall,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag.ag_pipe_dp_sel,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_rvv_lsu_seq.state,
  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_rvv_lsu_seq.seq_start
};
reg [546:0] dbg_q;
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG") && dbg_v !== dbg_q) begin
    dbg_q <= dbg_v;
    $display("%0t func=%0h src0=%0h src1=%0h coff=%0h psrc0=%0h poff=%0h addr=%0h sel=%0h bsel=%0h rbv=%0h rb1=%0h rb2=%0h rbcrt=%0h rbbase=%0h rboff=%0h vbusy=%0h pvls=%0h ivld=%0h stall=%0h dpsel=%0h st=%0h seqstart=%0h",
      $time,
      dbg_v[546:527],
      dbg_v[526:463],
      dbg_v[462:399],
      dbg_v[398:335],
      dbg_v[334:271],
      dbg_v[270:207],
      dbg_v[206:143],
      dbg_v[142],
      dbg_v[141],
      dbg_v[140],
      dbg_v[139],
      dbg_v[138],
      dbg_v[137],
      dbg_v[136:73],
      dbg_v[72:9],
      dbg_v[8],
      dbg_v[7],
      dbg_v[6],
      dbg_v[5],
      dbg_v[4],
      dbg_v[3:1],
      dbg_v[0]);
  end
end

function [63:0] r3_expected;
  input integer beat;
  begin
    case (beat)
      0: r3_expected = 64'h00000003ffffffff;
      1: r3_expected = 64'h0000000880000007;
      2: r3_expected = 64'h00000002ffffffff;
      3: r3_expected = 64'h0000000080000000;
      4: r3_expected = 64'hfffffff700000006;
      5: r3_expected = 64'hffffffeb80000000;
      6: r3_expected = 64'hfffffffd00000000;
      7: r3_expected = 64'hffffffff80000000;
      8: r3_expected = 64'h00000000fffffffe;
      9: r3_expected = 64'h00000001fffffffe;
      10: r3_expected = 64'h00000000fffffffb;
      11: r3_expected = 64'h00000007fffffff9;
      12: r3_expected = 64'h0000000300000001;
      13: r3_expected = 64'h000000077ffffff9;
      14: r3_expected = 64'h00000006fffffffb;
      15: r3_expected = 64'h00000007fffffff9;
      16: r3_expected = 64'h00000006fffffffa;
      17: r3_expected = 64'h0000000780000000;
      18: r3_expected = 64'h00000003fffffffe;
      19: r3_expected = 64'h0000000780000000;
      default: r3_expected = 64'bx;
    endcase
  end
endfunction
integer r3_beat;
initial begin
  #1;
  `RVV_MEM.mem[16'h0200] = 64'h0000_0002_0000_0001;
  `RVV_MEM.mem[16'h0201] = 64'h0000_0004_0000_0003;
  `RVV_MEM.mem[16'h0202] = 64'h0000_0014_0000_000A;
  `RVV_MEM.mem[16'h0203] = 64'h0000_0028_0000_001E;
  if ($test$plusargs("RVV_R3_SMOKE")) begin
    `RVV_MEM.mem[16'h0200] = 64'h0000_0003_ffff_fffe;
    `RVV_MEM.mem[16'h0201] = 64'h0000_0007_8000_0000;
    `RVV_MEM.mem[16'h0202] = 64'hffff_ffff_0000_0003;
    `RVV_MEM.mem[16'h0203] = 64'h0000_0000_ffff_ffff;
    `RVV_MEM.mem[16'h0204] = 64'h0000_0006_0000_0005;
    `RVV_MEM.mem[16'h0205] = 64'h0000_0008_0000_0007;
    `RVV_MEM.mem[16'h0206] = 64'h0000_0000_0000_0005;
    `RVV_MEM.mem[16'h0207] = 64'h0000_0000_0000_0000;
  end
end

initial begin
  if ($test$plusargs("RVV_R3_SMOKE")) #1000000;
  else #200000;
  if (!vset_dirty_seen)
    $fatal(1, "RVV smoke missed immediate vset Dirty retirement");
  if ($test$plusargs("RVV_R2B_SMOKE")) begin
  // R2b: one address space.  The program wrote the source with scalar stores
  // and read it back with scalar loads, so both halves of the exchange is
  // checked here against the *system* memory, not the vector side's own array.
    $display("R2B src 1000: %h %h %h %h",
             `RTL_MEM.ram0.mem[19'h00100],  `RTL_MEM.ram4.mem[19'h00100],
             `RTL_MEM.ram8.mem[19'h00100],  `RTL_MEM.ram12.mem[19'h00100]);
    $display("R2B dst 2000: %h %h %h %h",
             `RTL_MEM.ram0.mem[19'h00200],  `RTL_MEM.ram4.mem[19'h00200],
             `RTL_MEM.ram8.mem[19'h00200],  `RTL_MEM.ram12.mem[19'h00200]);
    $display("R2B sig 3000: %h%h vs=%b",
             `RTL_MEM.ram1.mem[19'h00300], `RTL_MEM.ram0.mem[19'h00300],
             `CPU_TOP.x_aq_top_0.x_aq_core.cp0_idu_vs);
    if (`RTL_MEM.ram0.mem[19'h00200]  !== 8'h12 ||
        `RTL_MEM.ram1.mem[19'h00200]  !== 8'h00 ||
        `RTL_MEM.ram4.mem[19'h00200]  !== 8'h23 ||
        `RTL_MEM.ram8.mem[19'h00200]  !== 8'h34 ||
        `RTL_MEM.ram12.mem[19'h00200] !== 8'h45)
      $fatal(1, "RVV_R2B_FAIL dest=%h %h %h %h %h",
             `RTL_MEM.ram0.mem[19'h00200],  `RTL_MEM.ram1.mem[19'h00200],
             `RTL_MEM.ram4.mem[19'h00200],  `RTL_MEM.ram8.mem[19'h00200],
             `RTL_MEM.ram12.mem[19'h00200]);
    if (`RTL_MEM.ram0.mem[19'h00300] !== 8'h5a ||
        `RTL_MEM.ram1.mem[19'h00300] !== 8'h5a)
      $fatal(1, "RVV_R2B_FAIL scalar loads did not see the vector stores (sig=%h%h)",
             `RTL_MEM.ram1.mem[19'h00300], `RTL_MEM.ram0.mem[19'h00300]);
    if (`CPU_TOP.x_aq_top_0.x_aq_core.cp0_idu_vs !== 2'b11)
      $fatal(1, "RVV_R2B_FAIL VS is not Dirty");
    $display("RVV_R2b_PASS");
  end
  else if ($test$plusargs("RVV_R3_SMOKE")) begin
    for (r3_beat = 0; r3_beat < 20; r3_beat = r3_beat + 1)
      if (`RVV_MEM.mem[16'h0400 + r3_beat] !== r3_expected(r3_beat))
        $fatal(1, "RVV_R3_FAIL beat=%0d got=%h expected=%h", r3_beat,
               `RVV_MEM.mem[16'h0400 + r3_beat], r3_expected(r3_beat));
    if (`CPU_TOP.x_aq_top_0.x_aq_core.cp0_idu_vs !== 2'b11)
      $fatal(1, "RVV_R3_FAIL VS is not Dirty");
    $display("RVV_R3_PASS");
  end
  else begin
  // P0-1: the R2 program reads vlenb (`csrr t1, vlenb`) and skips the
  // final vector store unless it equals 16.  A trapped vector CSR read
  // leaves vlenb = 0, so this signature check reports out0 = 0.
  if (`RVV_MEM.mem[16'h0400] === 64'h0000_0016_0000_000B &&
      `RVV_MEM.mem[16'h0401] === 64'h0000_002C_0000_0021 &&
      `CPU_TOP.x_aq_top_0.x_aq_core.cp0_idu_vs === 2'b11) begin
    $display("RVV_R2_PASS");
  end
  else begin
    $fatal(1, "RVV_R2_FAIL out0=%h out1=%h", `RVV_MEM.mem[16'h0400], `RVV_MEM.mem[16'h0401]);
  end
  end
  $finish;
end
`endif


endmodule
