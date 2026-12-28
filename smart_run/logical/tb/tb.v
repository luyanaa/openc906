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
    for(i=0; i < 32'h1000; i=i+1)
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
    for(j=0;i<32'h1000;i=j/4)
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

// Vector store beat plumbing.  +RVV_DBG8 / +RVV_DBG10 / +RVV_DBG11
`define VSEQ  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_rvv_lsu_seq
`define VLFB  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_lfb
`define VDC   `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_dc
`define VAG   `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_ag
`define VSTB  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_stb
`define VCORE `CPU_TOP.x_aq_top_0.x_aq_core
// Standing M6 assertions (the D-cache failure was a multi-hot tag hit; the
// DC transaction entry must always be latched on the same cycle it becomes
// valid).  Equivalent SVA forms:
//   assert property (@(posedge clk) $onehot0(`VDC.dc_tag_hit));
//   assert property (@(posedge clk) `VDC.ag_ptw_vld |-> `VDC.ag_ptw_vld_dp);
// Immediate checks keep them active in Verilator runs that do not pass
// --assert, so every R2B/ab/matrix/kinds/smoke run enforces them.
reg saw_reset_low = 1'b0;
always @(posedge clk or negedge rst_b)
  if (!rst_b) saw_reset_low <= 1'b1;

always @(posedge clk) begin
  if (saw_reset_low && rst_b) begin
    if (!$onehot0(`VDC.dc_tag_hit))
      $fatal(1, "DC tag hit is not onehot0: tag_hit=%b pa=%h hit=%b vld=%b",
             `VDC.dc_tag_hit, `VDC.dc_pa, `VDC.dc_cache_hit, `VDC.dc_inst_vld);
    if (`VDC.ag_ptw_vld && !`VDC.ag_ptw_vld_dp)
      $fatal(1, "DC valid without datapath create: ag_ptw_vld=1 ag_ptw_vld_dp=0 state=%b pa=%h",
             `VDC.dc_cur_state, `VDC.dc_pa);
    if (`VDC.dc_cur_state == 2'b00 && `VDC.ag_ptw_vld && !`VDC.ag_dc_create_vld)
      $fatal(1, "DC IDLE accepted valid without create latch: ag_ptw_vld=1 ag_dc_create_vld=0");
  end
end

// 2e6 fence+STB-drain check (opt-in; the M6 m6dcfence row runs with
// +RVV_FENCE_CHK).  A completed CP0 fence must observe the LSU queues quiet,
// including an empty store buffer, before the fence completes.
always @(posedge clk) begin
  if (saw_reset_low && rst_b && $test$plusargs("RVV_FENCE_CHK") &&
      (`VCORE.x_aq_cp0_top.fence_top_cur_state == 3'b101)) begin
    if (!(`VCORE.x_aq_lsu_top.lsu_fence_quiet && `VCORE.x_aq_lsu_top.stb_xx_idle))
      $fatal(1, "fence completed with LSU/STB not drained: quiet=%b stbidle=%b",
             `VCORE.x_aq_lsu_top.lsu_fence_quiet, `VCORE.x_aq_lsu_top.stb_xx_idle);
  end
end

// Opt-in DTU/vector-trigger debug trace (+RVV_DBG_DTU).
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG_DTU") &&
      (`VAG.ag_pipe_dt_cancel || `VCORE.x_aq_lsu_top.x_aq_lsu_dtif.dtif_ag_halt_info_up ||
       `VSEQ.lsu_expt_vld || `VSEQ.trap)) begin
    $display("%0t DTU dtc=%b hup=%b halt=%h ldaddr=%h ldvld=%b agexpt=%b vlsuexpt=%b trap=%b cause=%0d ele=%0d tag=%0d",
      $time, `VAG.ag_pipe_dt_cancel,
      `VCORE.x_aq_lsu_top.x_aq_lsu_dtif.dtif_ag_halt_info_up,
      `VAG.ag_pipe_halt_info,
      `VCORE.x_aq_lsu_top.lsu_dtu_ldst_addr,
      `VCORE.x_aq_lsu_top.lsu_dtu_ldst_addr_vld,
      `VAG.ag_dc_expt_vld,
      `VSEQ.lsu_expt_vld,
      `VSEQ.trap, `VSEQ.trap_cause, `VSEQ.ele, `VSEQ.beat_no);
  end
end

// 2e6/2e7 interrupt hook (+RVV_IRQ_MID).  Programs arm injection by writing a
// non-zero MSCRATCH immediately before the target vector instruction, so setup
// vector loads never consume the one-shot injection.  Once the walk has
// retired at least two elements (and still has work), force one machine
// external interrupt pending; drop it when the interrupt retires.
initial begin
  if ($test$plusargs("RVV_IRQ_MID")) begin
    wait (rst_b === 1'b0);
    wait (rst_b === 1'b1);
    wait (`VCORE.x_aq_cp0_top.x_aq_cp0_regs.x_aq_cp0_trap_csr.mscratch != 64'd0);
    wait (`VSEQ.busy && (`VSEQ.ele >= 8'd2) && (`VSEQ.ele < `VSEQ.vl_r));
    force `VCORE.biu_cp0_me_int = 1'b1;
    wait (`VCORE.rtu_hpcp_int_vld === 1'b1);
    release `VCORE.biu_cp0_me_int;
  end
end
// A3 (2e12) arithmetic interrupt hook (+RVV_IRQ_ARITH).  Programs arm the
// one-shot injection by writing a non-zero MSCRATCH, then the hook waits for
// an instruction in flight in the math engine (not a vector memory walk) and
// forces one machine external interrupt pending until the trap retires.
// MSCRATCH selects the injection stage for the 2e22 retirement probe:
//   1 = engine busy (legacy a3irq / a3freeze), 2 = engine start,
//   3 = RF writeback, 4 = last beat, 5 = completion pulse.
// Other values keep the legacy busy trigger.
`define VENG `VCORE.x_aq_rvv_p2g_core_if.top.disp.eng
initial begin
  if ($test$plusargs("RVV_IRQ_ARITH")) begin
    wait (rst_b === 1'b0);
    wait (rst_b === 1'b1);
    wait (`VCORE.x_aq_cp0_top.x_aq_cp0_regs.x_aq_cp0_trap_csr.mscratch != 64'd0);
    case (`VCORE.x_aq_cp0_top.x_aq_cp0_regs.x_aq_cp0_trap_csr.mscratch[7:0])
      8'd2:    wait (`VENG.start === 1'b1);
      8'd3:    wait (`VENG.wb_valid === 1'b1);
      8'd4:    wait (`VENG.bs.last_beat === 1'b1);
      8'd5:    wait (`VCORE.rvv_unit_inst_done === 1'b1);
      default: wait (`VENG.busy === 1'b1);
    endcase
    force `VCORE.biu_cp0_me_int = 1'b1;
    wait (`VCORE.rtu_hpcp_int_vld === 1'b1);
    release `VCORE.biu_cp0_me_int;
  end
end

// 2e22 retirement-invariant monitor (+RVV_RETIRE_CHK).  The p2g arithmetic
// path is asynchronous to the single-issue scalar pipe, so the IDU holds the
// younger instruction through the completion/trap pulse.  These checks pin
// the four invariants of that hold:
//   vector_inflight -> no_younger_retire
//   vector_done     -> exactly_one_retire
//   vector_trap     -> no_younger_commit
//   vector_flush    -> no_stale_writeback
// The probe programs run one interrupt at engine start / RF writeback / last
// beat / completion pulse so each boundary is exercised.
reg        ret_chk_active;
reg        ret_chk_done;
reg        ret_chk_trap;
reg        ret_chk_wait_retire;
reg        ret_chk_seen_retire;
reg [39:0] ret_chk_pc;
reg  [3:0] ret_chk_wait_cnt;
wire       ret_chk_scalar_sel = `VCORE.idu_lsu_ex1_sel
                              | `VCORE.idu_iu_ex1_alu_sel
                              | `VCORE.idu_iu_ex1_bju_sel
                              | `VCORE.idu_iu_ex1_mult_sel
                              | `VCORE.idu_iu_ex1_div_sel
                              | `VCORE.idu_vidu_ex1_fp_sel
                              | `VCORE.idu_vidu_ex1_vec_sel
                              | `VCORE.idu_cp0_ex1_sel;
always @(posedge clk or negedge rst_b) begin
  if (!rst_b) begin
    ret_chk_active <= 1'b0;
    ret_chk_done <= 1'b0;
    ret_chk_trap <= 1'b0;
    ret_chk_wait_retire <= 1'b0;
    ret_chk_seen_retire <= 1'b0;
    ret_chk_pc <= 40'b0;
    ret_chk_wait_cnt <= 4'd0;
  end else if (saw_reset_low && $test$plusargs("RVV_RETIRE_CHK")) begin
    if (`VCORE.rvv_issue_fire && !`VCORE.rvv_mem_inst) begin
      if (ret_chk_active && !ret_chk_wait_retire)
        $fatal(1, "vector_inflight: new vector issue while previous retired=%b trap=%b pc=%h",
               ret_chk_done, ret_chk_trap, ret_chk_pc);
      ret_chk_active <= 1'b1;
      ret_chk_done <= 1'b0;
      ret_chk_trap <= 1'b0;
      ret_chk_wait_retire <= 1'b0;
      ret_chk_seen_retire <= 1'b0;
      ret_chk_pc <= `VCORE.iu_rtu_ex1_cur_pc[39:0];
      ret_chk_wait_cnt <= 4'd0;
    end

    if (ret_chk_active) begin
      if (!ret_chk_done) begin
        // vector_inflight -> no_younger_retire
        if (`VCORE.rtu_hpcp_retire_inst_vld)
          $fatal(1, "vector_inflight: lost younger_retire pc=%h vec_pc=%h",
                 `VCORE.rtu_hpcp_retire_pc[39:0], ret_chk_pc);
        if (ret_chk_scalar_sel)
          $fatal(1, "vector_inflight: younger EX1 issue pc=%h vec_pc=%h",
                 `VCORE.rtu_hpcp_retire_pc[39:0], ret_chk_pc);
        if (`VCORE.rvv_unit_inst_done && `VCORE.rvv_unit_trap_valid)
          $fatal(1, "vector_done: done and trap in same cycle pc=%h", ret_chk_pc);
        if (`VCORE.rvv_unit_inst_done || `VCORE.rvv_unit_trap_valid) begin
          if (!`VCORE.rvv_rtu_cmplt)
            $fatal(1, "vector_done: completion pulse missing pc=%h", ret_chk_pc);
          ret_chk_done <= 1'b1;
          ret_chk_trap <= `VCORE.rvv_unit_trap_valid;
          ret_chk_wait_retire <= 1'b1;
          ret_chk_wait_cnt <= 4'd0;
        end
      end else begin
        // vector_done -> exactly_one_retire; vector_trap -> no_younger_commit
        if (ret_chk_wait_retire) begin
          if (`VCORE.rtu_hpcp_retire_inst_vld) begin
            if (`VCORE.rtu_hpcp_retire_pc[39:0] !== ret_chk_pc)
              $fatal(1, "vector_done: retire pc=%h != vec_pc=%h",
                     `VCORE.rtu_hpcp_retire_pc[39:0], ret_chk_pc);
            if (ret_chk_trap &&
                !`VCORE.x_aq_rtu_top.x_aq_rtu_retire.retire_trap_vld)
              $fatal(1, "vector_trap: vector retired as normal pc=%h", ret_chk_pc);
            if (ret_chk_seen_retire)
              $fatal(1, "vector_done: second retire pc=%h", ret_chk_pc);
            ret_chk_seen_retire <= 1'b1;
            ret_chk_wait_retire <= 1'b0;
            ret_chk_active <= 1'b0;
          end else if (ret_chk_wait_cnt >= 4'd6) begin
            $fatal(1, "vector_done: no retire within 6 cycles pc=%h", ret_chk_pc);
          end else begin
            ret_chk_wait_cnt <= ret_chk_wait_cnt + 4'd1;
          end
        end else if (`VCORE.rtu_hpcp_retire_inst_vld) begin
          $fatal(1, "vector_done: duplicate retire pc=%h vec_pc=%h",
                 `VCORE.rtu_hpcp_retire_pc[39:0], ret_chk_pc);
        end
      end
    end

    // vector_flush -> no_stale_writeback: a flush kills the engine without
    // allowing the in-flight vector result to reach the VRF.
    if (`VCORE.rtu_yy_xx_flush && (`VENG.state === 3'd1)) begin
      if (`VENG.eng_we !== 4'b0000)
        $fatal(1, "vector_flush: stale engine writeback we=%b pc=%h",
               `VENG.eng_we, ret_chk_pc);
      if (`VENG.v0_we !== 1'b0)
        $fatal(1, "vector_flush: stale separate v0 writeback pc=%h", ret_chk_pc);
    end
    if ($test$plusargs("RVV_RETIRE_DBG")) begin
      if (`VCORE.rvv_issue_fire)
        $display("%0t RET issue fire pc=%h mem=%b busy=%b hold=%b",
                 $time, `VCORE.iu_rtu_ex1_cur_pc[39:0], `VCORE.rvv_mem_inst,
                 `VCORE.rvv_unit_busy, `VCORE.rvv_retire_hold);
      if (`VCORE.rvv_unit_inst_done || `VCORE.rvv_unit_trap_valid)
        $display("%0t RET done=%b trap=%b pc=%h cmplt=%b",
                 $time, `VCORE.rvv_unit_inst_done, `VCORE.rvv_unit_trap_valid,
                 ret_chk_pc, `VCORE.rvv_rtu_cmplt);
      if (`VCORE.rtu_hpcp_retire_inst_vld)
        $display("%0t RET retire pc=%h active=%b due=%b",
                 $time, `VCORE.rtu_hpcp_retire_pc[39:0], ret_chk_active,
                 ret_chk_wait_retire);
      if (`VCORE.rtu_yy_xx_flush)
        $display("%0t RET flush active=%b trap=%b", $time, ret_chk_active,
                 ret_chk_done);
    end
  end
end
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG8") &&
      (`VDC.vlsu_create_wdata_en || `VDC.ag_dc_create_vld))
    $display("%0t %s create=%0h dcpa=%0h ele=%0h shift=%0h bytes=%0h wdv=%0h sew: pipe=%0h asize=%0h off=%0h",
      $time,
      `VDC.vlsu_create_wdata_en ? "TAKE" : "CREA",
      `VDC.ag_dc_create_vld,
      `VDC.dc_pa[15:0], `VSEQ.ele, `VSEQ.st_shift, `VSEQ.st_bytes,
      `VDC.dc_wdata_vld, `VAG.ag_pipe_sew, `VAG.vsplit_access_size,
      `VAG.ag_pipe_addr_offset[15:0]);
end

// The vector RF's external port as the sequencer drives it, and what comes back.
// +RVV_DBG13
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG13") && $time >= 12150 && $time <= 17000 &&
      (`VCORE.rvv_seq_rd_en || `VCORE.rvv_seq_we))
    $display("%0t R rden=%b reg=%0h beat=%b bank=%b row=%0h dw=%h | we=%b wreg=%0h wbank=%b wrow=%0h wdw=%h wbytes=%0h",
      $time, `VCORE.rvv_seq_rd_en, `VCORE.rvv_seq_rd_reg, `VCORE.rvv_seq_rd_beat,
      `VCORE.rvv_seq_rd_bank, `VCORE.rvv_seq_rd_row, `VCORE.rvv_seq_rd_dw,
      `VCORE.rvv_seq_we, `VCORE.rvv_seq_wr_reg, `VCORE.rvv_seq_wr_bank,
      `VCORE.rvv_seq_wr_row, `VCORE.rvv_seq_wr_dw, `VCORE.rvv_seq_wr_bytes);
end

// What the STB is actually handed, at the create that feeds it.  +RVV_DBG12
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG12") && $time >= 16600 && $time <= 17200)
    $display("%0t S stbr=%b pa=%0h bv=%0h wdvf=%b stw=%h wsh=%0h vlw=%h vsh=%0h sti=%b vfls=%b",
      $time, `VDC.dc_stb_req, `VDC.dc_stb_pa[15:0], `VDC.dc_bytes_vld[7:0],
      `VDC.dc_wdata_vld_final, `VDC.dc_st_wdata[63:0], `VDC.dc_vlsu_data_shift[3:0],
      `VDC.vlsu_lsu_wdata[63:0], `VDC.vlsu_lsu_data_shift[3:0],
      `VDC.dc_st_inst, `VDC.dc_vfls);
end

reg [7:0] dbg10_cnt;
always @(posedge clk) begin
  if (!`VSEQ.busy) dbg10_cnt <= 8'd0;
  else if (dbg10_cnt != 8'hff) dbg10_cnt <= dbg10_cnt + 8'd1;
  if ($test$plusargs("RVV_DBG10") && $time >= 18630 && $time <= 19000)
    $display("%0t W st=%0h ele=%0h bcr=%b dsn=%b pv=%b sacc=%b breq=%b | stagev=%b wdv=%b cr=%b | rwb=%b rwd=%b rden=%b evld=%b",
      $time, `VSEQ.state, `VSEQ.ele, `VSEQ.beat_created, `VSEQ.data_seen,
      `VSEQ.st_vld, `VSEQ.seq_ack, `VSEQ.beat_req,
      `VDC.dc_stage_vld, `VDC.dc_wdata_vld, `VDC.ag_dc_create_vld,
      `VSEQ.u_rw.busy, `VSEQ.u_rw.done, `VSEQ.rd_en, `VSEQ.rw_ele_vld);
end

reg [7:0] dbg11_cnt;
always @(posedge clk) begin
  if (!(`VSEQ.busy && `VSEQ.state == 4'd5)) dbg11_cnt <= 8'd0;
  else if (dbg11_cnt != 8'hff)              dbg11_cnt <= dbg11_cnt + 8'd1;
  if ($test$plusargs("RVV_DBG11") && `VSEQ.busy && `VSEQ.state == 4'd5 &&
      dbg11_cnt < 8'd12)
    $display("%0t D stt=%0h pipedn=%b ptwv=%b create=%b sti=%b vfls=%b wdv=%b stbr=%b stagev=%b",
      $time, `VDC.dc_cur_state, `VDC.dc_stage_pipedown, `VDC.ag_ptw_vld_dp,
      `VDC.ag_dc_create_vld, `VDC.dc_st_inst, `VDC.dc_vfls, `VDC.dc_wdata_vld,
      `VDC.dc_stb_req, `VDC.dc_stage_vld);
end

// The element's RF read-modify-write, cycle by cycle.  +RVV_DBG14
`define VRW `VSEQ.u_rw
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG14") && (`VRW.state != 3'd0 || `VRW.we))
    $display("%0t M ele=%0h st=%b off=%0h stt=%0h ldbytes=%0h lddata=%h rd_dw=%h merged=%h wrdw=%h wr=%0h/%b/%b",
      $time, `VSEQ.ele, `VRW.store_r, `VRW.off_r, `VRW.state,
      `VRW.ld_bytes, `VRW.ld_data, `VRW.rd_dw, `VRW.merged_now,
      `VRW.wr_dw_r, `VSEQ.wr_reg, `VSEQ.wr_bank, 1'b0);
end

// The load response as the DC builds it.  +RVV_DBG15
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG15") && `VDC.lsu_vlsu_data_vld)
    $display("%0t L pa=%0h rawdata=%h shift=%0h dcdshift=%0h rshift=%0h align=%h bv=%0h size=%0h esz=%0h vfls=%b ele=%0h off=%0h",
      $time, `VDC.dc_pa[15:0], `VDC.data, `VDC.data_shift, `VDC.dc_data_shift,
      `VDC.dc_rdata_shift, `VDC.data_align, `VDC.bytes_vld, `VDC.size,
      `VDC.element_size, `VDC.vfls, `VSEQ.ele, `VSEQ.u_rw.off_r);
end

// The registered response the sequencer consumes.  +RVV_DBG16
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG16") && $time >= 12100 && $time <= 12400)
    $display("%0t G st=%0h ele=%0h off=%0h | dainst=%b davf=%b dvld=%b | dabytes=%0h dada=%h | raw=%h sh=%0h pa=%0h | rwst=%0h",
      $time, `VSEQ.state, `VSEQ.ele, `VSEQ.u_rw.off_r,
      `VDC.da_inst_vld, `VDC.da_vfls, `VDC.lsu_vlsu_data_vld,
      `VDC.da_bytes_vld, `VDC.da_data, `VDC.data_shift, `VDC.data, `VDC.dc_pa[15:0],
      `VSEQ.u_rw.state);
end

// The vector access issue path.  +RVV_DBG17
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG17") && $time >= 16500 && $time <= 30000)
    $display("%0t I req=%b owns=%b iss=%b rdy=%b meminst=%b opc=%h st=%b | seqb=%b seqd=%b stt=%0h ele=%0h | memb=%b unib=%b irdy=%b dest=%b",
      $time, `VCORE.rvv_lsu_seq_req, `VCORE.idu_rvv_lsu_owns_ex1,
      `VCORE.idu_rvv_issue, `VCORE.idu_rvv_ready, `VCORE.rvv_mem_inst,
      `VCORE.rvv_idu_ex1_inst[6:0], `VCORE.rvv_mem_is_store,
      `VCORE.rvv_lsu_seq_busy, `VCORE.rvv_lsu_seq_done, `VSEQ.state, `VSEQ.ele,
      `VCORE.rvv_mem_busy, `VCORE.rvv_unit_busy, `VCORE.rvv_unit_inst_ready,
      `VSEQ.store);
end

// The LSU front end after the load.  +RVV_DBG18
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG18") && $time >= 16500 && $time <= 20000)
    $display("%0t F full=%b sel=%b f11=%b f0=%b owns=%b | reqbuf=%b vsb=%b vrb=%b ack=%b | iduiss=%b req=%b | stt=%0h ele=%0h",
      $time, `VCORE.lsu_idu_full, `VCORE.idu_lsu_ex1_sel,
      `VCORE.idu_lsu_ex1_func[11], `VCORE.idu_lsu_ex1_func[0],
      `VCORE.idu_rvv_lsu_owns_ex1,
      `VAG.ag_req_buffer_vld, `VAG.vsplit_busy, `VAG.vec_rb, `VSEQ.seq_ack,
      `VCORE.idu_rvv_issue, `VCORE.rvv_lsu_seq_req, `VSEQ.state, `VSEQ.ele);
end

// The AG request-buffer pop.  +RVV_DBG19
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG19") && $time >= 16450 && $time <= 16800)
    $display("%0t P pop=%b reqbuf=%b agstall=%b dtidle=%b dtcmpl=%b last=%b vslast=%b vsb=%b vrb=%b create=%b acks=%b | stt=%0h ele=%0h",
      $time, `VAG.ag_req_buffer_pop_vld, `VAG.ag_req_buffer_vld, `VAG.ag_stall,
      `VAG.dt_fsm_idle, `VAG.dt_cmplt_ready, `VAG.ag_pipe_last_inst,
      `VAG.vsplit_last, `VAG.vsplit_busy, `VAG.vec_rb, `VAG.ag_dc_inst_vld,
      `VAG.vlsu_vs_ack, `VSEQ.state, `VSEQ.ele);
end

// Engine and sequencer arbitration.  +RVV_DBG20
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG20") && $time >= 16300 && $time <= 17500)
    $display("%0t E unib=%b done=%b scoreok=%b req=%b | seqb=%b stt=%0h ele=%0h rd=%b we=%b | extwe=%b",
      $time, `VCORE.rvv_unit_busy, `VCORE.rvv_unit_inst_done, `VCORE.rvv_vec_score_ok,
      `VCORE.rvv_lsu_seq_req, `VCORE.rvv_lsu_seq_busy, `VSEQ.state, `VSEQ.ele,
      `VSEQ.rd_en, `VSEQ.we, `VCORE.rvv_ext_we);
end

// The whole walk, cycle by cycle, while the sequencer owns the access.
// +RVV_DBG22
reg [15:0] dbg22_cnt;
always @(posedge clk) begin
  if (!`VSEQ.busy) dbg22_cnt <= 16'd0;
  else if (dbg22_cnt != 16'hffff) dbg22_cnt <= dbg22_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG22") && `VSEQ.busy && dbg22_cnt < 16'd220)
    $display("%0t A stt=%0h rw=%0h ele=%0h bn=%0h bcr=%b dsn=%b ok=%b bi=%0h sac=%b sacc=%b hit=%b | breq=%b ack=%b stall=%b | addr=%0h asz=%0h | pa=%0h bv=%0h sv=%b cr=%b | lv=%b lbv=%0h ld=%h expt=%b stageb=%b",
      $time, `VSEQ.state, `VSEQ.u_rw.state, `VSEQ.ele, `VSEQ.beat_no,
      `VSEQ.beat_created, `VSEQ.data_seen, `VSEQ.beat_ok_r, `VSEQ.beat_idx_r,
      `VSEQ.st_accepted, `VSEQ.st_accepted_r, `VSEQ.beat_hit,
      `VSEQ.beat_req, `VSEQ.seq_ack, `VSEQ.lsu_stall,
      `VAG.ag_addr[15:0], `VAG.vsplit_access_size,
      `VDC.dc_pa[15:0], `VDC.dc_bytes_vld[7:0], `VDC.dc_stage_vld,
      `VDC.ag_dc_create_vld,
      `VSEQ.lsu_data_vld, `VSEQ.lsu_bytes_vld, `VSEQ.lsu_data[31:0],
      `VSEQ.lsu_expt_vld, `VSEQ.stage_busy);
end

// The DC's own stage while a vector access is in it.  +RVV_DBG23
reg [15:0] dbg23_cnt;
always @(posedge clk) begin
  if (!`VSEQ.busy) dbg23_cnt <= 16'd0;
  else if (dbg23_cnt != 16'hffff) dbg23_cnt <= dbg23_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG23") && `VSEQ.busy && dbg23_cnt < 16'd60)
    $display("%0t D st=%0h reply=%b wkup=%b grant=%b | ptwv=%b ptwvd=%b pipedn=%b busy=%b stall=%b | pa=%0h bv=%0h vls=%b fls=%b size=%0h | davld=%b dabv=%0h daexpt=%b",
      $time, `VDC.dc_cur_state, `VDC.dc_reply, `VDC.dc_wakeup,
      `VDC.arb_dc_grant, `VDC.ag_ptw_vld, `VDC.ag_ptw_vld_dp,
      `VDC.dc_stage_pipedown, `VDC.dc_stage_vld, `VDC.dc_ag_stall,
      `VDC.dc_pa[15:0], `VDC.dc_bytes_vld[7:0], `VDC.dc_vls, `VDC.dc_fls,
      `VDC.dc_size[1:0], `VDC.da_inst_vld, `VDC.da_bytes_vld[7:0], `VDC.da_expt_vld);
end

// The AG's request buffer while a vector walk runs.  +RVV_DBG24
reg [15:0] dbg24_cnt;
always @(posedge clk) begin
  if (!`VSEQ.busy) dbg24_cnt <= 16'd0;
  else if (dbg24_cnt != 16'hffff) dbg24_cnt <= dbg24_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG24") && `VSEQ.busy && dbg24_cnt < 16'd90)
    $display("%0t B ele=%0h | rbv=%b pop=%b last=%b la=%b inst=%b dciv=%b stall=%b | vsb=%b vrb=%b breq=%b | bsel=%b addr=%h off=%h",
      $time, `VSEQ.ele,
      `VAG.ag_req_buffer_vld, `VAG.ag_req_buffer_pop_vld, `VAG.vsplit_last,
      `VAG.vec_last_acked, `VAG.ag_pipe_last_inst, `VAG.ag_dc_inst_vld,
      `VAG.ag_self_stall, `VAG.vsplit_busy, `VAG.vec_rb, `VAG.vlsu_beat_req,
      `VAG.ag_pipe_base_sel, `VAG.ag_addr[31:0], `VAG.ag_pipe_addr_offset[31:0]);
end

// Which side serves each vector beat's load: an in-flight fill, the cache, or
// neither.  +RVV_DBG25
reg [15:0] dbg25_cnt;
always @(posedge clk) begin
  if (!`VSEQ.busy) dbg25_cnt <= 16'd0;
  else if (dbg25_cnt != 16'hffff) dbg25_cnt <= dbg25_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG25") && `VSEQ.busy && dbg25_cnt < 16'd80)
    $display("%0t H pa=%0h a3=%b vls=%b ld=%b hit=%b miss=%b | unc=%b dvld=%b lsel=%b idx=%b | reply=%b wku=%b stg=%b | dav=%b dabv=%0h data=%h",
      $time, `VDC.dc_pa[15:0], `VDC.dc_pa[3], `VDC.dc_vls, `VDC.dc_ld_inst,
      `VDC.dc_cache_hit, `VDC.dc_cache_miss,
      `VDC.lfb_dc_uncmplt_vreg, `VDC.lfb_dc_data_vld,
      `VDC.lfb_data_sel, `VDC.lfb_dc_hit_idx,
      `VDC.dc_ld_reply, `VDC.dc_wakeup, `VDC.dc_stage_vld,
      `VDC.da_inst_vld, `VDC.da_bytes_vld[7:0], `VDC.data);
end

// The beat handshake and the fill buffer, cycle by cycle.  +RVV_DBG26
reg [15:0] dbg26_cnt;
always @(posedge clk) begin
  if (!`VSEQ.busy) dbg26_cnt <= 16'd0;
  else if (dbg26_cnt != 16'hffff) dbg26_cnt <= dbg26_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG26") && `VSEQ.busy && dbg26_cnt < 16'd90)
    $display("%0t Q ele=%0h stt=%0h breq=%b | agbreq=%b vrb=%b rbv=%b pop=%b | ent=%b wb=%b | deliv=%b bidx=%0h",
      $time, `VSEQ.ele, `VSEQ.state, `VSEQ.beat_req,
      `VAG.vlsu_beat_req, `VAG.vec_rb, `VAG.ag_req_buffer_vld,
      `VAG.ag_req_buffer_pop_vld,
      `VLFB.lfb_entry_vld, `VLFB.lfb_entry_wb_en, `VSEQ.lsu_data_vld, `VSEQ.beat_idx_r);
end

// Who owns the fill that serves a vector beat: the per-entry address bit 3, the
// entry's valid/writeback state, and the one-hot of entries that claim this
// request.  +RVV_DBG27
reg [15:0] dbg27_cnt;
always @(posedge clk) begin
  if (!`VSEQ.busy) dbg27_cnt <= 16'd0;
  else if (dbg27_cnt != 16'hffff) dbg27_cnt <= dbg27_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG27") && `VSEQ.busy && dbg27_cnt < 16'd90)
    $display("%0t R pa3=%b hit=%b vld=%b wb=%b | a3@19=%b%b%b%b%b%b%b%b a3@27=%b%b%b%b%b%b%b%b | pfb=%b dcsel=%b crtvld=%b crtpa3=%b dcpa3=%b | ldsel=%b dvld=%b data=%h",
      $time, `VDC.dc_pa[3], `VLFB.dc_hit_lfb_vreg,
      `VLFB.lfb_entry_vld, `VLFB.lfb_entry_wb_en,
      `VLFB.lfb_entry7_ldbus[19], `VLFB.lfb_entry6_ldbus[19],
      `VLFB.lfb_entry5_ldbus[19], `VLFB.lfb_entry4_ldbus[19],
      `VLFB.lfb_entry3_ldbus[19], `VLFB.lfb_entry2_ldbus[19],
      `VLFB.lfb_entry1_ldbus[19], `VLFB.lfb_entry0_ldbus[19],
      `VLFB.lfb_entry7_ldbus[27], `VLFB.lfb_entry6_ldbus[27],
      `VLFB.lfb_entry5_ldbus[27], `VLFB.lfb_entry4_ldbus[27],
      `VLFB.lfb_entry3_ldbus[27], `VLFB.lfb_entry2_ldbus[27],
      `VLFB.lfb_entry1_ldbus[27], `VLFB.lfb_entry0_ldbus[27],
      `VLFB.lfb_create_pf, `VLFB.dc_sel, `VLFB.lfb_create_vld,
      `VLFB.lfb_create_pa[3], `VDC.dc_lfb_pa[3],
      `VDC.lfb_data_sel, `VDC.lfb_dc_data_vld, `VDC.data);
end

// Cacheability and the lookup itself.  A beat that never hits the cache after
// its line has been refilled means the refill did not install the line, or the
// access is not being looked up at all.  +RVV_DBG28
reg [15:0] dbg28_cnt;
always @(posedge clk) begin
  if (!`VSEQ.busy) dbg28_cnt <= 16'd0;
  else if (dbg28_cnt != 16'hffff) dbg28_cnt <= dbg28_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG28") && `VSEQ.busy && dbg28_cnt < 16'd90)
    $display("%0t C pa=%0h ca=%b dca=%b hit_raw=%b hit=%b miss=%b dcen=%b | agca=%b reqvld=%b vls=%b | wb=%b state=%0h",
      $time, `VDC.dc_pa[15:0], `VDC.dc_ca, `VDC.ag_dc_ca, `VDC.dc_cache_hit_raw,
      `VDC.dc_cache_hit, `VDC.dc_cache_miss, `VDC.cp0_lsu_dcache_en,
      `VAG.ag_pipe_ca, `VDC.dc_req_vld, `VDC.dc_vls,
      `VLFB.lfb_entry_wb_en, `VDC.dc_cur_state);
end

// What each fill-buffer entry is waiting for, once the vector walk has handed it
// the beat.  The question this answers: an entry is valid but not asking for the
// bus -- which state is it in, and does the bus pointer ever name it?
// +RVV_DBG45
reg [15:0] dbg45_cnt;
always @(posedge clk) begin
  if ($time < 15500) dbg45_cnt <= 16'd0;
  else if (dbg45_cnt != 16'hffff) dbg45_cnt <= dbg45_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG45") && $time >= 15500 && dbg45_cnt < 16'd120 &&
      (|`VLFB.lfb_entry_vld))
    $display("%0t S bp=%0d cp=%0d pp=%0d arv=%b rdy=%b ard=%b refd=%b | st0..3=%0d%0d%0d%0d | evld=%b",
      $time, `VLFB.lfb_bus_ptr, `VLFB.lfb_create_ptr, `VLFB.lfb_pop_ptr,
      `VLFB.lfb_entry_arvalid, `VLFB.lfb_entry_bus_rdy, `VLFB.arready,
      `VLFB.lfb_entry_ref_done,
      `VLFB.x_aq_lsu_lfb_entry_0.lfb_cur_state,
      `VLFB.x_aq_lsu_lfb_entry_1.lfb_cur_state,
      `VLFB.x_aq_lsu_lfb_entry_2.lfb_cur_state,
      `VLFB.x_aq_lsu_lfb_entry_3.lfb_cur_state,
      `VLFB.lfb_entry_vld);
end

// Who the fill buffer thinks a bus response belongs to.  A refill that comes
// back is routed by the rid FIFO, so a wrong owner silently drops it and the
// entry waits in REF_1 for ever.  +RVV_DBG46
reg [15:0] dbg46_cnt;
always @(posedge clk) begin
  if (dbg46_cnt != 16'hffff && ($time >= 15500)) dbg46_cnt <= dbg46_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG46") && $time >= 15500 && dbg46_cnt < 16'd300 &&
      (`VLFB.arb_rvalid || `VLFB.rid_fifo_create_en || `VLFB.rid_fifo_pop_en ||
       (|`VLFB.bus_cmplt)))
    $display("%0t T rv=%b arbv=%b arbid=%h biuv=%b biurid=%h sel=%0d fin=%b cm=%b | bp=%0d cfp=%0d rfp=%0d fifo=%0d%0d%0d%0d%0d%0d%0d%0d | evld=%b st1=%0d",
      $time, `VLFB.rvalid, `VLFB.arb_rvalid, `VLFB.arb_rid,
      `VLFB.biu_lsu_rvalid, `VLFB.biu_lsu_rid, `VLFB.rid_sel, `VLFB.rid_final,
      `VLFB.bus_cmplt, `VLFB.lfb_bus_ptr, `VLFB.rid_fifo_create_ptr,
      `VLFB.rid_fifo_pop_ptr,
      `VLFB.rid_fifo[0], `VLFB.rid_fifo[1], `VLFB.rid_fifo[2], `VLFB.rid_fifo[3],
      `VLFB.rid_fifo[4], `VLFB.rid_fifo[5], `VLFB.rid_fifo[6], `VLFB.rid_fifo[7],
      `VLFB.lfb_entry_vld, `VLFB.x_aq_lsu_lfb_entry_1.lfb_cur_state);
end

// The three rings of the fill buffer, once the machine has stopped: an entry
// can only be served when the ring pointer names it, so a pointer that names an
// entry with nothing to do freezes the whole buffer.  +RVV_DBG47
reg [15:0] dbg47_cnt;
always @(posedge clk) begin
  if ($time < 17900000) dbg47_cnt <= 16'd0;
  else if (dbg47_cnt != 16'hffff) dbg47_cnt <= dbg47_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG47") && $time >= 17900000 && dbg47_cnt < 16'd12)
    $display("%0t U rdlp=%0d rdlreq=%b rgnt=%b rcpl=%b | bsp=%0d cp=%0d pp=%0d arv=%b | st=%0d%0d%0d%0d%0d%0d%0d%0d | evld=%b wbstall=%b",
      $time, `VLFB.lfb_rdl_ptr, `VLFB.lfb_entry_rdl_req, `VLFB.rdl_lfb_grant,
      `VLFB.rdl_lfb_cmplt, `VLFB.lfb_bus_ptr, `VLFB.lfb_create_ptr,
      `VLFB.lfb_pop_ptr, `VLFB.lfb_entry_arvalid,
      `VLFB.x_aq_lsu_lfb_entry_0.lfb_cur_state, `VLFB.x_aq_lsu_lfb_entry_1.lfb_cur_state,
      `VLFB.x_aq_lsu_lfb_entry_2.lfb_cur_state, `VLFB.x_aq_lsu_lfb_entry_3.lfb_cur_state,
      `VLFB.x_aq_lsu_lfb_entry_4.lfb_cur_state, `VLFB.x_aq_lsu_lfb_entry_5.lfb_cur_state,
      `VLFB.x_aq_lsu_lfb_entry_6.lfb_cur_state, `VLFB.x_aq_lsu_lfb_entry_7.lfb_cur_state,
      `VLFB.lfb_entry_vld, `VLFB.lfb_entry_ld_wo_stall);
end

// The three fill-buffer rings, printed whenever any of them moves.  A ring
// pointer can only serve the entry it names, so a pointer that names an entry
// with nothing to do freezes the buffer with everything else still in it.
// +RVV_DBG48
wire [36:0] dbg48_sig = 37'({`VLFB.lfb_rdl_ptr, `VLFB.lfb_bus_ptr,
                         `VLFB.lfb_create_ptr, `VLFB.lfb_pop_ptr,
                         `VLFB.lfb_entry_rdl_req, `VLFB.lfb_entry_vld,
                         `VLFB.x_aq_lsu_lfb_entry_3.lfb_cur_state,
                         `VLFB.x_aq_lsu_lfb_entry_2.lfb_cur_state,
                         `VLFB.x_aq_lsu_lfb_entry_1.lfb_cur_state});
reg [36:0] dbg48_sig_q;
reg [15:0] dbg48_cnt;
always @(posedge clk) begin
  dbg48_sig_q <= dbg48_sig;
  if (dbg48_cnt != 16'hffff) dbg48_cnt <= dbg48_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG48") && (dbg48_sig != dbg48_sig_q) &&
      dbg48_cnt < 16'hffff)
    $display("%0t V rdlp=%0d bsp=%0d cp=%0d pp=%0d rdlreq=%b rgnt=%b rcpl=%b arv=%b evld=%b st1..3=%0d%0d%0d",
      $time, `VLFB.lfb_rdl_ptr, `VLFB.lfb_bus_ptr, `VLFB.lfb_create_ptr,
      `VLFB.lfb_pop_ptr, `VLFB.lfb_entry_rdl_req, `VLFB.rdl_lfb_grant,
      `VLFB.rdl_lfb_cmplt, `VLFB.lfb_entry_arvalid, `VLFB.lfb_entry_vld,
      `VLFB.x_aq_lsu_lfb_entry_1.lfb_cur_state,
      `VLFB.x_aq_lsu_lfb_entry_2.lfb_cur_state,
      `VLFB.x_aq_lsu_lfb_entry_3.lfb_cur_state);
end

// Does a scalar store that never reaches memory get as far as the store buffer?
// Printed whenever the buffer's occupancy or the handover changes.  +RVV_DBG49
wire [22:0] dbg49_sig = 23'({`CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_stb.stb_entry_vld, `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_stb.stb_create_ptr,
                         `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_stb.stb_pop_ptr, `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_stb.lfb_stb_done,
                         `VDC.dc_stb_req, `VDC.dc_pa[11:0]});
reg [22:0] dbg49_sig_q;
always @(posedge clk) begin
  dbg49_sig_q <= dbg49_sig;
  if ($test$plusargs("RVV_DBG49") && (dbg49_sig != dbg49_sig_q))
    $display("%0t Y evld=%b cp=%0d pp=%0d dcreq=%b pa=%h lfbdone=%b full=%b idle=%b",
      $time, `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_stb.stb_entry_vld, `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_stb.stb_create_ptr, `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_stb.stb_pop_ptr,
      `VDC.dc_stb_req, `VDC.dc_pa[11:0], `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_stb.lfb_stb_done,
      `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_stb.stb_full, `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_stb.stb_xx_idle);
end

// The vector walk, one line per change: which beat it asks for, at which address,
// and whether a delivery actually arrived for that beat.  +RVV_DBG50
wire [78:0] dbg50_sig = 79'({`VSEQ.ele, `VSEQ.state, `VSEQ.beat_no, `VSEQ.lsu_data_tag,
                         `VSEQ.beat_ok_r, `VSEQ.beat_idx_r, `VSEQ.vd_r,
                         `VSEQ.store_r, `VSEQ.lsu_data_vld, `VSEQ.data_seen,
                         `VDC.dc_pa[15:0]});
reg [78:0] dbg50_q;
always @(posedge clk) begin
  dbg50_q <= dbg50_sig;
  if ($test$plusargs("RVV_DBG50") && (dbg50_sig != dbg50_q))
    $display("%0t Z st=%0d ele=%0d bp=%0d dtag=%0d ok=%b idx=%0d vd=%0d %s pa=%h dvld=%b seen=%b",
      $time, `VSEQ.state, `VSEQ.ele, `VSEQ.beat_no, `VSEQ.lsu_data_tag,
      `VSEQ.beat_ok_r, `VSEQ.beat_idx_r, `VSEQ.vd_r,
      `VSEQ.store_r ? "st" : "ld", `VDC.dc_pa[15:0], `VSEQ.lsu_data_vld,
      `VSEQ.data_seen);
end

// Why the second vector load never starts: print the whole start qualification
// every cycle of the window, not on change.  +RVV_DBG51
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG51") && $time >= 17250000 && $time <= 17620000)
    $display("%0t X sel=%b f11=%b owns=%b score=%b busy=%b req=%b | ex1inst=%h | st=%0d ele=%0d vd=%0d",
      $time, `VCORE.idu_lsu_ex1_sel, `VCORE.idu_lsu_ex1_func[11],
      `VCORE.idu_rvv_lsu_owns_ex1, `VCORE.rvv_vec_score_ok,
      `VCORE.rvv_lsu_seq_busy, `VCORE.rvv_lsu_seq_req,
      `VCORE.rvv_idu_ex1_inst, `VSEQ.state, `VSEQ.ele, `VSEQ.vd_r);
end

// Same question as +RVV_DBG51 but change-triggered, which is the pattern that has
// worked: the start qualification of every vector access, as it changes.  +RVV_DBG52
wire [30:0] dbg52_sig = 31'({`VCORE.idu_lsu_ex1_sel, `VCORE.idu_rvv_lsu_owns_ex1,
                         `VCORE.rvv_vec_score_ok, `VCORE.rvv_lsu_seq_busy,
                         `VCORE.rvv_lsu_seq_req, `VCORE.rvv_mem_inst,
                         `VCORE.rvv_idu_ex1_inst[6:0], `VSEQ.state,
                         `VSEQ.vd_r});
reg [30:0] dbg52_q;
always @(posedge clk) begin
  dbg52_q <= dbg52_sig;
  if ($test$plusargs("RVV_DBG52") && (dbg52_sig != dbg52_q))
    $display("%0t W2 sel=%b owns=%b score=%b busy=%b req=%b meminst=%b op=%h st=%0d vd=%0d",
      $time, `VCORE.idu_lsu_ex1_sel, `VCORE.idu_rvv_lsu_owns_ex1,
      `VCORE.rvv_vec_score_ok, `VCORE.rvv_lsu_seq_busy, `VCORE.rvv_lsu_seq_req,
      `VCORE.rvv_mem_inst, `VCORE.rvv_idu_ex1_inst[6:0], `VSEQ.state, `VSEQ.vd_r);
end

// Every vector instruction as it is piped down to EX1, with the EU field the
// decoder produced.  A vector load/store must carry VEC *and* LSU here, so a
// second consecutive load that arrives without them was mis-decoded upstream.
// +RVV_DBG53
`define VCTRL `VCORE.x_aq_idu_top.x_aq_idu_id_ctrl
reg [15:0] dbg53_cnt;
always @(posedge clk) begin
  if (dbg53_cnt != 16'hffff) dbg53_cnt <= dbg53_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG53") && `VCTRL.ctrl_pipedown_inst_vld &&
      dbg53_cnt < 16'd2000)
    $display("%0t V3 eu=%b ex1inst=%h | vecfull=%b lsufull=%b",
      $time, `VCTRL.ctrl_pipedown_eu_sel, `VCORE.rvv_idu_ex1_inst,
      `VCORE.vidu_idu_vec_full, `VCORE.lsu_idu_full);
end

// Both ends of the EU field at every pipedown, plus the raw vector instruction the
// ID stage registered: is the VEC-only pipedown a vector load with a wrong EU
// field, or a different instruction because the load was never piped down?
// +RVV_DBG54
`define VDP `VCORE.x_aq_idu_top.x_aq_idu_id_dp
reg [15:0] dbg54_cnt;
always @(posedge clk) begin
  if (dbg54_cnt != 16'hffff) dbg54_cnt <= dbg54_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG54") && `VCTRL.ctrl_pipedown_inst_vld &&
      dbg54_cnt < 16'd2000)
    $display("%0t V4 eupre=%b eupost=%b vecinst=%h split=%b",
      $time, `VCTRL.dp_ctrl_dis_inst_eu, `VCTRL.ctrl_dis_inst_eu,
      `VDP.ex1_vec_raw_inst, `VDP.dp_id_inst_data[`IDU_VEC_SPLIT_TYPE]);
end

// Which term of idu_lsu_ex1_sel is false while the second vector load sits in EX1.
// Everything here is the term itself, not a proxy.  +RVV_DBG55
wire [22:0] dbg55_sig = 23'({`VCTRL.ex1_eu_sel, `VCTRL.lsu_idu_full,
                         `VCTRL.rtu_idu_commit, `VCTRL.ctrl_ex1_internal_stall,
                         `VCTRL.ctrl_ex1_eu_full, `VCTRL.rvv_lsu_owns_ex1,
                         `VCTRL.idu_lsu_ex1_sel});
reg [22:0] dbg55_q;
always @(posedge clk) begin
  dbg55_q <= dbg55_sig;
  if ($test$plusargs("RVV_DBG55") && (dbg55_sig != dbg55_q))
    $display("%0t V5 eu=%b full=%b cmt=%b istall=%b eufull=%b owns=%b | lsu_sel=%b fvls=%b",
      $time, `VCTRL.ex1_eu_sel, `VCTRL.lsu_idu_full, `VCTRL.rtu_idu_commit,
      `VCTRL.ctrl_ex1_internal_stall, `VCTRL.ctrl_ex1_eu_full,
      `VCTRL.rvv_lsu_owns_ex1, `VCTRL.idu_lsu_ex1_sel,
      `VCTRL.dp_ctrl_dis_inst_func[11]);
end

// Where a beat's address comes from.  Four candidates feed it, and only one of
// them is the beat's own.  Change-triggered.  +RVV_DBG56
wire [77:0] dbg56_sig = 78'({`VAG.vlsu_beat_req, `VAG.vsplit_busy,
                         `VAG.ag_req_buffer_vld_rep2, `VAG.vsplit_first_beat,
                         `VAG.ag_pipe_addr[15:0], `VAG.ag_pipe_addr_offset[15:0],
                         `VAG.ag_pipe_src0_data[15:0],
                         `VAG.ag_req_buffer_src1_data[15:0],
                         `VAG.vsplit_start_off[15:0]});
reg [77:0] dbg56_q;
always @(posedge clk) begin
  dbg56_q <= dbg56_sig;
  if ($test$plusargs("RVV_DBG56") && (dbg56_sig != dbg56_q))
    $display("%0t A6 breq=%b vsb=%b rbv2=%b first=%b | addr=%h off=%h src0=%h bufs1=%h soff=%h",
      $time, `VAG.vlsu_beat_req, `VAG.vsplit_busy, `VAG.ag_req_buffer_vld_rep2,
      `VAG.vsplit_first_beat, `VAG.ag_pipe_addr[15:0],
      `VAG.ag_pipe_addr_offset[15:0], `VAG.ag_pipe_src0_data[15:0],
      `VAG.ag_req_buffer_src1_data[15:0], `VAG.vsplit_start_off[15:0]);
end

// The two gates beat_req depends on that nothing else prints: beat_created and the
// DC stage's tag.  Change-triggered.  +RVV_DBG57
wire [15:0] dbg57_sig = 16'({`VSEQ.busy, `VSEQ.state, `VSEQ.store_r, `VSEQ.data_seen,
                         `VSEQ.beat_created, `VSEQ.beat_no, `VSEQ.stage_busy,
                         `VSEQ.stage_tag});
reg [15:0] dbg57_q;
always @(posedge clk) begin
  dbg57_q <= dbg57_sig;
  if ($test$plusargs("RVV_DBG57") && (dbg57_sig != dbg57_q))
    $display("%0t B7 busy=%b st=%0d %s seen=%b created=%b bp=%0d | stage=%b tag=%0d mine=%b",
      $time, `VSEQ.busy, `VSEQ.state, `VSEQ.store_r ? "st" : "ld",
      `VSEQ.data_seen, `VSEQ.beat_created, `VSEQ.beat_no, `VSEQ.stage_busy,
      `VSEQ.stage_tag, `VSEQ.stage_mine);
end

// What the sequencer is looking at the cycle it starts.  The vector EX1 payload
// register (`aq_rvv_idu_ex1_pack`) advances on !ctrl_dp_ex1_stall, while the LSU
// EX1 slot is held until the access is accepted -- so the two can name different
// instructions.  Every start, plus every store-data take, with both sides.
// +RVV_DBG58
reg [15:0] dbg58_cnt;
always @(posedge clk) begin
  if (dbg58_cnt != 16'hffff) dbg58_cnt <= dbg58_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG58") && dbg58_cnt < 16'd30000) begin
    if (`VSEQ.start && (`VSEQ.state == 4'd0))
      $display("%0t S8 START inst=%h vdin=%0d store=%b sew=%0d vl=%0d vst=%0d | ex1sel=%b owns=%b raw=%h",
        $time, `VCORE.rvv_idu_ex1_inst, `VCORE.rvv_idu_ex1_inst[11:7],
        `VCORE.rvv_lsu_seq_store, `VCORE.cp0_idu_vsew, `VCORE.cp0_idu_vl,
        `VCORE.cp0_idu_vstart, `VCORE.idu_lsu_ex1_sel,
        `VCORE.idu_rvv_lsu_owns_ex1, `VDP.ex1_vec_raw_inst);
    if (`VSEQ.st_vld && `VCORE.rvv_seq_data_taken)
      $display("%0t S8 TAKE  vd_r=%0d data=%h bytes=%b beat=%0d dcpa=%h inst=%h",
        $time, `VSEQ.vd_r, `VSEQ.pres_data, `VSEQ.st_bytes, `VSEQ.beat_no,
        `VDC.dc_pa, `VCORE.rvv_idu_ex1_inst);
    // store_accepted: the STB took this beat's request (dc_stb_req & dc_vls)
    if (`VCORE.rvv_seq_st_accepted)
      $display("%0t S8 ACCEPT beat=%0d dcpa=%h",
        $time, `VSEQ.beat_no, `VDC.dc_pa);
    // the load side: what came back and which beat it names
    if (`VSEQ.lsu_data_vld && !`VSEQ.lsu_data_vld_q)
      $display("%0t S8 DELIV data=%h bytes=%b tag=%0d vd_r=%0d beat=%0d",
        $time, `VSEQ.lsu_data, `VSEQ.lsu_bytes_vld, `VSEQ.lsu_data_tag,
        `VSEQ.vd_r, `VSEQ.beat_no);
  end
end


// What the DC hands to the STB for a vector store, and when.  The data take is
// printed by +RVV_DBG58 with the store's own pa; this is the other end of the
// same beat, so an address that changes in between is visible.  +RVV_DBG59
reg [15:0] dbg59_cnt;
wire [68:0] dbg59_sig = 69'({`VDC.dc_stb_req, `VDC.dc_stb_data, `VDC.dc_stb_pa[15:0],
                          `VDC.dc_stb_bytes_vld, `VDC.dc_stb_data_shift});
reg [68:0] dbg59_q;
always @(posedge clk) begin
  dbg59_q <= dbg59_sig;
  if (dbg59_cnt != 16'hffff) dbg59_cnt <= dbg59_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG59") && dbg59_cnt < 16'd2000 &&
      (dbg59_sig != dbg59_q))
    $display("%0t S9 STB req=%b pa=%h data=%h bytes=%b shift=%0d | dcpa=%h stagev=%b vfls=%b wdv=%b",
      $time, `VDC.dc_stb_req, `VDC.dc_stb_pa[15:0], `VDC.dc_stb_data,
      `VDC.dc_stb_bytes_vld, `VDC.dc_stb_data_shift,
      `VDC.dc_pa[15:0], `VDC.dc_stage_vld, `VDC.dc_vfls, `VDC.dc_wdata_vld);
end


// The creation of a vector access's request-buffer entry, at the cycle the
// sequencer starts the walk.  +RVV_DBG60
reg [15:0] dbg60_cnt;
always @(posedge clk) begin
  if (dbg60_cnt != 16'hffff) dbg60_cnt <= dbg60_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG60") && (`VAG.ag_vsplit_start || `VAG.ag_req_buffer_create_vld)
      && dbg60_cnt < 16'd2000)
    $display("%0t C0 vsstart=%b create=%b rbv=%b vsb=%b fin1=%b dp=%b instvld=%b src0=%h func=%h addr=%h",
      $time, `VAG.ag_vsplit_start, `VAG.ag_req_buffer_create_vld,
      `VAG.ag_req_buffer_vld, `VAG.vsplit_busy, `VAG.vsplit_finish_once,
      `VAG.ag_dp_sel, `VAG.ag_inst_vld, `VAG.ag_src0_data, `VAG.ag_func,
      `VAG.ag_pipe_addr[15:0]);
end


// Why a vector load's beat never replies: every term of dc_ld_reply for the
// access in the DC stage, per cycle, in the window where the second beat of the
// second vle32.v sits and never returns.  +RVV_DBG61
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG61") && $time >= 17300000 && $time <= 20000000 &&
      `VDC.dc_stage_vld)
    $display("%0t R1 pa=%h vls=%b vfls=%b cachehit=%b miss=%b reply=%b | lfb full=%b hitidx=%b uncvreg=%b datavld=%b | stb hit=%b notrdy=%b part=%b | vb=%b expt=%b",
      $time, `VDC.dc_pa[15:0], `VDC.dc_vls, `VDC.dc_vfls, `VDC.dc_cache_hit,
      `VDC.dc_cache_miss, `VDC.dc_ld_reply,
      `VDC.lfb_dc_full, `VDC.lfb_dc_hit_idx, `VDC.lfb_dc_uncmplt_vreg,
      `VDC.lfb_dc_data_vld, `VDC.stb_dc_hit_idx, `VDC.stb_dc_hit_not_ready,
      `VDC.stb_dc_multi_or_part_hit, `VDC.vb_dc_hit_idx, `VDC.dc_expt_vld);
end


// The store's walk waits in S_WAITENG for the vector engine to go idle and the
// engine never does.  Per-cycle, both ends of that handshake.  +RVV_DBG62
// A $time window prints nothing in this tb (the plusarg-gated windows of
// +RVV_DBG47/51 were silent for the same reason), so the window here is
// "the first cycles the sequencer spends in S_WAITENG".
reg [9:0] dbg62_cnt;
always @(posedge clk) begin
  if (`VSEQ.state == 4'd5) begin
    if (dbg62_cnt != 10'h3ff) dbg62_cnt <= dbg62_cnt + 10'd1;
    if ($test$plusargs("RVV_DBG62") && dbg62_cnt < 10'd400)
      $display("%0t W6 n=%0d engidle=%b ubusy=%b membusy=%b instready=%b | iss=%b ready=%b lsusel=%b istall=%b commit=%b ex1inst=%h",
        $time, dbg62_cnt, `VSEQ.eng_idle, `VCORE.rvv_unit_busy,
        `VCORE.rvv_mem_busy, `VCORE.rvv_unit_inst_ready, `VCORE.idu_rvv_issue,
        `VCORE.idu_rvv_ready, `VCORE.idu_lsu_ex1_sel, `VCTRL.ctrl_ex1_internal_stall,
        `VCTRL.rtu_idu_commit, `VCORE.rvv_idu_ex1_inst);
  end
end


// Every access the DC hands to DA, and the terms that decide whether it is
// replayed: the vector load reply has no ack, so a replay shows up here as an
// extra presentation.  +RVV_DBG63
wire [39:0] dbg63_sig = 40'({`VDC.da_inst_vld, `VDC.dc_da_data_vld, `VDC.dc_stage_vld,
                         `VDC.lfb_dc_uncmplt_vreg, `VDC.dc_vls, `VDC.dc_ld_reply,
                         `VDC.dc_vlsu_stage_tag, `VDC.dc_vlsu_beat_tag,
                         `VDC.dc_pa[15:0]});
reg [39:0] dbg63_q;
reg [15:0] dbg63_cnt;
always @(posedge clk) begin
  dbg63_q <= dbg63_sig;
  if (dbg63_cnt != 16'hffff) dbg63_cnt <= dbg63_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG63") && (dbg63_sig != dbg63_q) && dbg63_cnt < 16'd30000)
    $display("%0t D3 davld=%b dcda=%b stage=%b uncvreg=%b vls=%b ldreply=%b | stag=%0d btag=%0d pa=%h",
      $time, `VDC.da_inst_vld, `VDC.dc_da_data_vld, `VDC.dc_stage_vld,
      `VDC.lfb_dc_uncmplt_vreg, `VDC.dc_vls, `VDC.dc_ld_reply,
      `VDC.dc_vlsu_stage_tag, `VDC.dc_vlsu_beat_tag, `VDC.dc_pa[15:0]);
end


// What the DC hands to DA for a vector load, at the transfer itself: the raw
// data, the aligned doubleword, the packed element layout, and the shift the
// alignment used.  A vector load's data path is data -> data_align (rotate) ->
// data_align_vls_ext (element packing) -> dc_da_data.  +RVV_DBG64
reg [15:0] dbg64_cnt;
always @(posedge clk) begin
  if (dbg64_cnt != 16'hffff) dbg64_cnt <= dbg64_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG64") && dbg64_cnt < 16'd30000 &&
      `VDC.dc_da_data_vld && `VDC.dc_da_vls)
    $display("%0t D4 pa=%h data=%h align=%h dada=%h shift=%0d esz=%0d dsh=%0d stag=%0d btag=%0d",
      $time, `VDC.dc_pa[15:0], `VDC.data, `VDC.data_align, `VDC.dc_da_data,
      `VDC.data_shift, `VDC.element_size, `VDC.dc_vlsu_data_shift,
      `VDC.dc_vlsu_stage_tag, `VDC.dc_vlsu_beat_tag);
  // ... and where `data` came from: the byte-mask merge of a one-cycle-old copy
  // of dc_data (mb_data), or the live bus.
  if ($test$plusargs("RVV_DBG65") && dbg64_cnt < 16'd30000 &&
      `VDC.dc_da_data_vld && `VDC.dc_da_vls)
    $display("%0t D5 pa=%h dcbus=%h mb=%h mbmask=%b mbvld=%b sel=%b | split2=%b lfbsplit2=%b vfls=%b dshift=%0d rshift=%0d",
      $time, `VDC.dc_pa[15:0], `VDC.dc_data, `VDC.mb_data, `VDC.mb_bytes_vld,
      `VDC.mb_vld, `VDC.lfb_data_sel, `VDC.dc_split_second,
      `VDC.lfb_dc_split_second, `VDC.vfls, `VDC.dc_data_shift,
      `VDC.dc_rdata_shift);
end


// Why a vector request-buffer entry that has finished its walk never pops:
// every term of the pop condition, as it changes.  +RVV_DBG67
wire [12:0] dbg67_sig = {`VAG.ag_req_buffer_vld, `VAG.ag_stall, `VAG.dc_ag_stall,
                         `VAG.ag_self_stall, `VAG.dt_fsm_idle, `VAG.dt_cmplt_ready,
                         `VAG.vec_acc_vld, `VAG.vec_last_acked, `VAG.vsplit_done,
                         `VAG.vsplit_busy, `VAG.ag_pipe_last_inst, `VAG.vec_pop_ok,
                         `VAG.ag_req_buffer_pop_vld};
reg [12:0] dbg67_q;
reg [15:0] dbg67_cnt;
always @(posedge clk) begin
  dbg67_q <= dbg67_sig;
  if (dbg67_cnt != 16'hffff) dbg67_cnt <= dbg67_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG67") && (dbg67_sig != dbg67_q) && dbg67_cnt < 16'd30000)
    $display("%0t P7 rbv=%b stall=%b dcst=%b self=%b | dtidle=%b dtcmpl=%b | vacc=%b lastack=%b done=%b vsb=%b lastinst=%b popok=%b pop=%b",
      $time, `VAG.ag_req_buffer_vld, `VAG.ag_stall, `VAG.dc_ag_stall,
      `VAG.ag_self_stall, `VAG.dt_fsm_idle, `VAG.dt_cmplt_ready,
      `VAG.vec_acc_vld, `VAG.vec_last_acked, `VAG.vsplit_done, `VAG.vsplit_busy,
      `VAG.ag_pipe_last_inst, `VAG.vec_pop_ok, `VAG.ag_req_buffer_pop_vld);
end


// The retirement side of a vector memory access: who is still busy and who is
// waiting for whom, as it changes.  +RVV_DBG68
wire [13:0] dbg68_sig = {`VCORE.rvv_mem_done, `VCORE.rvv_lsu_seq_done,
                         `VCORE.rvv_mem_busy, `VCORE.rvv_unit_busy,
                         `VCORE.rvv_rtu_cmplt, `VCORE.rvv_rtu_no_op,
                         `VCTRL.rtu_idu_commit, `VCORE.idu_lsu_ex1_sel,
                         `VCORE.idu_rvv_lsu_owns_ex1, `VCORE.lsu_idu_full,
                         `VCORE.rvv_vec_score_ok, `VCTRL.ctrl_ex1_internal_stall,
                         `VCTRL.ctrl_ex1_eu_full, `VCORE.rvv_rtu_expt_vld};
reg [13:0] dbg68_q;
reg [15:0] dbg68_cnt;
always @(posedge clk) begin
  dbg68_q <= dbg68_sig;
  if (dbg68_cnt != 16'hffff) dbg68_cnt <= dbg68_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG68") && (dbg68_sig != dbg68_q) && dbg68_cnt < 16'd30000)
    $display("%0t P8 done=%b seqdone=%b membusy=%b ubusy=%b cmplt=%b noop=%b | commit=%b lsusel=%b owns=%b lsufull=%b score=%b istall=%b eufull=%b expt=%b",
      $time, `VCORE.rvv_mem_done, `VCORE.rvv_lsu_seq_done, `VCORE.rvv_mem_busy,
      `VCORE.rvv_unit_busy, `VCORE.rvv_rtu_cmplt, `VCORE.rvv_rtu_no_op,
      `VCTRL.rtu_idu_commit, `VCORE.idu_lsu_ex1_sel, `VCORE.idu_rvv_lsu_owns_ex1,
      `VCORE.lsu_idu_full, `VCORE.rvv_vec_score_ok,
      `VCTRL.ctrl_ex1_internal_stall, `VCTRL.ctrl_ex1_eu_full, `VCORE.rvv_rtu_expt_vld);
end


// Which term of the AG's own stall is holding the pipe: the five that make
// ag_self_stall, as they change.  +RVV_DBG70
wire [12:0] dbg70_sig = 13'({`VAG.ag_pipe_tlb_miss, `VAG.mcic_ag_stall, `VAG.dt_stall,
                         `VAG.vsplit_stall, `VAG.ag_dcache_grnt, `VAG.ag_pipe_ca,
                         `VAG.target_ca_ff, `VAG.ag_pipe_inst_vld,
                         `VAG.ag_pipe_addr[15:0], `VAG.ag_self_stall});
reg [12:0] dbg70_q;
reg [15:0] dbg70_cnt;
always @(posedge clk) begin
  dbg70_q <= dbg70_sig;
  if (dbg70_cnt != 16'hffff) dbg70_cnt <= dbg70_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG70") && (dbg70_sig != dbg70_q) && dbg70_cnt < 16'd30000)
    $display("%0t P0 tlbmiss=%b mcic=%b dt=%b vsplit=%b grnt=%b ca=%b cafe=%b | instvld=%b addr=%h self=%b",
      $time, `VAG.ag_pipe_tlb_miss, `VAG.mcic_ag_stall, `VAG.dt_stall,
      `VAG.vsplit_stall, `VAG.ag_dcache_grnt, `VAG.ag_pipe_ca,
      `VAG.target_ca_ff, `VAG.ag_pipe_inst_vld, `VAG.ag_pipe_addr[15:0],
      `VAG.ag_self_stall);
end


// The IDU's ex1 stall, term by term, plus the two wires that make its internal
// half: a branch entry waiting for an operand, and the AG's request buffer.
// +RVV_DBG71
wire [9:0] dbg71_sig = {`VCORE.iu_idu_bju_global_full, `VCORE.lsu_idu_global_full,
                         `VCTRL.ctrl_ex1_internal_stall, `VCTRL.ctrl_ex1_issue_stall,
                         `VCTRL.ctrl_ex1_eu_full, `VCORE.idu_lsu_ex1_sel,
                         `VAG.ag_req_buffer_vld, `VAG.vsplit_busy,
                         `VAG.vec_acc_vld, `VAG.ag_req_buffer_pop_vld};
reg [9:0] dbg71_q;
reg [15:0] dbg71_cnt;
always @(posedge clk) begin
  dbg71_q <= dbg71_sig;
  if (dbg71_cnt != 16'hffff) dbg71_cnt <= dbg71_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG71") && (dbg71_sig != dbg71_q) && dbg71_cnt < 16'd30000)
    $display("%0t P6 bjug=%b lsug=%b istall=%b ist=%b eufull=%b lsusel=%b | rbv=%b vsb=%b vacc=%b pop=%b",
      $time, `VCORE.iu_idu_bju_global_full, `VCORE.lsu_idu_global_full,
      `VCTRL.ctrl_ex1_internal_stall, `VCTRL.ctrl_ex1_issue_stall,
      `VCTRL.ctrl_ex1_eu_full, `VCORE.idu_lsu_ex1_sel,
      `VAG.ag_req_buffer_vld, `VAG.vsplit_busy, `VAG.vec_acc_vld,
      `VAG.ag_req_buffer_pop_vld);
end


// What the data cache is being asked for, and which term of dc_ld_reply is
// holding the answer back.  +RVV_DBG72
wire [42:0] dbg72_sig = {`VDC.ag_dc_inst_vld, `VDC.ag_dc_inst_vld_dp,
                         `VDC.ag_dc_addr[15:0], `VDC.ag_dc_inst_pc[11:0],
                         `VDC.dc_ld_reply, `VDC.dc_cache_hit, `VDC.dc_cache_miss,
                         `VDC.dc_vls, `VDC.lfb_dc_full, `VDC.lfb_dc_hit_idx,
                         `VDC.lfb_dc_hit_preg, `VDC.lfb_dc_data_vld,
                         `VDC.lfb_dc_uncmplt_vreg, `VDC.stb_dc_hit_idx,
                         `VDC.stb_dc_hit_not_ready, `VDC.stb_dc_multi_or_part_hit,
                         `VLFB.lfb_xx_idle};
reg [42:0] dbg72_q;
reg [15:0] dbg72_cnt;
always @(posedge clk) begin
  dbg72_q <= dbg72_sig;
  if (dbg72_cnt != 16'hffff) dbg72_cnt <= dbg72_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG72") && (dbg72_sig != dbg72_q) && dbg72_cnt < 16'd30000)
    $display("%0t P9 vld=%b dp=%b addr=%h pc=%h rp=%b hit=%b miss=%b vls=%b | lfbfull=%b lfbidx=%b preg=%b lfbdat=%b unc=%b stbidx=%b stbntrdy=%b stbpart=%b lfbidle=%b",
      $time, `VDC.ag_dc_inst_vld, `VDC.ag_dc_inst_vld_dp, `VDC.ag_dc_addr[15:0],
      `VDC.ag_dc_inst_pc[11:0], `VDC.dc_ld_reply, `VDC.dc_cache_hit,
      `VDC.dc_cache_miss, `VDC.dc_vls, `VDC.lfb_dc_full, `VDC.lfb_dc_hit_idx,
      `VDC.lfb_dc_hit_preg, `VDC.lfb_dc_data_vld, `VDC.lfb_dc_uncmplt_vreg,
      `VDC.stb_dc_hit_idx, `VDC.stb_dc_hit_not_ready,
      `VDC.stb_dc_multi_or_part_hit, `VLFB.lfb_xx_idle);
end


// Who committed last, and did the cache take the access.  A scalar load that
// the AG presents and the cache never accepts retires with no data, which is
// what a wait-for-operand branch behind it looks like from the IDU side.
// +RVV_DBG73
wire [26:0] dbg73_sig = {`VCORE.rtu_hpcp_retire_inst_vld, `VCORE.rtu_hpcp_retire_pc[15:0],
                         `VDC.dc_inst_vld, `VDC.ag_dc_create_vld,
                         `VAG.ag_dc_inst_vld_dp, `VAG.ag_pipe_dp_sel,
                         `VAG.ag_req_buffer_vld,
                         `VSTB.stb_xx_idle, `VSTB.stb_entry_vld[3:0]};
reg [26:0] dbg73_q;
reg [15:0] dbg73_cnt;
always @(posedge clk) begin
  dbg73_q <= dbg73_sig;
  if (dbg73_cnt != 16'hffff) dbg73_cnt <= dbg73_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG73") && (dbg73_sig != dbg73_q) && dbg73_cnt < 16'd30000)
    $display("%0t P3 retire=%b pc=%h | dcinst=%b create=%b | agdp=%b pdp=%b rbv=%b | stbidle=%b stbvld=%b",
      $time, `VCORE.rtu_hpcp_retire_inst_vld, `VCORE.rtu_hpcp_retire_pc[15:0],
      `VDC.dc_inst_vld, `VDC.ag_dc_create_vld, `VAG.ag_dc_inst_vld_dp,
      `VAG.ag_pipe_dp_sel, `VAG.ag_req_buffer_vld, `VSTB.stb_xx_idle,
      `VSTB.stb_entry_vld[3:0]);
end


// The AG's function bits for the access in the pipe, and the cache's decoded
// load/store from the same bits.  +RVV_DBG74
wire [31:0] dbg74_sig = 32'({`VDC.ag_dc_create_vld, `VDC.ag_dc_addr[15:0],
                         `VDC.dc_func[3:0], `VDC.dc_ld_inst, `VDC.dc_st_inst,
                         `VDC.dc_vls, `VDC.dc_bytes_vld,
                         `VAG.ag_dc_func[6:0], `VAG.ag_inst_store});
reg [31:0] dbg74_q;
reg [15:0] dbg74_cnt;
always @(posedge clk) begin
  dbg74_q <= dbg74_sig;
  if (dbg74_cnt != 16'hffff) dbg74_cnt <= dbg74_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG74") && (dbg74_sig != dbg74_q) && dbg74_cnt < 16'd30000)
    $display("%0t PA create=%b pa=%h func=%h ld=%b st=%b vls=%b be=%h | agfunc=%h agst=%b",
      $time, `VDC.ag_dc_create_vld, `VDC.ag_dc_addr[15:0], `VDC.dc_func[3:0],
      `VDC.dc_ld_inst, `VDC.dc_st_inst, `VDC.dc_vls, `VDC.dc_bytes_vld,
      `VAG.ag_dc_func[6:0], `VAG.ag_inst_store);
end


// The IDU-to-AG handshake, cycle by cycle, from the moment the scalar read-back
// starts to the moment the core stops.  +RVV_DBG75
reg        dbg75_on;
reg [7:0]  dbg75_n;
always @(posedge clk) begin
  if (!dbg75_on) begin
    if ($test$plusargs("RVV_DBG75")
        && ((`VAG.ag_pipe_addr[15:0] == 16'h2000 && `VAG.ag_pipe_inst_vld)
            || `VCORE.iu_idu_bju_global_full)) begin
      dbg75_on <= 1'b1;
      dbg75_n  <= 8'd0;
    end
  end else if (dbg75_n != 8'hff) begin
    dbg75_n <= dbg75_n + 8'd1;
    $display("%0t P5 sel=%b dp=%b gck=%b | psel=%b pdp=%b piv=%b addr=%h | dcinst=%b create=%b | st=%b bjug=%b lsug=%b stbidle=%b",
      $time, `VAG.idu_lsu_ex1_sel, `VAG.idu_lsu_ex1_dp_sel, `VAG.idu_lsu_ex1_gateclk_sel,
      `VAG.ag_pipe_sel, `VAG.ag_pipe_dp_sel, `VAG.ag_pipe_inst_vld, `VAG.ag_pipe_addr[15:0],
      `VDC.dc_inst_vld, `VDC.ag_dc_create_vld, `VAG.ag_stall,
      `VCORE.iu_idu_bju_global_full, `VCORE.lsu_idu_global_full, `VSTB.stb_xx_idle);
  end
end


// The cp0 fence FSM against the vector store's last beat.  State 1 is FNC_FENC,
// the state in which cp0 waits for lsu_cp0_fence_ack.  +RVV_DBG76
reg [63:0] dbg76_last_create;
reg [2:0]  dbg76_fs_q;
reg [15:0] dbg76_cnt;
initial begin
  dbg76_last_create = 64'd0;
  dbg76_fs_q        = 3'b0;
  dbg76_cnt         = 16'd0;
end
always @(posedge clk) begin
  if (`VDC.ag_dc_create_vld)
    dbg76_last_create <= $time;
  dbg76_fs_q <= `VCORE.x_aq_cp0_top.fence_top_cur_state;
  if ($test$plusargs("RVV_DBG76")
      && `VCORE.x_aq_cp0_top.fence_top_cur_state != dbg76_fs_q
      && dbg76_cnt != 16'hffff) begin
    dbg76_cnt = dbg76_cnt + 16'd1;
    $display("%0t P4 fence_fsm=%0d (from %0d) last_vls_create=%0t delta_cycles=%0d | quiet=%b ack=%b rbv=%b acc=%b vsb=%b seqbusy=%b pend=%b",
      $time, `VCORE.x_aq_cp0_top.fence_top_cur_state, dbg76_fs_q, dbg76_last_create,
      ($time - dbg76_last_create) / 1000,
      `VCORE.x_aq_lsu_top.lsu_fence_quiet, `VCORE.lsu_cp0_fence_ack,
      `VAG.ag_req_buffer_vld, `VAG.vec_acc_vld, `VAG.vsplit_busy,
      `VCORE.rvv_lsu_seq_busy, `VCORE.rvv_lsu_seq_pend);
  end
end


// The fail block, instruction by instruction.  +RVV_DBG77
reg        dbg77_on;
reg [15:0] dbg77_cnt;
wire [46:0] dbg77_sig = {`VCORE.idu_iu_ex1_alu_sel, `VCORE.idu_lsu_ex1_sel,
                         `VCORE.rtu_hpcp_retire_pc[11:0],
                         `VAG.ag_pipe_addr[15:0], `VDC.ag_dc_create_vld,
                         `VDC.ag_dc_st_data[7:0], `VAG.ag_pipe_src2_data[7:0]};
reg [46:0] dbg77_q;
initial begin
  dbg77_on  = 1'b0;
  dbg77_cnt = 16'd0;
end
always @(posedge clk) begin
  if (!dbg77_on && `VCORE.rtu_hpcp_retire_pc[11:0] >= 12'h0dc)
    dbg77_on <= 1'b1;
  dbg77_q <= dbg77_sig;
  if ($test$plusargs("RVV_DBG77") && dbg77_on && dbg77_sig != dbg77_q
      && dbg77_cnt != 16'hffff) begin
    dbg77_cnt = dbg77_cnt + 16'd1;
    $display("%0t P2 iu=%b lsu=%b pc=%h | addr=%h create=%b std=%h src2=%h",
      $time, `VCORE.idu_iu_ex1_alu_sel, `VCORE.idu_lsu_ex1_sel,
      `VCORE.rtu_hpcp_retire_pc[11:0], `VAG.ag_pipe_addr[15:0],
      `VDC.ag_dc_create_vld, `VDC.ag_dc_st_data[7:0], `VAG.ag_pipe_src2_data[7:0]);
  end
end


// Every changeflow target the RTU hands the IFU.  +RVV_DBG78
wire [16:0] dbg78_sig = {`VCORE.rtu_yy_xx_flush, `VCORE.rtu_ifu_chgflw_pc[15:0]};
reg [16:0] dbg78_q;
reg [15:0] dbg78_cnt;
initial dbg78_cnt = 16'd0;
always @(posedge clk) begin
  dbg78_q <= dbg78_sig;
  if ($test$plusargs("RVV_DBG78") && dbg78_sig != dbg78_q && dbg78_cnt != 16'hffff) begin
    dbg78_cnt = dbg78_cnt + 16'd1;
    $display("%0t P1 chgflw_pc=%h flush=%b", $time,
      `VCORE.rtu_ifu_chgflw_pc[15:0], `VCORE.rtu_yy_xx_flush);
  end
end


// Core-level vector-memory arming state and the vl the LSU is told.  +RVV_DBG80
wire [16:0] dbg80_sig = 17'({`VCORE.rvv_mem_via_lsu, `VCORE.rvv_lsu_seq_busy,
                         `VCORE.rvv_lsu_seq_pend, `VSEQ.busy, `VSEQ.state,
                         `VCORE.cp0_idu_vl, `VCORE.cp0_idu_vsew});
reg  [16:0] dbg80_q;
reg  [15:0] dbg80_cnt;
reg         dbg80_on;
initial begin
  dbg80_cnt = 16'd0;
  dbg80_on  = 1'b0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0060)
    dbg80_on <= 1'b1;
  dbg80_q <= dbg80_sig;
  if ($test$plusargs("RVV_DBG80") && dbg80_on && dbg80_sig != dbg80_q
      && dbg80_cnt != 16'hffff) begin
    dbg80_cnt = dbg80_cnt + 16'd1;
    $display("%0t P4 via=%b seqbusy=%b seqpend=%b vb=%b vst=%0d vl=%0d sew=%0d",
      $time, `VCORE.rvv_mem_via_lsu, `VCORE.rvv_lsu_seq_busy,
      `VCORE.rvv_lsu_seq_pend, `VSEQ.busy, `VSEQ.state,
      `VCORE.cp0_idu_vl, `VCORE.cp0_idu_vsew);
  end
end



// Retiring PC as the trigger, the branch unit's target beside it.  +RVV_DBG81
reg  [15:0] dbg81_pc_q;
reg  [15:0] dbg81_cnt;
reg         dbg81_on;
initial begin
  dbg81_pc_q = 16'hffff;
  dbg81_cnt  = 16'd0;
  dbg81_on   = 1'b0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0020)
    dbg81_on <= 1'b1;
  dbg81_pc_q <= `VCORE.rtu_hpcp_retire_pc[15:0];
  if ($test$plusargs("RVV_DBG81") && dbg81_on
      && `VCORE.rtu_hpcp_retire_pc[15:0] != dbg81_pc_q
      && dbg81_cnt != 16'hffff) begin
    dbg81_cnt = dbg81_cnt + 16'd1;
    $display("%0t P5 ret=%h tarvld=%b tar=%h chg=%b chgpc=%h", $time,
      `VCORE.rtu_hpcp_retire_pc[15:0], `VCORE.iu_ifu_tar_pc_vld,
      `VCORE.iu_ifu_tar_pc[15:0], `VCORE.rtu_ifu_chgflw_vld,
      `VCORE.rtu_ifu_chgflw_pc[15:0]);
  end
end


// One line per cycle across the taken branch.  +RVV_DBG82
reg        dbg82_armed;
reg [15:0] dbg82_n;
initial begin
  dbg82_armed = 1'b0;
  dbg82_n     = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0050)
    dbg82_armed <= 1'b1;
  if ($test$plusargs("RVV_DBG82") && dbg82_armed && dbg82_n != 16'd2000) begin
    dbg82_n = dbg82_n + 16'd1;
    $display("%0t P6 n=%0d ret=%h fl=%b chgv=%b chgp=%h tarv=%b tar=%h ifc=%b ifp=%h",
      $time, dbg82_n, `VCORE.rtu_hpcp_retire_pc[15:0], `VCORE.rtu_yy_xx_flush,
      `VCORE.rtu_ifu_chgflw_vld, `VCORE.rtu_ifu_chgflw_pc[15:0],
      `VCORE.iu_ifu_tar_pc_vld, `VCORE.iu_ifu_tar_pc[15:0],
      `VCORE.ifu_iu_chgflw_vld, `VCORE.ifu_iu_chgflw_pc[15:0]);
  end
end


// Instruction words handed from the IFU to the decoder, across the taken branch.  +RVV_DBG83
reg        dbg83_armed;
reg [15:0] dbg83_n;
initial begin
  dbg83_armed = 1'b0;
  dbg83_n     = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0070
      && `VCORE.rtu_hpcp_retire_pc[15:0] <= 16'h007c)
    dbg83_armed <= 1'b1;
  if ($test$plusargs("RVV_DBG83") && dbg83_armed && `VCORE.ifu_idu_id_inst_vld
      && dbg83_n != 16'd400) begin
    dbg83_n = dbg83_n + 16'd1;
    $display("%0t P7 n=%0d inst=%h ret=%h bht=%b", $time, dbg83_n,
      `VCORE.ifu_idu_id_inst, `VCORE.rtu_hpcp_retire_pc[15:0],
      `VCORE.ifu_idu_id_bht_pred);
  end
end


// The IU's PC counter per cycle across the vector store and the branch.  +RVV_DBG84
reg        dbg84_armed;
reg [15:0] dbg84_n;
initial begin
  dbg84_armed = 1'b0;
  dbg84_n     = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0090)
    dbg84_armed <= 1'b1;
  if ($test$plusargs("RVV_DBG84") && dbg84_armed && dbg84_n != 16'd800) begin
    dbg84_n = dbg84_n + 16'd1;
    $display("%0t P8 n=%0d pc=%h inst=%h cmp=%b spl=%b fl=%b ret=%h",
      $time, dbg84_n,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_pcgen_pc[15:0],
      `VCORE.ifu_idu_id_inst,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.rtu_iu_ex1_cmplt,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.rtu_iu_ex1_inst_split,
      `VCORE.rtu_yy_xx_flush, `VCORE.rtu_hpcp_retire_pc[15:0]);
  end
end


// The vec-mem handover window and the EX1 completion fabric, per cycle,
// across the vector access's release.  +RVV_DBG92.  Fields: pc (the bju
// counter), win/arr (the bju's arrival window and its core-fed input),
// pend/busy/bq/hov/st (the seq's handover terms and state), ent (a resident
// bju entry), cmp/dp/len/spl (the rtu->iu fold bus), src (the rtu casez arm
// dp_cmplt_source[6:0]), ilen (the live IDU packet len at the bju),
// lcmp/lfor (the LSU's cmplt and for_pcgen), vcmp (the post-arb vec pulse),
// acmp/mcmp/dcmp/bcmp (the IU's own pulses), agc/agl/agbv (the AG pipe's
// cmplt_dp/inst_len and its request buffer).
reg        dbg92_armed;
reg [15:0] dbg92_n;
initial begin
  dbg92_armed = 1'b0;
  dbg92_n     = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0090)
    dbg92_armed <= 1'b1;
  if ($test$plusargs("RVV_DBG92") && dbg92_armed && dbg92_n != 16'd800) begin
    dbg92_n = dbg92_n + 16'd1;
    $display("%0t P92 n=%0d pc=%h win=%b arr=%b pend=%b busy=%b bq=%b hov=%b st=%h ent=%b cmp=%b dp=%b len=%b spl=%b src=%b ilen=%b lcmp=%b lfor=%b vcmp=%b acmp=%b mcmp=%b dcmp=%b bcmp=%b agc=%b agl=%b agbv=%b",
      $time, dbg92_n,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_pcgen_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.rvv_lsu_arrival_win,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.rvv_lsu_ex1_arrival,
      `VCORE.rvv_lsu_seq_pend,
      `VCORE.rvv_lsu_seq_busy,
      `VCORE.x_aq_rvv_lsu_seq.busy_q,
      `VCORE.rvv_lsu_seq_handover,
      `VCORE.x_aq_rvv_lsu_seq.state[2:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_entry_vld,
      `VCORE.rtu_iu_ex1_cmplt,
      `VCORE.rtu_iu_ex1_cmplt_dp,
      `VCORE.rtu_iu_ex1_inst_len,
      `VCORE.rtu_iu_ex1_inst_split,
      `VCORE.x_aq_rtu_top.x_aq_rtu_dp.dp_cmplt_source[6:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.idu_iu_ex1_inst_len,
      `VCORE.lsu_rtu_ex1_cmplt,
      `VCORE.lsu_rtu_ex1_cmplt_for_pcgen,
      `VCORE.vpu_rtu_ex1_cmplt,
      `VCORE.iu_rtu_ex1_alu_cmplt,
      `VCORE.iu_rtu_ex1_mul_cmplt,
      `VCORE.iu_rtu_ex1_div_cmplt,
      `VCORE.iu_rtu_ex1_bju_cmplt,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.ag_pipe_cmplt_dp,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.ag_pipe_inst_len,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.ag_req_buffer_vld);
  end
end


// The trap-ack fabric: mepc's CSR value, its write pulse, its source
// (dp_ex2_cur_pc, the retire pipedown of the bju counter), the retire trap
// request, and the IFU changeflow (redirect) bus.  +RVV_DBG93.
reg        dbg93_armed;
reg [15:0] dbg93_n;
initial begin
  dbg93_armed = 1'b0;
  dbg93_n     = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0090)
    dbg93_armed <= 1'b1;
  if ($test$plusargs("RVV_DBG93") && dbg93_armed && dbg93_n != 16'd800) begin
    dbg93_n = dbg93_n + 16'd1;
    $display("%0t P93 n=%0d pc=%h mepc=%h expt=%b e2pc=%h trapv=%b chg=%b chgpc=%h",
      $time, dbg93_n,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_pcgen_pc[15:0],
      `VCORE.x_aq_cp0_top.x_aq_cp0_regs.x_aq_cp0_trap_csr.mepc_value[15:0],
      `VCORE.rtu_yy_xx_expt_vld,
      `VCORE.x_aq_rtu_top.x_aq_rtu_dp.dp_ex2_cur_pc[15:0],
      `VCORE.x_aq_rtu_top.x_aq_rtu_retire.retire_trap_vld,
      `VCORE.ifu_iu_chgflw_vld,
      `VCORE.ifu_iu_chgflw_pc[15:0]);
  end
end


// The mret/chgflw fabric: the EX1 flag sample (live CP0 decode), the EX2
// latch, the retire chgflw request mux and its target, and the bju fold
// target that serves as the fall-through next pc.  +RVV_DBG94.
reg        dbg94_armed;
reg [15:0] dbg94_n;
initial begin
  dbg94_armed = 1'b0;
  dbg94_n     = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0090)
    dbg94_armed <= 1'b1;
  if ($test$plusargs("RVV_DBG94") && dbg94_armed && dbg94_n != 16'd800) begin
    dbg94_n = dbg94_n + 16'd1;
    $display("%0t P94 n=%0d pc=%h nxu=%h d1c=%b d1cf=%b d1m=%b d1fl=%b ccf=%b cpc=%h d2n=%h d2cf=%b d2fl=%b d2vs=%b rv=%b vsu=%b rcv=%b rcp=%h im=%b is=%b icf=%b ipc=%h",
      $time, dbg94_n,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_pcgen_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_next_pc_update[15:0],
      `VCORE.x_aq_rtu_top.x_aq_rtu_dp.dp_ex1_cmplt,
      `VCORE.x_aq_rtu_top.x_aq_rtu_dp.dp_ex1_inst_chgflw,
      `VCORE.x_aq_rtu_top.x_aq_rtu_dp.dp_ex1_inst_mret,
      `VCORE.x_aq_rtu_top.x_aq_rtu_dp.dp_ex1_inst_flush,
      `VCORE.cp0_rtu_ex1_chgflw,
      `VCORE.cp0_rtu_ex1_chgflw_pc[15:0],
      `VCORE.x_aq_rtu_top.x_aq_rtu_dp.dp_ex2_next_pc[15:0],
      `VCORE.x_aq_rtu_top.x_aq_rtu_dp.dp_retire_ex2_inst_chgflw,
      `VCORE.x_aq_rtu_top.x_aq_rtu_dp.dp_retire_ex2_inst_flush,
      `VCORE.x_aq_rtu_top.x_aq_rtu_dp.dp_retire_ex2_inst_vstart,
      `VCORE.x_aq_rtu_top.x_aq_rtu_retire.retire_ex2_retire_vld,
      `VCORE.x_aq_rtu_top.x_aq_rtu_retire.retire_vstart_updt,
      `VCORE.x_aq_rtu_top.x_aq_rtu_retire.retire_chgflw_vld,
      `VCORE.x_aq_rtu_top.x_aq_rtu_retire.retire_chgflw_pc[15:0],
      `VCORE.x_aq_cp0_top.x_aq_cp0_iui.iui_inst_mret,
      `VCORE.x_aq_cp0_top.x_aq_cp0_iui.iui_inst_sret,
      `VCORE.x_aq_cp0_top.x_aq_cp0_iui.iui_inst_chgflw,
      `VCORE.x_aq_cp0_top.x_aq_cp0_iui.iui_chgflw_pc[15:0]);
  end
end


// The two next-PC sources at the RTU changeflow.  +RVV_DBG85
reg        dbg85_armed;
reg [15:0] dbg85_n;
initial begin
  dbg85_armed = 1'b0;
  dbg85_n     = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0050)
    dbg85_armed <= 1'b1;
  if ($test$plusargs("RVV_DBG85") && dbg85_armed && `VCORE.rtu_ifu_chgflw_vld
      && dbg85_n != 16'd200) begin
    dbg85_n = dbg85_n + 16'd1;
    $display("%0t P9 n=%0d chgp=%h dpex2=%h flop=%h npc=%h pcg=%h evld=%b epop=%b me=%b ex2=%h ret=%h",
      $time, dbg85_n,
      `VCORE.rtu_ifu_chgflw_pc[15:0],
      `VCORE.x_aq_rtu_top.x_aq_rtu_dp.dp_ex2_next_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_not_pred_pc_flop[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_not_pred_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_pcgen_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_entry_vld,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_entry_pop,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_bht_mispred_entry,
      `VCORE.rtu_iu_ex2_cur_pc[15:0],
      `VCORE.rtu_hpcp_retire_pc[15:0]);
  end
end


// The IFU's fetch PC per cycle around the taken branch.  +RVV_DBG86
reg        dbg86_armed;
reg [15:0] dbg86_n;
initial begin
  dbg86_armed = 1'b0;
  dbg86_n     = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0050)
    dbg86_armed <= 1'b1;
  if ($test$plusargs("RVV_DBG86") && dbg86_armed && dbg86_n != 16'd1200) begin
    dbg86_n = dbg86_n + 16'd1;
    $display("%0t PA n=%0d ifpc=%h fpc=%h dcv=%b bcv=%b pfl=%b tarv=%b prdv=%b tpc=%h ret=%h",
      $time, dbg86_n,
      `VCORE.x_aq_ifu_top.x_aq_ifu_pcgen.pcgen_ifpc[15:0],
      `VCORE.x_aq_ifu_top.x_aq_ifu_pcgen.pcgen_fetch_pc[15:0],
      `VCORE.x_aq_ifu_top.x_aq_ifu_pcgen.pcgen_delay_chgflw_vld,
      `VCORE.x_aq_ifu_top.x_aq_ifu_pcgen.pcgen_br_chgflw_vld,
      `VCORE.x_aq_ifu_top.x_aq_ifu_pcgen.pcgen_pred_flush_vld,
      `VCORE.iu_ifu_tar_pc_vld,
      `VCORE.x_aq_ifu_top.x_aq_ifu_pcgen.pred_pcgen_chgflw_vld,
      `VCORE.iu_ifu_tar_pc[15:0],
      `VCORE.rtu_hpcp_retire_pc[15:0]);
  end
end


// I-Buf creation next to the flush, across the taken branch.  +RVV_DBG87
reg        dbg87_armed;
reg [15:0] dbg87_n;
initial begin
  dbg87_armed = 1'b0;
  dbg87_n     = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0050)
    dbg87_armed <= 1'b1;
  if ($test$plusargs("RVV_DBG87") && dbg87_armed && dbg87_n != 16'd1200) begin
    dbg87_n = dbg87_n + 16'd1;
    $display("%0t PB n=%0d c0=%b/%h c1=%b/%h c2=%b/%h iiv=%b ibc=%b fl=%b ifc=%b ivld=%b",
      $time, dbg87_n,
      `VCORE.x_aq_ifu_top.x_aq_ifu_ibuf.ibuf_create0_en,
      `VCORE.x_aq_ifu_top.x_aq_ifu_ibuf.ibuf_create0_inst,
      `VCORE.x_aq_ifu_top.x_aq_ifu_ibuf.ibuf_create1_en,
      `VCORE.x_aq_ifu_top.x_aq_ifu_ibuf.ibuf_create1_inst,
      `VCORE.x_aq_ifu_top.x_aq_ifu_ibuf.ibuf_create2_en,
      `VCORE.x_aq_ifu_top.x_aq_ifu_ibuf.ibuf_create2_inst,
      `VCORE.x_aq_ifu_top.x_aq_ifu_ipack.ipack_ibuf_inst_vld,
      `VCORE.x_aq_ifu_top.x_aq_ifu_pcgen.pcgen_ibuf_chgflw_vld,
      `VCORE.rtu_yy_xx_flush,
      `VCORE.ifu_iu_chgflw_vld,
      `VCORE.ifu_idu_id_inst_vld);
  end
end


// The branch unit's verdict at the redirect.  +RVV_DBG88
reg        dbg88_armed;
reg [15:0] dbg88_n;
initial begin
  dbg88_armed = 1'b0;
  dbg88_n     = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0050)
    dbg88_armed <= 1'b1;
  if ($test$plusargs("RVV_DBG88") && dbg88_armed && `VCORE.iu_ifu_tar_pc_vld
      && dbg88_n != 16'd200) begin
    dbg88_n = dbg88_n + 16'd1;
    $display("%0t PC n=%0d tar=%h npred=%h agt=%h inc=%h pcg=%h pred=%b tkn=%b ne=%b ee=%b rg=%b ev=%b ep=%b ex1=%b",
      $time, dbg88_n,
      `VCORE.iu_ifu_tar_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_not_pred_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_ag_tar_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_inc_pc_ext[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_pcgen_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_bht_pred,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_cond_br_taken,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_bht_mispred_no_entry,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_bht_mispred_entry,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_pc_reg_mispred,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_entry_vld,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_entry_pop,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_cond_sel_ex1);
  end
end


// Every input of the pcgen counter, one line per cycle, across the branch.  +RVV_DBG89
reg        dbg89_armed;
reg [15:0] dbg89_n;
initial begin
  dbg89_armed = 1'b0;
  dbg89_n     = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.x_aq_iu_top.x_aq_iu_bju.bju_pcgen_pc[15:0] >= 16'h00d0
      && `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_pcgen_pc[15:0] <= 16'h0100)
    dbg89_armed <= 1'b1;
  if ($test$plusargs("RVV_DBG89") && dbg89_armed && dbg89_n != 16'd60) begin
    dbg89_n = dbg89_n + 16'd1;
    $display("%0t PC89 n=%0d pcg=%h agcur=%h agpc=%h nxt=%h inc=%h | cmpl=%b splt=%b sel=%b cond=%b tar=%b | chg=%b chgp=%h nechg=%b netar=%h | ifu_chg=%b ifu_pc=%h",
      $time, dbg89_n,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_pcgen_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_ag_cur_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.ag_bju_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_next_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_inc_pc_ext[15:0],
      `VCORE.rtu_iu_ex1_cmplt,
      `VCORE.rtu_iu_ex1_inst_split,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.idu_iu_ex1_bju_sel,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_cond_sel_ex1,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_tar_pc_vld,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_not_ex1_chgflw,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_not_ex1_tar_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_bht_mispred_entry,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_not_pred_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.ifu_iu_chgflw_vld,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.ifu_iu_chgflw_pc[15:0]);
  end
end


// A rolling window, dumped when the redirect fires, so the cycles *before* it are visible.  +RVV_DBG90
reg [15:0] d90_pcg  [0:15];
reg [15:0] d90_agpc [0:15];
reg [15:0] d90_nxt  [0:15];
reg [15:0] d90_inc  [0:15];
reg [15:0] d90_net  [0:15];
reg [15:0] d90_ifp  [0:15];
reg [15:0] d90_npf  [0:15];
reg [15:0] d90_imm  [0:15];
reg  [7:0] d90_flg  [0:15];
reg  [3:0] d90_wp;
reg  [3:0] d90_n_dump;
reg        d90_on;
integer    d90_k;
initial begin
  d90_wp     = 4'd0;
  d90_n_dump = 4'd0;
  d90_on     = 1'b0;
end
always @(posedge clk) begin
  d90_pcg [d90_wp] <= `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_pcgen_pc[15:0];
  d90_agpc[d90_wp] <= `VCORE.x_aq_iu_top.x_aq_iu_bju.ag_bju_pc[15:0];
  d90_nxt [d90_wp] <= `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_next_pc[15:0];
  d90_inc [d90_wp] <= `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_inc_pc_ext[15:0];
  d90_net [d90_wp] <= `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_not_ex1_tar_pc[15:0];
  d90_ifp [d90_wp] <= `VCORE.x_aq_iu_top.x_aq_iu_bju.ifu_iu_chgflw_pc[15:0];
  d90_npf [d90_wp] <= `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_not_pred_pc_flop[15:0];
  d90_imm [d90_wp] <= {4'b0, `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_branch_imm_flop[11:0]};
  d90_flg [d90_wp] <= {`VCORE.rtu_iu_ex1_cmplt,
                       `VCORE.rtu_iu_ex1_inst_split,
                       `VCORE.x_aq_iu_top.x_aq_iu_bju.idu_iu_ex1_bju_sel,
                       `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_cond_sel_ex1,
                       `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_tar_pc_vld,
                       `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_not_ex1_chgflw,
                       `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_entry_vld,
                       `VCORE.x_aq_iu_top.x_aq_iu_bju.ifu_iu_chgflw_vld};
  d90_wp <= d90_wp + 4'd1;
  if ($test$plusargs("RVV_DBG90") && `VCORE.iu_ifu_tar_pc_vld && d90_n_dump != 4'd2) begin
    d90_n_dump = d90_n_dump + 4'd1;
    $display("%0t PC90 dump=%0d (oldest first; cols pcg agpc nxt inc netarpc ifupc | cmpl splt sel cond tarv nechg evld ifuchg)",
      $time, d90_n_dump);
    for (d90_k = 0; d90_k < 16; d90_k = d90_k + 1)
      $display("  PC90 [%0d] pcg=%h agpc=%h nxt=%h inc=%h net=%h ifp=%h | npf=%h imm=%h | %b",
        d90_k,
        d90_pcg [(32'(d90_wp) + d90_k) % 16],
        d90_agpc[(32'(d90_wp) + d90_k) % 16],
        d90_nxt [(32'(d90_wp) + d90_k) % 16],
        d90_inc [(32'(d90_wp) + d90_k) % 16],
        d90_net [(32'(d90_wp) + d90_k) % 16],
        d90_ifp [(32'(d90_wp) + d90_k) % 16],
        d90_npf [(32'(d90_wp) + d90_k) % 16],
        d90_imm [(32'(d90_wp) + d90_k) % 16],
        d90_flg [(32'(d90_wp) + d90_k) % 16]);
    $display("  PC90L live pcg=%h agpc=%h nxt=%h inc=%h | cmpl=%b splt=%b sel=%b cond=%b tarv=%b brsel=%b | dep=%b depcmpl=%b nodepd=%b dpsel=%b | ex2pc=%h",
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_pcgen_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.ag_bju_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_next_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_inc_pc_ext[15:0],
      `VCORE.rtu_iu_ex1_cmplt,
      `VCORE.rtu_iu_ex1_inst_split,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.idu_iu_ex1_bju_sel,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_cond_sel_ex1,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_tar_pc_vld,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.idu_iu_ex1_bju_br_sel,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_depend_lsu,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_depend_lsu_cmplt,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_ex1_inst_no_depd,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.idu_iu_ex1_bju_dp_sel,
      `VCORE.rtu_iu_ex2_cur_pc[15:0]);
    $display("  PC90R ras src0f=%h predpc=%h agtar=%h npred=%h | jalr=%b cmpfail=%b rasvld=%b rasset=%b | epop=%b evld=%b",
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_src0_flop[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.ifu_iu_ex1_pc_pred[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_ag_tar_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_not_pred_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_inst_jalr,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_pc_cmp_fail,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_ras_mispred_vld,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_ras_pc_mispred_set,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_entry_pop,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_entry_vld);
  end
end


// Same window, dumped when the saved-branch entry is set.  +RVV_DBG90
reg  [3:0] d90_n_ev;
reg        d90_evld_q;
integer    d90_j;
initial begin
  d90_n_ev   = 4'd0;
  d90_evld_q = 1'b0;
end
always @(posedge clk) begin
  d90_evld_q <= `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_entry_vld;
  if ($test$plusargs("RVV_DBG90")
      && `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_entry_vld && !d90_evld_q
      && d90_n_ev != 4'd2) begin
    d90_n_ev = d90_n_ev + 4'd1;
    $display("%0t PC90E entry-set dump=%0d dep=%b bjsel=%b evld=%b epop=%b",
      $time, d90_n_ev,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_depend_lsu,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.idu_iu_ex1_bju_sel,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_entry_vld,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_entry_pop);
    for (d90_j = 0; d90_j < 16; d90_j = d90_j + 1)
      $display("  PC90E [%0d] pcg=%h npf=%h imm=%h | %b",
        d90_j,
        d90_pcg [(32'(d90_wp) + d90_j) % 16],
        d90_npf [(32'(d90_wp) + d90_j) % 16],
        d90_imm [(32'(d90_wp) + d90_j) % 16],
        d90_flg [(32'(d90_wp) + d90_j) % 16]);
  end
end


// Fetch side, one line per cycle across a redirect.  +RVV_DBG93
reg        d93_on;
reg [15:0] d93_n;
initial begin
  d93_on = 1'b0;
  d93_n  = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0044)
    d93_on <= 1'b1;
  if ($test$plusargs("RVV_DBG93") && d93_on && d93_n != 16'd500) begin
    d93_n = d93_n + 16'd1;
    $display("%0t F93 n=%0d ifp=%h fpc=%h | ichg=%b icpc=%h | ibchg=%b | pkv=%b pk=%h | pop=%b num=%d | pcg=%h ret=%h tarv=%b tar=%h bjcmpl=%b icmpl=%b",
      $time, d93_n,
      `VCORE.x_aq_ifu_top.x_aq_ifu_pcgen.pcgen_ifpc[15:0],
      `VCORE.x_aq_ifu_top.x_aq_ifu_pcgen.pcgen_fetch_pc[15:0],
      `VCORE.x_aq_ifu_top.x_aq_ifu_pcgen.pcgen_icache_chgflw_vld,
      `VCORE.x_aq_ifu_top.x_aq_ifu_pcgen.pcgen_btb_ifpc[15:0],
      `VCORE.x_aq_ifu_top.x_aq_ifu_pcgen.pcgen_ibuf_chgflw_vld,
      `VCORE.x_aq_ifu_top.x_aq_ifu_ipack.ipack_ibuf_inst_vld,
      `VCORE.x_aq_ifu_top.x_aq_ifu_ipack.ipack_ibuf_inst[47:0],
      `VCORE.x_aq_ifu_top.x_aq_ifu_ibuf.ibuf_top_pop_entry_vld,
      `VCORE.x_aq_ifu_top.x_aq_ifu_ibuf.ibuf_top_vld_num,
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_pcgen_pc[15:0],
      `VCORE.rtu_hpcp_retire_pc[15:0],
      `VCORE.iu_ifu_tar_pc_vld,
      `VCORE.iu_ifu_tar_pc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_inst_cmplt,
      `VCORE.rtu_iu_ex1_cmplt);
  end
end


// Ownership and stall decomposition for the branch-target line.  +RVV_DBG94
// Gated on retire-pc passing 0x44, which is where bdly_v's block starts, so the
// window is the branch rather than the whole run.
reg        d94_on;
reg [15:0] d94_n;
initial begin
  d94_on = 1'b0;
  d94_n  = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0044)
    d94_on <= 1'b1;
  if ($test$plusargs("RVV_DBG94") && d94_on && d94_n != 16'd120) begin
    d94_n = d94_n + 16'd1;
    $display("%0t S94 n=%0d ret=%h | cmpt=%b cmt=%b euf=%b iss=%b int=%b | lsuf=%b owns=%b | beat=%b acc=%b rb=%b pop=%b | seqb=%b | ifp=%h pcg=%h tar=%h",
      $time, d94_n,
      `VCORE.rtu_hpcp_retire_pc[15:0],
      `VCORE.rtu_iu_ex1_cmplt,
      `VCORE.x_aq_idu_top.x_aq_idu_id_ctrl.rtu_idu_commit,
      `VCORE.x_aq_idu_top.x_aq_idu_id_ctrl.ctrl_ex1_eu_full,
      `VCORE.x_aq_idu_top.x_aq_idu_id_ctrl.ctrl_ex1_issue_stall,
      `VCORE.x_aq_idu_top.x_aq_idu_id_ctrl.ctrl_ex1_internal_stall,
      `VCORE.lsu_idu_full,
      `VCORE.idu_rvv_lsu_owns_ex1,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.vlsu_beat_req,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.vec_acc_vld,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.ag_req_buffer_vld,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.ag_req_buffer_pop_vld,
      `VCORE.rvv_lsu_seq_busy,
      `VCORE.x_aq_ifu_top.x_aq_ifu_pcgen.pcgen_ifpc[15:0],
      `VCORE.x_aq_iu_top.x_aq_iu_bju.bju_pcgen_pc[15:0],
      `VCORE.iu_ifu_tar_pc[15:0]);
  end
end


// Float access, AG side.  +RVV_DBG96.  The gate is the AG's own hand-off to the
// DC (ag_dc_inst_vld_dp / ag_dc_inst_vld), not a DC stage signal and not a pipe
// field: the two previous attempts mixed the two sides of that boundary and
// measured nothing.
reg        d96_on;
reg [15:0] d96_n;
initial begin
  d96_on = 1'b0;
  d96_n  = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0004)
    d96_on <= 1'b1;
  if ($test$plusargs("RVV_DBG96") && d96_on && d96_n != 16'd120
      && (`VCORE.x_aq_lsu_top.x_aq_lsu_ag.ag_dc_inst_vld_dp
          || `VCORE.x_aq_lsu_top.x_aq_lsu_ag.ag_dc_inst_vld)) begin
    d96_n = d96_n + 16'd1;
    $display("%0t A96 n=%0d ret=%h | dp=%b vld=%b psel=%b func=%h | vbonly=%b accv=%b accsn=%b rb=%b beat=%b | vsbusy=%b vrb=%b",
      $time, d96_n,
      `VCORE.rtu_hpcp_retire_pc[15:0],
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.ag_dc_inst_vld_dp,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.ag_dc_inst_vld,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.ag_pipe_sel,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.ag_pipe_func,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.vector_beat_only,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.vec_acc_vld,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.vec_acc_scalar_now,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.ag_req_buffer_vld,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.vlsu_beat_req,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.vsplit_busy,
      `VCORE.x_aq_lsu_top.x_aq_lsu_ag.vec_rb);
  end
end

// Float access, DC side.  +RVV_DBG97.  Gate is the DC's own instruction valid,
// which is the AG's ag_dc_inst_vld arriving.
reg        d97_on;
reg [15:0] d97_n;
initial begin
  d97_on = 1'b0;
  d97_n  = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0004)
    d97_on <= 1'b1;
  if ($test$plusargs("RVV_DBG97") && d97_on && d97_n != 16'd120
      && `VCORE.x_aq_lsu_top.x_aq_lsu_dc.ag_dc_inst_vld) begin
    d97_n = d97_n + 16'd1;
    $display("%0t D97 n=%0d ret=%h | vls=%b vfls=%b st=%b svld=%b lddv=%b | grant=%b fldreq=%b stall=%b | wd=%h lsdv=%b",
      $time, d97_n,
      `VCORE.rtu_hpcp_retire_pc[15:0],
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.dc_vls,
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.dc_vfls,
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.dc_st_inst,
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.dc_stage_vld,
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.dc_ld_data_vld,
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.dc_data_grant,
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.lsu_vlsu_dc_fld_req,
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.vlsu_buf_stall,
      `VCORE.vlsu_lsu_wdata,
      `VCORE.lsu_vlsu_data_vld);
  end
end


// What the IDU actually hands the LSU for each access.  +RVV_DBG98.  A96/D97 say
// the AG's pipe sees the float store with a function that is not FFLS-marked, so
// the question is what func the decoder produced: if idu_lsu_ex1_func is the
// float code the marking is lost on the way to the AG, and if it is the integer
// code the FP store is decoded as a plain store.
reg        d98_on;
reg [15:0] d98_n;
initial begin
  d98_on = 1'b0;
  d98_n  = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0004)
    d98_on <= 1'b0 | d98_on | 1'b1;
  if ($test$plusargs("RVV_DBG98") && d98_on && d98_n != 16'd80
      && `VCORE.idu_lsu_ex1_sel) begin
    d98_n = d98_n + 16'd1;
    $display("%0t I98 n=%0d ret=%h | func=%h owns=%b st=%b vsew=%b",
      $time, d98_n,
      `VCORE.rtu_hpcp_retire_pc[15:0],
      `VCORE.idu_lsu_ex1_func,
      `VCORE.idu_rvv_lsu_owns_ex1,
      `VCORE.idu_lsu_ex1_func[0],
      `VCORE.idu_lsu_ex1_vsew);
  end
end


// Float store waiting for its data.  +RVV_DBG99.  Gate is the DC's own
// instruction valid; the fields are the store's data handshake with the mover,
// which is what the dependent-store stall is about.
reg        d99_on;
reg [15:0] d99_n;
initial begin
  d99_on = 1'b0;
  d99_n  = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0004)
    d99_on <= 1'b1;
  if ($test$plusargs("RVV_DBG99") && d99_on && d99_n != 16'd80
      && `VCORE.x_aq_lsu_top.x_aq_lsu_dc.ag_dc_inst_vld) begin
    d99_n = d99_n + 16'd1;
    $display("%0t W99 n=%0d ret=%h | st=%b vfls=%b depd=%b grant=%b | dvld=%h wd=%h sreg=%h | vpudvld=%b vpuwd=%h vpudepd=%b vpusrc=%h",
      $time, d99_n,
      `VCORE.rtu_hpcp_retire_pc[15:0],
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.dc_st_inst,
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.dc_vfls,
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.dc_src2_depd,
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.dc_data_grant,
      `VCORE.vlsu_lsu_data_vld,
      `VCORE.vlsu_lsu_wdata,
      `VCORE.vlsu_lsu_src2_reg,
      `VCORE.vpu_vlsu_data_vld,
      `VCORE.vpu_vlsu_wdata,
      `VCORE.vpu_vlsu_src2_depd,
      `VCORE.vpu_vlsu_src2_reg);
  end
end


// The request-buffer entry's whole life: every pop gate, every sew source, the
// create arms and the DC state.  Change-triggered and NOT gated on the
// sequencer's busy -- the wholest8r/wholeyvstst freezes sit after the walk,
// where every busy-gated print has already stopped.  +RVV_DBG100
wire [31:0] dbg100_sig = {`VAG.ag_req_buffer_vld, `VAG.ag_req_buffer_create_vld,
                          `VAG.ag_req_buffer_pop_vld, `VAG.ag_stall,
                          `VAG.dt_fsm_idle, `VAG.dt_cmplt_ready,
                          `VAG.vec_last_acked, `VAG.vec_acc_vld, `VAG.vec_rb,
                          `VAG.vsplit_busy, `VAG.vsplit_done, `VAG.vlsu_vs_start,
                          `VAG.vlsu_beat_req, `VAG.ag_dp_sel, `VAG.ag_pipe_dp_sel,
                          `VAG.ag_inst_vld, `VAG.vlsu_owns_ex1, `VAG.ag_func[11:10],
                          `VAG.ag_req_buffer_sew[1:0], `VAG.ag_pipe_sew[1:0],
                          `VAG.vlsu_lsu_vsew[1:0], `VAG.idu_lsu_ex1_vsew[1:0],
                          `VDC.dc_cur_state, `VDC.dc_reply, `VDC.dc_wakeup,
                          `VDC.dc_stage_pipedown};
reg [31:0] dbg100_q;
always @(posedge clk) begin
  dbg100_q <= dbg100_sig;
  if ($test$plusargs("RVV_DBG100") && (dbg100_sig != dbg100_q))
    $display("%0t P0 rbv=%b crt=%b pop=%b agst=%b dtid=%b dtcr=%b la=%b vacc=%b vrb=%b vsb=%b vdn=%b vst=%b breq=%b dps=%b pdps=%b aiv=%b owns=%b fn=%b esew=%0d psew=%0d vssew=%0d isew=%0d dcst=%0d dcr=%b dcw=%b pdn=%b",
      $time, `VAG.ag_req_buffer_vld, `VAG.ag_req_buffer_create_vld,
      `VAG.ag_req_buffer_pop_vld, `VAG.ag_stall,
      `VAG.dt_fsm_idle, `VAG.dt_cmplt_ready,
      `VAG.vec_last_acked, `VAG.vec_acc_vld, `VAG.vec_rb,
      `VAG.vsplit_busy, `VAG.vsplit_done, `VAG.vlsu_vs_start,
      `VAG.vlsu_beat_req, `VAG.ag_dp_sel, `VAG.ag_pipe_dp_sel,
      `VAG.ag_inst_vld, `VAG.vlsu_owns_ex1, `VAG.ag_func[11:10],
      `VAG.ag_req_buffer_sew, `VAG.ag_pipe_sew,
      `VAG.vlsu_lsu_vsew, `VAG.idu_lsu_ex1_vsew,
      `VDC.dc_cur_state, `VDC.dc_reply, `VDC.dc_wakeup,
      `VDC.dc_stage_pipedown);
end


// The DC stage's replay inputs, one bit per hazard term of dc_ld_reply plus
// the wakeup sources.  The wholevstst/wholevstld freezes are a beat access
// replaying in the DC stage forever with the walk already done; the question
// is which hazard never clears.  Change-triggered, un-gated.  +RVV_DBG101
wire [23:0] dbg101_sig = {`VDC.dc_cache_hit, `VDC.dc_cache_miss,
                          `VDC.lfb_dc_full, `VDC.lfb_dc_hit_idx,
                          `VDC.stb_dc_hit_idx, `VDC.vb_dc_hit_idx,
                          `VDC.stb_dc_multi_or_part_hit, `VDC.stb_dc_hit_not_ready,
                          `VDC.lfb_dc_hit_preg, `VDC.lfb_dc_uncmplt_vreg,
                          `VDC.lfb_dc_data_vld, `VDC.stb_dc_hit_dca,
                          `VDC.lfb_dc_pop_en, `VDC.stb_dc_pop_en,
                          `VDC.stb_dc_fwd_vld, `VDC.vb_dc_pop_en,
                          `VDC.dc_vfls, `VDC.vlsu_buf_stall,
                          `VDC.dc_ld_reply, `VDC.dc_st_reply,
                          `VDC.dc_ld_amo_inst, `VDC.dc_st_inst,
                          `VDC.dc_cache_hit_raw, `VDC.dc_alias_hit_raw};
reg [23:0] dbg101_q;
always @(posedge clk) begin
  dbg101_q <= dbg101_sig;
  if ($test$plusargs("RVV_DBG101") && (dbg101_sig != dbg101_q))
    $display("%0t R1 hit=%b miss=%b | lfull=%b lhidx=%b shidx=%b vhidx=%b smlt=%b snrdy=%b lpreg=%b uvreg=%b ldvl=%b shdca=%b | lpop=%b spop=%b sfwd=%b vpop=%b | vfls=%b vbst=%b | lrep=%b srep=%b | ldamo=%b stin=%b | hitraw=%b alraw=%b",
      $time, `VDC.dc_cache_hit, `VDC.dc_cache_miss,
      `VDC.lfb_dc_full, `VDC.lfb_dc_hit_idx,
      `VDC.stb_dc_hit_idx, `VDC.vb_dc_hit_idx,
      `VDC.stb_dc_multi_or_part_hit, `VDC.stb_dc_hit_not_ready,
      `VDC.lfb_dc_hit_preg, `VDC.lfb_dc_uncmplt_vreg,
      `VDC.lfb_dc_data_vld, `VDC.stb_dc_hit_dca,
      `VDC.lfb_dc_pop_en, `VDC.stb_dc_pop_en,
      `VDC.stb_dc_fwd_vld, `VDC.vb_dc_pop_en,
      `VDC.dc_vfls, `VDC.vlsu_buf_stall,
      `VDC.dc_ld_reply, `VDC.dc_st_reply,
      `VDC.dc_ld_amo_inst, `VDC.dc_st_inst,
      `VDC.dc_cache_hit_raw, `VDC.dc_alias_hit_raw);
end


// The mover's side of the float store.  +RVV_DBGA.  Gate is the DC's own
// instruction valid, the gate that worked; the fields are the VLSU store
// hand-off and the data it is supposed to present.
reg        dga_on;
reg [15:0] dga_n;
initial begin
  dga_on = 1'b0;
  dga_n  = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0004)
    dga_on <= 1'b1;
  if ($test$plusargs("RVV_DBGA") && dga_on && dga_n != 16'd60
      && `VCORE.x_aq_lsu_top.x_aq_lsu_dc.ag_dc_inst_vld) begin
    dga_n = dga_n + 1;
    $display("%0t V9A n=%0d ret=%h | vfls=%b st=%b grant=%b fldreq=%b | dvl=%b wd=%h sreg=%h depd=%b | vpudvl=%b",
      $time, dga_n,
      `VCORE.rtu_hpcp_retire_pc[15:0],
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.dc_vfls,
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.dc_st_inst,
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.dc_data_grant,
      `VCORE.lsu_vlsu_dc_fld_req,
      `VCORE.vlsu_lsu_data_vld,
      `VCORE.vlsu_lsu_wdata,
      `VCORE.vlsu_lsu_src2_reg,
      `VCORE.vlsu_lsu_src2_depd,
      `VCORE.vpu_vlsu_data_vld);
  end
end


// Every access the DC stage is given, with the creating pipe's identity.
// Creates are rare events (one per memory instruction plus replays), so this
// prints unconditionally, no cap: the wholevstst freeze is a vector store in
// the DC stage that no vector walk ever created, and the question is whose
// create carried which func/address.  +RVV_DBG102
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG102") && `VDC.ag_dc_create_vld)
    $display("%0t C2 pc=%h addr=%h func=%h fvls=%b ffls=%b st=%b | pipevls=%b beatstore=%b seqbusy=%b seqstt=%0h store_r=%b | rbv=%b owns=%b mcic=%b | agf=%h entf=%h rep1=%b rep2=%b vsbusy=%b",
      $time, `VDC.ag_dc_inst_pc[15:0], `VDC.ag_dc_addr[15:0],
      `VDC.ag_dc_func[19:0], `VDC.ag_dc_func[11], `VDC.ag_dc_func[10],
      `VDC.ag_dc_func[0],
      `VAG.ag_pipe_vls, `VAG.vlsu_beat_store, `VSEQ.busy, `VSEQ.state,
      `VRW.store_r,
      `VAG.ag_req_buffer_vld, `VAG.vlsu_owns_ex1, `VDC.mcic_dc_req,
      `VAG.ag_func[19:0], `VAG.ag_req_buffer_func[19:0],
      `VAG.ag_req_buffer_vld_rep1, `VAG.ag_req_buffer_vld_rep2, `VAG.vsplit_busy);
end


// The EX1 vector slot and the IDU's genuine LSU issues, change-triggered.
// The wholevstst ghost carries pc=0108 -- the fence between csrw vstart and
// vs2r.v -- yet fence executes in CP0 and never enters the LSU pipe.  The
// question is what occupied EX1 and what the IDU really issued in the cycles
// around the ghost create.  +RVV_DBG103
wire [63:0] dbg103_sig = 64'({`VCORE.rvv_lsu_seq_req, `VCORE.rvv_idu_ex1_inst[31:0],
                          `VAG.idu_lsu_ex1_sel, `VAG.idu_lsu_ex1_dp_sel,
                          `VAG.ag_dp_sel, `VAG.ag_pipe_dp_sel,
                          `VAG.ag_pipe_pc[15:0], `VCORE.rvv_vlsu_owns_ex1,
                          `VAG.ag_pipe_func[19:0]});
reg [63:0] dbg103_q;
always @(posedge clk) begin
  dbg103_q <= dbg103_sig;
  if ($test$plusargs("RVV_DBG103") && (dbg103_sig != dbg103_q))
    $display("%0t E3 req=%b inst=%h sel=%b dsel=%b adps=%b apdps=%b pipepc=%h owns=%b pipefunc=%h",
      $time, `VCORE.rvv_lsu_seq_req, `VCORE.rvv_idu_ex1_inst[31:0],
      `VAG.idu_lsu_ex1_sel, `VAG.idu_lsu_ex1_dp_sel,
      `VAG.ag_dp_sel, `VAG.ag_pipe_dp_sel,
      `VAG.ag_pipe_pc[15:0], `VCORE.rvv_vlsu_owns_ex1,
      `VAG.ag_pipe_func[19:0]);
end


// The float load's data hand-off to the mover.  +RVV_DBGB.
// lsu_vlsu_data_vld is raised at the DA stage (aq_lsu_dc.v:2480) and the
// in-tree comment at :1463 says the transfer is *not* lsu_vlsu_data_grant for a
// vfls access, so what consumes it is the VPU's own receive side
// (vlsu_dtu_data_vld / _gate) -- which is what this prints.
reg        dgb_on;
reg [15:0] dgb_n;
initial begin
  dgb_on = 1'b0;
  dgb_n  = 16'd0;
end
always @(posedge clk) begin
  if (`VCORE.rtu_hpcp_retire_pc[15:0] >= 16'h0004)
    dgb_on <= 1'b1;
  if ($test$plusargs("RVV_DBGB") && dgb_on && dgb_n != 16'd60
      && (`VCORE.lsu_vlsu_data_vld
          || `VCORE.x_aq_lsu_top.x_aq_lsu_dc.ag_dc_inst_vld)) begin
    dgb_n = dgb_n + 1;
    $display("%0t L9B n=%0d ret=%h | dvld=%b data=%h | vfls=%b st=%b | dtu=%b dtu_g=%b",
      $time, dgb_n,
      `VCORE.rtu_hpcp_retire_pc[15:0],
      `VCORE.lsu_vlsu_data_vld,
      `VCORE.lsu_vlsu_data,
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.dc_vfls,
      `VCORE.x_aq_lsu_top.x_aq_lsu_dc.dc_st_inst,
      `VCORE.vlsu_dtu_data_vld,
      `VCORE.vlsu_dtu_data_vld_gate);
  end
end


// Opt-in with +RVV_DBG.
wire [18:0] dbg_v = {
  `SOC_TOP.x_axi_slave128.cur_state,
  `SOC_TOP.x_axi_slave128.arvalid_s0,
  `SOC_TOP.x_axi_slave128.arready_s0,
  `SOC_TOP.x_axi_slave128.rvalid_s0,
  `SOC_TOP.x_axi_slave128.rready_s0,
  `SOC_TOP.x_axi_slave128.awvalid_s0,
  `SOC_TOP.x_axi_slave128.awready_s0,
  `SOC_TOP.x_axi_slave128.wvalid_s0,
  `SOC_TOP.x_axi_slave128.wready_s0,
  `SOC_TOP.x_axi_slave128.bvalid_s0,
  `CPU_TOP.x_aq_top_0.x_aq_core.biu_lsu_arready,
  `CPU_TOP.x_aq_top_0.x_aq_core.biu_lsu_rvalid,
  `CPU_TOP.x_aq_top_0.x_aq_core.biu_lsu_rid,
  `CPU_TOP.x_aq_top_0.x_aq_core.biu_lsu_no_op,
  `CPU_TOP.x_aq_top_0.x_aq_core.lsu_idu_full
};
reg [18:0] dbg_q;
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG") && dbg_v !== dbg_q) begin
    dbg_q <= dbg_v;
    $display("%0t axst=%0h arval=%0h arady=%0h rval=%0h rrady=%0h awval=%0h awrady=%0h wval=%0h wrady=%0h bval=%0h arar=%0h arrv=%0h arid=%0h bnoop=%0h full=%0h",
      $time,
      dbg_v[18:17],
      dbg_v[16],
      dbg_v[15],
      dbg_v[14],
      dbg_v[13],
      dbg_v[12],
      dbg_v[11],
      dbg_v[10],
      dbg_v[9],
      dbg_v[8],
      dbg_v[7],
      dbg_v[6],
      dbg_v[5:2],
      dbg_v[1],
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
reg [63:0] r3_got;
// R2/R3 under rvv_mem_via_lsu: the programs' vector loads and stores go to the
// system memory, not the vector side's own x_rvv_mem, so the source preloads
// are mirrored into it and the checks below read the stores back from it.
// Without this the on-path runs read zero sources and checked a memory nothing
// writes: out0=0 / beat=0 by construction, no information about the path.
// The r2b family is excluded: its programs write their own sources with scalar
// stores, and preloading 0x1000 under them could race those stores.
wire       rvv_r2r3_via_lsu = `CPU_TOP.x_aq_top_0.x_aq_core.rvv_mem_via_lsu;
reg        r2r3_sysmem;
// One 128-bit system word through the sixteen byte-lane banks (ram0..ram15 are
// the lanes of a 128-bit word index, like the loader above uses them).
task r2r3_sys_wr;
  input [18:0] w;
  input [63:0] lo;
  input [63:0] hi;
  begin
    `RTL_MEM.ram0.mem[w]  = lo[7:0];    `RTL_MEM.ram8.mem[w]  = hi[7:0];
    `RTL_MEM.ram1.mem[w]  = lo[15:8];   `RTL_MEM.ram9.mem[w]  = hi[15:8];
    `RTL_MEM.ram2.mem[w]  = lo[23:16];  `RTL_MEM.ram10.mem[w] = hi[23:16];
    `RTL_MEM.ram3.mem[w]  = lo[31:24];  `RTL_MEM.ram11.mem[w] = hi[31:24];
    `RTL_MEM.ram4.mem[w]  = lo[39:32];  `RTL_MEM.ram12.mem[w] = hi[39:32];
    `RTL_MEM.ram5.mem[w]  = lo[47:40];  `RTL_MEM.ram13.mem[w] = hi[47:40];
    `RTL_MEM.ram6.mem[w]  = lo[55:48];  `RTL_MEM.ram14.mem[w] = hi[55:48];
    `RTL_MEM.ram7.mem[w]  = lo[63:56];  `RTL_MEM.ram15.mem[w] = hi[63:56];
  end
endtask
function [63:0] r2r3_sys_lo;
  input [18:0] w;
  r2r3_sys_lo = {`RTL_MEM.ram7.mem[w],  `RTL_MEM.ram6.mem[w],  `RTL_MEM.ram5.mem[w],  `RTL_MEM.ram4.mem[w],
                 `RTL_MEM.ram3.mem[w],  `RTL_MEM.ram2.mem[w],  `RTL_MEM.ram1.mem[w],  `RTL_MEM.ram0.mem[w]};
endfunction
function [63:0] r2r3_sys_hi;
  input [18:0] w;
  r2r3_sys_hi = {`RTL_MEM.ram15.mem[w], `RTL_MEM.ram14.mem[w], `RTL_MEM.ram13.mem[w], `RTL_MEM.ram12.mem[w],
                 `RTL_MEM.ram11.mem[w], `RTL_MEM.ram10.mem[w], `RTL_MEM.ram9.mem[w],  `RTL_MEM.ram8.mem[w]};
endfunction
initial begin
  #1;
  r2r3_sysmem = rvv_r2r3_via_lsu && !$test$plusargs("RVV_R2B_SMOKE");
  if (r2r3_sysmem)
    $display("R2R3 sources mirrored to system memory (rvv_mem_via_lsu)");
  if (r2r3_sysmem) begin
    r2r3_sys_wr(19'h100, 64'h0000_0002_0000_0001, 64'h0000_0004_0000_0003);
    r2r3_sys_wr(19'h101, 64'h0000_0014_0000_000A, 64'h0000_0028_0000_001E);
  end
  `RVV_MEM.mem[16'h0200] = 64'h0000_0002_0000_0001;
  `RVV_MEM.mem[16'h0201] = 64'h0000_0004_0000_0003;
  `RVV_MEM.mem[16'h0202] = 64'h0000_0014_0000_000A;
  `RVV_MEM.mem[16'h0203] = 64'h0000_0028_0000_001E;
  if ($test$plusargs("RVV_R3_SMOKE")) begin
    if (r2r3_sysmem) begin
      r2r3_sys_wr(19'h100, 64'h0000_0003_ffff_fffe, 64'h0000_0007_8000_0000);
      r2r3_sys_wr(19'h101, 64'hffff_ffff_0000_0003, 64'h0000_0000_ffff_ffff);
      r2r3_sys_wr(19'h102, 64'h0000_0006_0000_0005, 64'h0000_0008_0000_0007);
      r2r3_sys_wr(19'h103, 64'h0000_0000_0000_0005, 64'h0000_0000_0000_0000);
    end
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
  else if ($test$plusargs("RVV_R2B_LONG")) #1000000;
  else #200000;
  if (!vset_dirty_seen && !$test$plusargs("RVV_CAP_PROBE"))
    $fatal(1, "RVV smoke missed immediate vset Dirty retirement");
  if ($test$plusargs("RVV_R2B_SMOKE")) begin
  // R2b: one address space.  The program wrote the source with scalar stores
  // and read it back with scalar loads, so both halves of the exchange is
  // checked here against the *system* memory, not the vector side's own array.
    $display("R2B src 1000: %h %h %h %h | %h %h %h %h",
             `RTL_MEM.ram0.mem[19'h00100],  `RTL_MEM.ram4.mem[19'h00100],
             `RTL_MEM.ram8.mem[19'h00100],  `RTL_MEM.ram12.mem[19'h00100],
             `RTL_MEM.ram1.mem[19'h00100],  `RTL_MEM.ram2.mem[19'h00100],
             `RTL_MEM.ram3.mem[19'h00100],  `RTL_MEM.ram5.mem[19'h00100]);
    $display("R2B dst 2000: %h %h %h %h",
             `RTL_MEM.ram0.mem[19'h00200],  `RTL_MEM.ram4.mem[19'h00200],
             `RTL_MEM.ram8.mem[19'h00200],  `RTL_MEM.ram12.mem[19'h00200]);
    // The dump above covers bytes 0..15 only -- that is the first 16 bytes of the
    // region.  The program's second group lives in the *next* 128-bit word, so it
    // has never been printed or checked.  Print it, same byte lanes.
    $display("R2B src 1010: %h %h %h %h",
             `RTL_MEM.ram0.mem[19'h00101],  `RTL_MEM.ram4.mem[19'h00101],
             `RTL_MEM.ram8.mem[19'h00101],  `RTL_MEM.ram12.mem[19'h00101]);
    $display("R2B dst 2010: %h %h %h %h",
             `RTL_MEM.ram0.mem[19'h00201],  `RTL_MEM.ram4.mem[19'h00201],
             `RTL_MEM.ram8.mem[19'h00201],  `RTL_MEM.ram12.mem[19'h00201]);
    // The trap harness (mk_fpseq.py skeleton) records mcause/mepc/mtval into
    // 0x3000/0x3004/0x3008 and its end marker into 0x300C, so the dump has to
    // cover all four words, not two.  Additive: no check reads these bytes.
    $display("R2B sig 3000: %h%h %h%h %h%h %h%h %h%h %h%h %h%h %h%h vs=%b",
             `RTL_MEM.ram1.mem[19'h00300], `RTL_MEM.ram0.mem[19'h00300],
             `RTL_MEM.ram3.mem[19'h00300], `RTL_MEM.ram2.mem[19'h00300],
             `RTL_MEM.ram5.mem[19'h00300], `RTL_MEM.ram4.mem[19'h00300],
             `RTL_MEM.ram7.mem[19'h00300], `RTL_MEM.ram6.mem[19'h00300],
             `RTL_MEM.ram9.mem[19'h00300], `RTL_MEM.ram8.mem[19'h00300],
             `RTL_MEM.ram11.mem[19'h00300], `RTL_MEM.ram10.mem[19'h00300],
             `RTL_MEM.ram13.mem[19'h00300], `RTL_MEM.ram12.mem[19'h00300],
             `RTL_MEM.ram15.mem[19'h00300], `RTL_MEM.ram14.mem[19'h00300],
             `CPU_TOP.x_aq_top_0.x_aq_core.cp0_idu_vs);
    if ($test$plusargs("RVV_CAP_PROBE")) begin
      $display("RVV_CAP_PROBE_DUMP");
    end else begin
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
  end
  else if ($test$plusargs("RVV_R3_SMOKE")) begin
    for (r3_beat = 0; r3_beat < 20; r3_beat = r3_beat + 1) begin
      r3_got = rvv_r2r3_via_lsu
             ? (r3_beat[0] ? r2r3_sys_hi(19'h200 + {15'b0, r3_beat[4:1]})
                           : r2r3_sys_lo(19'h200 + {15'b0, r3_beat[4:1]}))
             : `RVV_MEM.mem[16'h0400 + r3_beat];
      if (r3_got !== r3_expected(r3_beat))
        $fatal(1, "RVV_R3_FAIL beat=%0d got=%h expected=%h", r3_beat,
               r3_got, r3_expected(r3_beat));
    end
    if (`CPU_TOP.x_aq_top_0.x_aq_core.cp0_idu_vs !== 2'b11)
      $fatal(1, "RVV_R3_FAIL VS is not Dirty");
    $display("RVV_R3_PASS");
  end
  else begin
  // P0-1: the R2 program reads vlenb (`csrr t1, vlenb`) and skips the
  // final vector store unless it equals 16.  A trapped vector CSR read
  // leaves vlenb = 0, so this signature check reports out0 = 0.
  // Under rvv_mem_via_lsu the same bytes live in the system memory, so
  // the store is read back from there: 0x2000's 128-bit word, lanes 0-15.
  if ((rvv_r2r3_via_lsu ? r2r3_sys_lo(19'h200) : `RVV_MEM.mem[16'h0400]) === 64'h0000_0016_0000_000B &&
      (rvv_r2r3_via_lsu ? r2r3_sys_hi(19'h200) : `RVV_MEM.mem[16'h0401]) === 64'h0000_002C_0000_0021 &&
      `CPU_TOP.x_aq_top_0.x_aq_core.cp0_idu_vs === 2'b11) begin
    $display("RVV_R2_PASS");
  end
  else begin
    $fatal(1, "RVV_R2_FAIL out0=%h out1=%h",
           (rvv_r2r3_via_lsu ? r2r3_sys_lo(19'h200) : `RVV_MEM.mem[16'h0400]),
           (rvv_r2r3_via_lsu ? r2r3_sys_hi(19'h200) : `RVV_MEM.mem[16'h0401]));
  end
  end
  $finish;
end
`endif


endmodule
