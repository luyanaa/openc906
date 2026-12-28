`timescale 1ns/1ps
// VS is a single architectural field shared by mstatus/sstatus. Exercise
// software aliases, reset-Off and retirement dirty updates with clock gating,
// including vsetvli/vsetivli completion without the register-vsetvl DP strobe.
// Also checks that when misa.V capability is off, VS is read-only Off and
// dirty updates are masked.
module tb_aq_cp0_trap_csr;
reg clk=0, cpurst_b=1, mwe=0, swe=0, dirty=0, dirty_dp=0;
reg misa_v=1'b1;
reg [63:0] wdata=0;
wire [63:0] mstatus, sstatus;
wire [1:0] vs;
wire dirty_gate;
reg float_enable=0;
wire float_clk=clk && float_enable;
// Model the low-phase enable latch of the shared CSR clock gate.
always @* if(!clk) float_enable=mwe || swe || dirty_gate;
always #5 clk=~clk;
aq_cp0_trap_csr dut(
 .regs_clk(clk), .regs_flush_clk(clk), .float_clk(float_clk), .cpurst_b(cpurst_b),
 .mstatus_local_en(mwe), .sstatus_local_en(swe), .iui_regs_wdata(wdata),
 .rtu_cp0_vs_dirty_updt(dirty), .rtu_cp0_vs_dirty_updt_dp(dirty_dp),
 .mstatus_value(mstatus), .sstatus_value(sstatus), .cp0_idu_vs(vs),
 .vs_dirty_upd_gate(dirty_gate), .rvv_misa_vector(misa_v),
 .regs_mxl(2'b10), .regs_clintee(1'b0),
 .biu_cp0_me_int(1'b0), .biu_cp0_ms_int(1'b0), .biu_cp0_mt_int(1'b0),
 .biu_cp0_se_int(1'b0), .biu_cp0_ss_int(1'b0), .biu_cp0_st_int(1'b0),
 .dtu_cp0_dcsr_mprven(1'b0), .dtu_cp0_dcsr_prv(2'b0),
 .fcsr_local_en(1'b0), .fflags_local_en(1'b0), .frm_local_en(1'b0),
 .fxcr_local_en(1'b0), .hpcp_cp0_int_vld(1'b0),
 .iui_regs_inst_mret(1'b0), .iui_regs_inst_sret(1'b0),
 .mcause_local_en(1'b0), .medeleg_local_en(1'b0), .mepc_local_en(1'b0),
 .mideleg_local_en(1'b0), .mie_local_en(1'b0), .mip_local_en(1'b0),
 .mscratch_local_en(1'b0), .mtval_local_en(1'b0), .mtvec_local_en(1'b0),
 .scause_local_en(1'b0), .sepc_local_en(1'b0), .sie_local_en(1'b0),
 .sip_local_en(1'b0), .sscratch_local_en(1'b0), .stval_local_en(1'b0),
 .stvec_local_en(1'b0), .rtu_cp0_epc(64'b0), .rtu_cp0_exit_debug(1'b0),
 .rtu_cp0_fs_dirty_updt(1'b0), .rtu_cp0_fs_dirty_updt_dp(1'b0),
 .rtu_cp0_tval(64'b0), .rtu_yy_xx_dbgon(1'b0), .rtu_yy_xx_expt_int(1'b0),
 .rtu_yy_xx_expt_vec(5'b0), .rtu_yy_xx_expt_vld(1'b0));
task check;
 input [1:0] expected;
 begin
  #1;
  if(vs!==expected || mstatus[10:9]!==expected || sstatus[10:9]!==expected)
   $fatal(1,"VS alias expected=%b IDU=%b mstatus=%h sstatus=%h",expected,vs,mstatus,sstatus);
  if(mstatus[63] !== (expected==2'b11) || sstatus[63] !== (expected==2'b11))
   $fatal(1,"SD does not reflect VS dirty");
  if(mstatus[24:23]!==2'b0 || sstatus[24:23]!==2'b0)
   $fatal(1,"VS leaked into reserved status bits");
 end
endtask
task write_vs;
 input supervisor;
 input [1:0] value;
 begin
  @(negedge clk); mwe=!supervisor; swe=supervisor;
  wdata={53'b0,value,9'b0};
  @(negedge clk); mwe=0; swe=0;
  check(value);
 end
endtask
task retire_vector;
 input [1:0] expected;
 input datapath;
 begin
  @(negedge clk); dirty=1; dirty_dp=datapath;
  #1; if(dirty_gate !== (vs==2'b01 || vs==2'b10)) $fatal(1,"VS dirty clock gate");
  @(negedge clk); dirty=0; dirty_dp=0;
  check(expected);
 end
endtask
initial begin
 #1; cpurst_b=0;
 repeat(3) @(negedge clk); cpurst_b=1;
 check(2'b00);
 retire_vector(2'b00,1);
 write_vs(0,2'b01); retire_vector(2'b11,1);
 write_vs(1,2'b10); retire_vector(2'b11,1);
 write_vs(1,2'b00); retire_vector(2'b00,1);
 write_vs(0,2'b01); retire_vector(2'b11,0);
 write_vs(1,2'b10); retire_vector(2'b11,0);
 // Without misa.V, VS is read-only Off: writes and dirty updates are masked.
 misa_v = 1'b0;
 @(negedge clk);
 check(2'b00);
 @(negedge clk); mwe=1; swe=0; wdata={53'b0,2'b11,9'b0};
 @(negedge clk); mwe=0; swe=0;
 check(2'b00);
 @(negedge clk); mwe=0; swe=1; wdata={53'b0,2'b01,9'b0};
 @(negedge clk); mwe=0; swe=0;
 check(2'b00);
 @(negedge clk); dirty=1; dirty_dp=1;
 #1; if(dirty_gate !== 1'b0) $fatal(1,"VS dirty gate with misa.V=0");
 @(negedge clk); dirty=0; dirty_dp=0;
 check(2'b00);
 misa_v = 1'b1;
 #1;
 check(2'b00);
 $display("PASS: aq_cp0_trap_csr VS aliases, Off reset and retire Dirty");
 $finish;
end
endmodule
