// tb_linux.v -- cycle-driven OpenSBI/Linux/BusyBox RTL bring-up harness.
//
// The top is compiled without --timing: sim_linux.cpp toggles clk_i and the
// Verilog here runs pure clocked logic.  It loads a self-contained OpenSBI
// FW_PAYLOAD image (embedded FDT + Linux Image + initramfs) at the 0x80000000
// SRAM alias, drives reset/JTAG generators internally, snoops UART THR writes
// for the fast console log, and bit-bangs one shell command into UART RX once
// the BusyBox prompt appears.
`timescale 1ns/100ps

`define TB_LINUX_RAM_L tb_linux.x_soc.x_axi_slave128.x_f_spsram_524288x128_L
`define TB_LINUX_UART_THR_WEN tb_linux.x_soc.x_apb.x_uart.x_uart_apb_reg.uart_thr_wen
`define TB_LINUX_UART_WDATA tb_linux.x_soc.x_apb.x_uart.x_uart_apb_reg.endian_wdata
`define TB_LINUX_UART_DR    tb_linux.x_soc.x_apb.x_uart.x_uart_apb_reg.uart_lsr_dr
`define TB_LINUX_CPU_TOP tb_linux.x_soc.x_cpu_sub_system_axi.x_c906_wrapper.x_cpu_top
`define TB_LINUX_CORE    `TB_LINUX_CPU_TOP.x_aq_top_0.x_aq_core
`define TB_LINUX_FIFO    tb_linux.x_soc.x_axi_fifo
`define TB_LINUX_IC      tb_linux.x_soc.x_axi_interconnect
`define TB_LINUX_SLV     tb_linux.x_soc.x_axi_slave128
`define TB_LINUX_BIU     tb_linux.x_soc.x_cpu_sub_system_axi.x_c906_wrapper.x_cpu_top.x_aq_biu_top.x_aq_biu_read_channel

module tb_linux(
  input  wire clk_i,
  output reg  pass_o
);
localparam MAX_BOOT_WORDS = 524288;

reg  [127:0] boot_words [0:MAX_BOOT_WORDS-1];
integer boot_words_n;
integer wi;
integer log_file;

reg [31:0] cyc;
reg rst_n;
reg jrst_n;
reg jclk_r;
reg uart_clk_div;
reg pad_yy_gate_clk_en_b;
wire [7:0] b_pad_gpio_porta;
wire jtg_tdo;
wire uart0_sout;
reg uart_drv;
wire uart0_sin;
reg boot_dbg;

// Reset/JTAG generators: equivalent to the 10 ns clock tb timing (rst_b low
// for 10 cycles, TRST low for 40 cycles, JTAG TCK toggles every 2 cycles).
initial begin
  boot_words_n = 0;
  log_file = $fopen("linux_uart.log", "w");
  cyc = 0;
  rst_n = 1'b1;
  jrst_n = 1'b1;
  jclk_r = 1'b0;
  pad_yy_gate_clk_en_b = 1'b1;
  uart_drv = 1'b1;
  pass_o = 1'b0;
  $value$plusargs("BOOT_WORDS=%d", boot_words_n);
  if (boot_words_n == 0)
    boot_words_n = 364745;
  boot_dbg = $test$plusargs("BOOT_DBG");
  $display("TB_LINUX: loading linux_boot.hex (%0d words)", boot_words_n);
  for (wi = 0; wi < MAX_BOOT_WORDS; wi = wi + 1)
    boot_words[wi] = 128'b0;
  $readmemh("linux_boot.hex", boot_words);
  for (wi = 0; wi < boot_words_n; wi = wi + 1) begin
    `TB_LINUX_RAM_L.ram0.mem[wi]  = boot_words[wi][7:0];
    `TB_LINUX_RAM_L.ram1.mem[wi]  = boot_words[wi][15:8];
    `TB_LINUX_RAM_L.ram2.mem[wi]  = boot_words[wi][23:16];
    `TB_LINUX_RAM_L.ram3.mem[wi]  = boot_words[wi][31:24];
    `TB_LINUX_RAM_L.ram4.mem[wi]  = boot_words[wi][39:32];
    `TB_LINUX_RAM_L.ram5.mem[wi]  = boot_words[wi][47:40];
    `TB_LINUX_RAM_L.ram6.mem[wi]  = boot_words[wi][55:48];
    `TB_LINUX_RAM_L.ram7.mem[wi]  = boot_words[wi][63:56];
    `TB_LINUX_RAM_L.ram8.mem[wi]  = boot_words[wi][71:64];
    `TB_LINUX_RAM_L.ram9.mem[wi]  = boot_words[wi][79:72];
    `TB_LINUX_RAM_L.ram10.mem[wi] = boot_words[wi][87:80];
    `TB_LINUX_RAM_L.ram11.mem[wi] = boot_words[wi][95:88];
    `TB_LINUX_RAM_L.ram12.mem[wi] = boot_words[wi][103:96];
    `TB_LINUX_RAM_L.ram13.mem[wi] = boot_words[wi][111:104];
    `TB_LINUX_RAM_L.ram14.mem[wi] = boot_words[wi][119:112];
    `TB_LINUX_RAM_L.ram15.mem[wi] = boot_words[wi][127:120];
  end
  $display("TB_LINUX: loaded");
end

always @(posedge clk_i) begin
  cyc <= cyc + 1;
  rst_n <= ~((cyc >= 10) && (cyc < 20));
  jrst_n <= ~((cyc >= 40) && (cyc < 80));
  if ((cyc & 32'd3) == 32'd0)
    jclk_r <= ~jclk_r;
end

soc #(.RVBA(40'h80000000)) x_soc (
  .i_pad_clk           ( clk_i                ),
  .b_pad_gpio_porta    ( b_pad_gpio_porta     ),
  .i_pad_jtg_trst_b    ( jrst_n               ),
  .i_pad_jtg_nrst_b    ( rst_n                ),
  .i_pad_jtg_tclk      ( jclk_r               ),
  .i_pad_jtg_tdi       ( 1'b0                 ),
  .i_pad_jtg_tms       ( 1'b0                 ),
  .i_pad_uart0_sin     ( uart0_sin            ),
  .o_pad_jtg_tdo       ( jtg_tdo              ),
  .o_pad_uart0_sout    ( uart0_sout           ),
  .i_pad_rst_b         ( rst_n                )
);

assign uart0_sin = uart_drv;

// UART THR snoop + shell protocol.
integer prompt_idx;
integer resp_idx;
reg prompt_seen;
reg shell_seen;
reg [7:0] ch;
always @(posedge clk_i) begin
  if (rst_n && `TB_LINUX_UART_THR_WEN) begin
    ch = `TB_LINUX_UART_WDATA[7:0];
    $write("%c", ch);
    if (log_file) begin
      $fwrite(log_file, "%c", ch);
      $fflush(log_file);
    end

    if (!prompt_seen) begin
      case (prompt_idx)
        0: prompt_idx <= (ch == 8'h43) ? 1 : 0;
        1: prompt_idx <= (ch == 8'h39) ? 2 : 0;
        2: prompt_idx <= (ch == 8'h30) ? 3 : 0;
        3: prompt_idx <= (ch == 8'h36) ? 4 : 0;
        4: prompt_idx <= (ch == 8'h3e) ? 5 : 0;
        5: begin prompt_idx <= 0; if (ch == 8'h20) prompt_seen <= 1'b1; end
      endcase
    end else if (!shell_seen) begin
      case (resp_idx)
        0:  resp_idx <= (ch == 8'h43) ? 1 : 0;
        1:  resp_idx <= (ch == 8'h39) ? 2 : 0;
        2:  resp_idx <= (ch == 8'h30) ? 3 : 0;
        3:  resp_idx <= (ch == 8'h36) ? 4 : 0;
        4:  resp_idx <= (ch == 8'h5f) ? 5 : 0;
        5:  resp_idx <= (ch == 8'h53) ? 6 : 0;
        6:  resp_idx <= (ch == 8'h48) ? 7 : 0;
        7:  resp_idx <= (ch == 8'h45) ? 8 : 0;
        8:  resp_idx <= (ch == 8'h4c) ? 9 : 0;
        9:  resp_idx <= (ch == 8'h4c) ? 10 : 0;
        10: resp_idx <= (ch == 8'h5f) ? 11 : 0;
        11: resp_idx <= (ch == 8'h4f) ? 12 : 0;
        12: begin
          if (ch == 8'h4b) begin
            resp_idx <= 0;
            shell_seen <= 1'b1;
            pass_o <= 1'b1;
            $display("\nTB_LINUX: BusyBox shell accepted the UART command");
            $display("LINUX_SHELL_PASS");
          end else
            resp_idx <= 0;
        end
      endcase
    end
  end
end

// Bit-bang "echo C906_''SHELL_OK\n" into UART RX at 16 clocks/bit.
// The empty-quote pair makes the line-discipline echo differ from the
// shell-produced C906_SHELL_OK marker (quote removal happens only in ash).
reg [7:0] msg [0:20];
reg [2:0] tx_state;
reg [7:0] msg_idx;
reg [3:0] bit_timer;
reg [10:0] gap_cnt;
reg [2:0] bit_idx;
reg [7:0] tx_byte;
integer wait_cnt;
localparam TX_IDLE = 3'd0, TX_START = 3'd1, TX_DATA = 3'd2, TX_STOP = 3'd3, TX_DONE = 3'd4,
           TX_GAP = 3'd5;
// The demo UART has a single-byte RBR (no RX FIFO), so a new start bit while
// the 8250 handler has not yet read RBR overwrites the previous byte.  Wait
// the baseline idle gap and then for the hardware DR bit to clear before
// sending each byte.  The per-bit timing (16 clocks) matches divisor 1.
localparam GAP_CYCLES = 1023;

initial begin
  prompt_idx = 0;
  resp_idx = 0;
  prompt_seen = 1'b0;
  shell_seen = 1'b0;
  tx_state = TX_IDLE;
  msg_idx = 8'd0;
  bit_timer = 4'd0;
  gap_cnt = 11'd0;
  bit_idx = 3'd0;
  tx_byte = 8'h00;
  wait_cnt = 0;
  msg[0]  = "e"; msg[1]  = "c"; msg[2]  = "h"; msg[3]  = "o";
  msg[4]  = " "; msg[5]  = "C"; msg[6]  = "9"; msg[7]  = "0";
  msg[8]  = "6"; msg[9]  = "_"; msg[10] = 8'h27; msg[11] = 8'h27;
  msg[12] = "S"; msg[13] = "H"; msg[14] = "E"; msg[15] = "L";
  msg[16] = "L"; msg[17] = "_"; msg[18] = "O"; msg[19] = "K";
  msg[20] = 8'h0a;
end

always @(posedge clk_i) begin
  case (tx_state)
    TX_IDLE: begin
      uart_drv <= 1'b1;
      if (prompt_seen) begin
        if (wait_cnt >= 2000) begin
          wait_cnt <= 0;
          if (boot_dbg)
            $display("TB_TX cyc=%0d idx=%0d byte=%h", cyc, msg_idx, msg[0]);
          tx_byte <= msg[0];
          msg_idx <= 8'd0;
          bit_timer <= 4'd15;
          uart_drv <= 1'b0;
          tx_state <= TX_START;
        end else
          wait_cnt <= wait_cnt + 1;
      end
    end
    TX_START: begin
      if (bit_timer == 4'd0) begin
        bit_idx <= 3'd0;
        uart_drv <= tx_byte[0];
        bit_timer <= 4'd15;
        tx_state <= TX_DATA;
      end else
        bit_timer <= bit_timer - 1'b1;
    end
    TX_DATA: begin
      if (bit_timer == 4'd0) begin
        if (bit_idx == 3'd7) begin
          uart_drv <= 1'b1;
          bit_timer <= 4'd15;
          tx_state <= TX_STOP;
        end else begin
          bit_idx <= bit_idx + 1'b1;
          uart_drv <= tx_byte[bit_idx + 1'b1];
          bit_timer <= 4'd15;
        end
      end else
        bit_timer <= bit_timer - 1'b1;
    end
    TX_STOP: begin
      if (bit_timer == 4'd0) begin
        if (msg_idx == 8'd20) begin
          uart_drv <= 1'b1;
          tx_state <= TX_DONE;
        end else begin
          msg_idx <= msg_idx + 1'b1;
          tx_byte <= msg[msg_idx + 1'b1];
          gap_cnt <= GAP_CYCLES[10:0];
          uart_drv <= 1'b1;
          tx_state <= TX_GAP;
        end
      end else
        bit_timer <= bit_timer - 1'b1;
    end
    TX_GAP: begin
      uart_drv <= 1'b1;
      if ((gap_cnt == 11'd0) && !`TB_LINUX_UART_DR) begin
        if (boot_dbg)
          $display("TB_TX cyc=%0d idx=%0d byte=%h", cyc, msg_idx, tx_byte);
        bit_timer <= 4'd15;
        uart_drv <= 1'b0;
        tx_state <= TX_START;
      end else if (gap_cnt != 11'd0)
        gap_cnt <= gap_cnt - 1'b1;
    end
    default: begin
      uart_drv <= 1'b1;
    end
  endcase
end


// Optional bus transaction trace window (+TR_FROM/+TR_TO) during +BOOT_DBG.
integer tr_from, tr_to;
initial begin
  tr_from = 0;
  tr_to = 0;
  $value$plusargs("TR_FROM=%d", tr_from);
  $value$plusargs("TR_TO=%d", tr_to);
end
always @(posedge clk_i) begin
  if (boot_dbg && rst_n && (cyc >= tr_from) && (cyc < tr_to)) begin
    if (tb_linux.x_soc.biu_pad_arvalid && `TB_LINUX_FIFO.fifo_biu_arready)
      $display("TR cyc=%0d CPU_AR a=%h ca=%h len=%0d id=%h", cyc,
        tb_linux.x_soc.biu_pad_araddr, tb_linux.x_soc.biu_pad_arcache,
        tb_linux.x_soc.biu_pad_arlen, tb_linux.x_soc.biu_pad_arid);
    if (`TB_LINUX_SLV.arvalid_s0 && `TB_LINUX_SLV.arready_s0)
      $display("TR cyc=%0d SLV_AR a=%h len=%0d id=%h", cyc,
        `TB_LINUX_SLV.araddr_s0, `TB_LINUX_SLV.arlen_s0, `TB_LINUX_SLV.arid_s0);
    if (`TB_LINUX_SLV.rvalid_s0 && `TB_LINUX_SLV.rready_s0)
      $display("TR cyc=%0d SLV_R id=%h last=%b d0=%h", cyc,
        `TB_LINUX_SLV.rid_s0, `TB_LINUX_SLV.rlast_s0, `TB_LINUX_SLV.rdata_s0[31:0]);
    if (tb_linux.x_soc.pad_biu_rvalid && tb_linux.x_soc.biu_pad_rready)
      $display("TR cyc=%0d CPU_R last=%b d0=%h", cyc,
        tb_linux.x_soc.pad_biu_rlast, tb_linux.x_soc.pad_biu_rdata[31:0]);
    if (tb_linux.x_soc.biu_pad_awvalid && tb_linux.x_soc.pad_biu_awready)
      $display("TR cyc=%0d CPU_AW a=%h len=%0d id=%h", cyc,
        tb_linux.x_soc.biu_pad_awaddr, tb_linux.x_soc.biu_pad_awlen,
        tb_linux.x_soc.biu_pad_awid);
    if (`TB_LINUX_SLV.awvalid_s0 && `TB_LINUX_SLV.awready_s0)
      $display("TR cyc=%0d SLV_AW a=%h len=%0d id=%h", cyc,
        `TB_LINUX_SLV.awaddr_s0, `TB_LINUX_SLV.awlen_s0, `TB_LINUX_SLV.awid_s0);
    if (`TB_LINUX_SLV.wvalid_s0 && `TB_LINUX_SLV.wready_s0)
      $display("TR cyc=%0d SLV_W last=%b id=%h", cyc,
        `TB_LINUX_SLV.wlast_s0, `TB_LINUX_SLV.wid_s0);
    if (`TB_LINUX_SLV.bvalid_s0 && `TB_LINUX_SLV.bready_s0)
      $display("TR cyc=%0d SLV_B id=%h", cyc, `TB_LINUX_SLV.bid_s0);
    if (tb_linux.x_soc.pad_biu_bvalid && tb_linux.x_soc.biu_pad_bready)
      $display("TR cyc=%0d CPU_B id=%h", cyc, tb_linux.x_soc.pad_biu_bid);
  end
end

integer dbg_apb;
integer dbg_step;
reg [31:0] dbg_next;
initial begin
  dbg_apb = 0;
  dbg_step = 5000;
  dbg_next = 0;
  $value$plusargs("DBG_STEP=%d", dbg_step);
end
always @(posedge clk_i) begin
  if (boot_dbg && rst_n &&
      tb_linux.x_soc.x_apb.apb_uart_psel &&
      tb_linux.x_soc.x_apb.apb_xx_penable) begin
    if (dbg_apb < 120) begin
      $display("APB cyc=%0d paddr=%h wr=%b wdata=%h rdata=%h uart_psel=%b",
        cyc, tb_linux.x_soc.x_apb.apb_xx_paddr,
        tb_linux.x_soc.x_apb.apb_xx_pwrite,
        tb_linux.x_soc.x_apb.apb_xx_pwdata,
        tb_linux.x_soc.x_apb.uart_apb_prdata,
        tb_linux.x_soc.x_apb.apb_uart_psel);
      dbg_apb <= dbg_apb + 1;
    end
  end
end

// Optional bring-up trace (+BOOT_DBG).
integer dbg_ret;
integer st_ret, st_ar, st_rbeat, st_ichit, st_dchit, st_icreq, st_dcreq;
integer st_arhit, st_arnohit;
initial begin
  dbg_ret = 0;
  st_ret = 0; st_ar = 0; st_rbeat = 0; st_ichit = 0; st_dchit = 0;
  st_icreq = 0; st_dcreq = 0; st_arhit = 0; st_arnohit = 0;
end
always @(posedge clk_i) begin
  if (boot_dbg && rst_n) begin
    if (`TB_LINUX_CPU_TOP.core0_pad_retire) st_ret <= st_ret + 1;
    if (tb_linux.x_soc.biu_pad_arvalid && `TB_LINUX_FIFO.fifo_biu_arready) begin
      st_ar <= st_ar + 1;
      if (`TB_LINUX_FIFO.araddr_hit) st_arhit <= st_arhit + 1;
      else st_arnohit <= st_arnohit + 1;
    end
    if (`TB_LINUX_SLV.rvalid_s0 && `TB_LINUX_SLV.rready_s0) st_rbeat <= st_rbeat + 1;
    if (`TB_LINUX_CORE.x_aq_ifu_top.x_aq_ifu_icache.icache_hit_vld) st_ichit <= st_ichit + 1;
    if (`TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_cache_hit) st_dchit <= st_dchit + 1;
    if (`TB_LINUX_CORE.x_aq_ifu_top.x_aq_ifu_icache.icache_miss_req) st_icreq <= st_icreq + 1;
    if (cyc >= dbg_next) begin
      $display("DBG cyc=%0d ifpc=%h ret=%0d ar=%0d ahit=%0d anohit=%0d rbeat=%0d icht=%0d ireq=%0d dcht=%0d icache=%b dcache=%b araddr=%h arcache=%h rdly=%h",
        cyc,
        `TB_LINUX_CORE.x_aq_ifu_top.x_aq_ifu_pcgen.pcgen_ifpc,
        st_ret, st_ar, st_arhit, st_arnohit, st_rbeat, st_ichit, st_icreq, st_dchit,
        `TB_LINUX_CORE.cp0_ifu_icache_en,
        `TB_LINUX_CORE.cp0_lsu_dcache_en,
        tb_linux.x_soc.biu_pad_araddr,
        tb_linux.x_soc.biu_pad_arcache,
        tb_linux.x_soc.x_apb.x_bus_delay.bus_delay_counter);
      dbg_next <= cyc + dbg_step;
      st_ret <= 0; st_ar <= 0; st_arhit <= 0; st_arnohit <= 0;
      st_rbeat <= 0; st_ichit <= 0; st_dchit <= 0; st_icreq <= 0;
    end
    if (`TB_LINUX_CPU_TOP.core0_pad_retire && dbg_ret < 20) begin
      $display("DBG retire cyc=%0d pc=%h", cyc, `TB_LINUX_CPU_TOP.core0_pad_retire_pc);
      dbg_ret <= dbg_ret + 1;
    end
  end
end

// ---------------------------------------------------------------------------
// Stall detector + retired-PC ring buffer.
//
// A bring-up program can wedge the core: no instruction retires for a very
// long time.  Keeping the last retired PCs makes the stall location
// identifiable from the log alone.  The ring is dumped in chronological
// order as (ret_pc_idx + k) & 63: k=0 is the oldest entry, k=63 is the
// newest retired PC (the instruction that completed just before the stall).
// HANG_DETECTED reports ring_wr=<ret_pc_idx>, the rotation base.
// ---------------------------------------------------------------------------
reg  [31:0] ret_pc_ring [0:63];
integer ret_pc_idx;
integer ret_total;
integer ret_sample;
integer hang_throttle;
integer k;
reg [31:0] last_retire_cyc;

initial begin
  ret_pc_idx = 0;
  ret_total = 0;
  ret_sample = 0;
  hang_throttle = 0;
  last_retire_cyc = 32'd0;
  for (k = 0; k < 64; k = k + 1)
    ret_pc_ring[k] = 32'hffff_ffff;
end

// ---------------------------------------------------------------------------
// FP write-back event ring.  Records dispatch/create, wb0/wb1, forward,
// response, flush/trap/squash events so the last 512 events before a hang
// show exactly why a WBT entry was left with wb=0.  ev_pc is the IF-stage
// pcgen_ifpc (fetch context), NOT the dispatched instruction's PC.
// ---------------------------------------------------------------------------
integer ev_wr;
integer ev_i;
integer ev_j;
reg [31:0] ev_cyc [0:511];
reg [31:0] ev_flags [0:511];
reg [63:0] ev_d1 [0:511];
reg [63:0] ev_d2 [0:511];
reg [31:0] ev_pc [0:511];

initial begin
  ev_wr = 0;
  for (ev_i = 0; ev_i < 512; ev_i = ev_i + 1) begin
    ev_cyc[ev_i] = 32'd0;
    ev_flags[ev_i] = 32'd0;
    ev_d1[ev_i] = 64'd0;
    ev_d2[ev_i] = 64'd0;
    ev_pc[ev_i] = 32'd0;
  end
end

wire ev_hit = rst_n && (
    `TB_LINUX_CORE.x_aq_vidu_top.ctrl_wbt_fp_dis_inst_vld
 || `TB_LINUX_CORE.vpu_vidu_wbt_fp_wb0_vld
 || `TB_LINUX_CORE.vpu_vidu_wbt_fp_wb1_vld
 || `TB_LINUX_CORE.legacy_fp_fwd_vld
 || `TB_LINUX_CORE.fp_ld_arb_fwd_vld
 || `TB_LINUX_CORE.fp_ld_arb_wb_vld
 || `TB_LINUX_CORE.fp_ld_resp_vld
 || `TB_LINUX_CORE.rtu_vidu_flush_wbt
 || `TB_LINUX_CORE.rtu_yy_xx_async_flush
 || `TB_LINUX_CORE.rtu_yy_xx_flush
 || `TB_LINUX_CORE.rtu_yy_xx_flush_fe
 || `TB_LINUX_CORE.rtu_yy_xx_expt_vld
 || `TB_LINUX_CORE.rvv_unit_trap_valid
 || `TB_LINUX_CORE.rvv_lsu_seq_trap
 || `TB_LINUX_CORE.lsu_fp_squash
 || `TB_LINUX_CORE.rvv_swb_fp_active
);

always @(posedge clk_i) begin
  if (ev_hit) begin
    ev_cyc[ev_wr] <= cyc;
    ev_flags[ev_wr] <= {
      6'b0,
      `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_ctrl_fp.ctrl_dis_dstf_waw,
      `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_ctrl_fp.ctrl_dis_srcf_raw,
      `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_ctrl_fp.ctrl_dis_fp_stall,
      `TB_LINUX_CORE.vpu_vidu_vex1_fp_stall,
      `TB_LINUX_CORE.rvv_vf_fp_stall,
      `TB_LINUX_CORE.lsu_vlsu_func[10],
      `TB_LINUX_CORE.lsu_vlsu_expt_vld,
      `TB_LINUX_CORE.lsu_vlsu_data_vld,
      `TB_LINUX_CORE.x_aq_vidu_top.dp_wbt_fp_dstv_type,
      `TB_LINUX_CORE.rvv_swb_fp_active,
      `TB_LINUX_CORE.lsu_fp_squash,
      `TB_LINUX_CORE.rvv_lsu_seq_trap,
      `TB_LINUX_CORE.rvv_unit_trap_valid,
      `TB_LINUX_CORE.rtu_yy_xx_expt_vld,
      `TB_LINUX_CORE.rtu_yy_xx_flush_fe,
      `TB_LINUX_CORE.rtu_yy_xx_flush,
      `TB_LINUX_CORE.rtu_yy_xx_async_flush,
      `TB_LINUX_CORE.rtu_vidu_flush_wbt,
      `TB_LINUX_CORE.fp_ld_resp_vld,
      `TB_LINUX_CORE.fp_ld_arb_wb_vld,
      `TB_LINUX_CORE.fp_ld_arb_fwd_vld,
      `TB_LINUX_CORE.legacy_fp_fwd_vld,
      `TB_LINUX_CORE.vpu_vidu_wbt_fp_wb1_vld,
      `TB_LINUX_CORE.vpu_vidu_wbt_fp_wb0_vld,
      `TB_LINUX_CORE.x_aq_vidu_top.dp_wbt_fp_dstv_vld,
      `TB_LINUX_CORE.x_aq_vidu_top.ctrl_wbt_fp_dis_inst_vld
    };
    ev_d1[ev_wr] <= {
      5'b0,
      `TB_LINUX_CORE.x_aq_vidu_top.wbt_ctrl_fp_srcv2_info,
      `TB_LINUX_CORE.x_aq_vidu_top.wbt_ctrl_fp_srcv1_info,
      `TB_LINUX_CORE.x_aq_vidu_top.wbt_ctrl_fp_srcv0_info,
      `TB_LINUX_CORE.vpu_vidu_fp_wb_reg,
      `TB_LINUX_CORE.lsu_vlsu_dest_reg,
      `TB_LINUX_CORE.fp_ld_arb_wb_reg,
      `TB_LINUX_CORE.fp_ld_arb_fwd_reg,
      `TB_LINUX_CORE.x_aq_vidu_top.vpu_vidu_wbt_fp_wb1_reg,
      `TB_LINUX_CORE.x_aq_vidu_top.vpu_vidu_wbt_fp_wb0_reg,
      `TB_LINUX_CORE.x_aq_vidu_top.dp_wbt_fp_dstv_reg,
      `TB_LINUX_CORE.x_aq_vidu_top.dp_wbt_fp_dstv_type,
      4'b0
    };
    ev_d2[ev_wr] <= {
      7'b0,
      `TB_LINUX_CORE.rvv_swb_reg,
      `TB_LINUX_CORE.x_aq_vidu_top.dp_wbt_fp_srcv2_reg,
      `TB_LINUX_CORE.x_aq_vidu_top.dp_wbt_fp_srcv1_reg,
      `TB_LINUX_CORE.x_aq_vidu_top.dp_wbt_fp_srcv0_reg,
      `TB_LINUX_CORE.x_aq_vidu_top.dp_ctrl_dis_fp_inst_srcf2_vld,
      `TB_LINUX_CORE.x_aq_vidu_top.dp_ctrl_dis_fp_inst_srcf1_vld,
      `TB_LINUX_CORE.x_aq_vidu_top.dp_ctrl_dis_fp_inst_srcf0_vld
    };
    ev_pc[ev_wr] <= `TB_LINUX_CORE.x_aq_ifu_top.x_aq_ifu_pcgen.pcgen_ifpc[31:0];
    ev_wr <= (ev_wr == 511) ? 0 : ev_wr + 1;
  end
end

always @(posedge clk_i) begin
  if (rst_n) begin
    if (`TB_LINUX_CPU_TOP.core0_pad_retire) begin
      ret_pc_ring[ret_pc_idx] <= `TB_LINUX_CPU_TOP.core0_pad_retire_pc;
      ret_pc_idx <= (ret_pc_idx == 63) ? 0 : ret_pc_idx + 1;
      last_retire_cyc <= cyc;
      ret_total <= ret_total + 1;
      if (ret_sample == 65535) begin
        ret_sample <= 0;
        $display("RETP cyc=%0d pc=%h ret=%0d", cyc,
                 `TB_LINUX_CPU_TOP.core0_pad_retire_pc, ret_total);
      end
      else begin
        ret_sample <= ret_sample + 1;
      end
    end
    if (hang_throttle == 0 && cyc > 32'd10000000 &&
        (cyc - last_retire_cyc) > 32'd1000000) begin
      hang_throttle = 2000000;
      $display("HANG_DETECTED cyc=%0d last_retire_cyc=%0d idle=%0d ifpc=%h ring_wr=%0d",
               cyc, last_retire_cyc, cyc - last_retire_cyc,
               `TB_LINUX_CORE.x_aq_ifu_top.x_aq_ifu_pcgen.pcgen_ifpc,
               ret_pc_idx);
      for (k = 0; k < 64; k = k + 1)
        $display("HANG_RETPC %0d pc=%h", k, ret_pc_ring[(ret_pc_idx + k) & 63]);
      $display("HANG_LSU dc_inst_vld=%b dc_ld_amo_inst=%b dc_cache_hit=%b dc_cache_miss=%b dc_alias_hit=%b dc_lfb_create_en=%b dc_req_vld=%b dc_st_inst=%b dc_stb_wait_lfb=%b",
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_inst_vld,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_ld_amo_inst,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_cache_hit,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_cache_miss,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_alias_hit,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_lfb_create_en,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_req_vld,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_st_inst,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_stb_wait_lfb);
      $display("HANG_DC ld_reply=%b reply=%b ld_data_vld=%b squash=%b vls=%b ld_inst=%b expt=%b st_reply=%b lfb_full=%b lfb_hit_idx=%b lfb_data_vld=%b lfb_hit_addr=%b lfb_uncmplt_vreg=%b",
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_ld_reply,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_reply,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_ld_data_vld,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_squash_now,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_vls,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_ld_inst,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_expt_vld,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_st_reply,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.lfb_dc_full,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.lfb_dc_hit_idx,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.lfb_dc_data_vld,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.lfb_dc_hit_addr,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.lfb_dc_uncmplt_vreg);
      $display("HANG_STB ready=%b full=%b hit_idx=%b hit_not_ready=%b multi_or_part=%b fwd_vld=%b hit_dca=%b hit_addr=%b pop_en=%b e0=%h e1=%h e2=%h e3=%h",
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_stb.stb_dc_ready,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_stb.stb_full,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_stb.stb_dc_hit_idx,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_stb.stb_dc_hit_not_ready,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_stb.stb_dc_multi_or_part_hit,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_stb.stb_dc_fwd_vld,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_stb.stb_dc_hit_dca,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_stb.stb_dc_hit_addr,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_stb.stb_dc_pop_en,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_stb.x_aq_lsu_stb_entry_0.stb_cur_state,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_stb.x_aq_lsu_stb_entry_1.stb_cur_state,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_stb.x_aq_lsu_stb_entry_2.stb_cur_state,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_stb.x_aq_lsu_stb_entry_3.stb_cur_state);
      // DC state machine and the arbitration that can keep it from
      // completing a load: dc_cur_state (IDLE/DCS/FRZ/REPLY), the reply
      // grant, the two arbiters that can hold the dcache (LFB, RDL) and
      // the misaligned-split path.
      $display("HANG_DC2 cur_state=%h ptw=%b req_vld=%b inst_vld=%b reply=%b wakeup=%b ag_stall=%b ag_ptw=%b ag_inst=%b arb_dc_grant=%b lfb_sel=%b rdl_sel=%b split=%b sfirst=%b ssecond=%b mb_ready=%b mb_rdata=%b squash=%b",
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_cur_state,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_ptw,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_req_vld,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_inst_vld,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_reply,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_wakeup,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_ag_stall,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.ag_ptw_vld,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_ag.ag_dc_inst_vld,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_arb.arb_dc_grant,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_arb.lfb_arb_dcache_sel,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_arb.rdl_arb_dcache_sel,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_split,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_split_first,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_split_second,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.mb_dc_ready,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.mb_dc_rdata_ready,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_dc.dc_squash_now);
      $display("HANG_DC3 rdl_state=%h rdl_idle=%b rdl_req=%b rdl_dc_sel=%b lfb_full=%b lfb_dc_full=%b lfb_e0=%h lfb_e1=%h lfb_e2=%h lfb_e3=%h",
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_rdl.rdl_cur_state,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_rdl.rdl_cur_idle,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_rdl.rdl_req,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_rdl.rdl_dc_sel,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_lfb.lfb_full,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_lfb.lfb_dc_full,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_lfb.x_aq_lsu_lfb_entry_0.lfb_cur_state,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_lfb.x_aq_lsu_lfb_entry_1.lfb_cur_state,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_lfb.x_aq_lsu_lfb_entry_2.lfb_cur_state,
               `TB_LINUX_CORE.x_aq_lsu_top.x_aq_lsu_lfb.x_aq_lsu_lfb_entry_3.lfb_cur_state);
      // Bus-side view: the AXI read FIFO, the interconnect response
      // arbitration and the SRAM slave FSM.  A frozen core with a full FIFO
      // and a non-IDLE slave points at the read path, not at the LSU.
      $display("HANG_AXI fifo_vld=%h fifo_cptr=%h fifo_pptr=%h fifo_cdone=%h fifo_arready=%b fifo_pad_arvalid=%b fifo_pad_biu_arready=%b",
               `TB_LINUX_FIFO.entry_vld,
               `TB_LINUX_FIFO.create_ptr,
               `TB_LINUX_FIFO.pop_ptr,
               `TB_LINUX_FIFO.counter_done,
               `TB_LINUX_FIFO.fifo_biu_arready,
               `TB_LINUX_FIFO.fifo_pad_arvalid,
               `TB_LINUX_FIFO.pad_biu_arready);
      $display("HANG_IC rd0=%b rd1=%b rd2=%b rd3=%b rsel0=%b rv_s0=%b rr_s0=%b rl_s0=%b",
               `TB_LINUX_IC.read_done0,
               `TB_LINUX_IC.read_done1,
               `TB_LINUX_IC.read_done2,
               `TB_LINUX_IC.read_done3,
               `TB_LINUX_IC.rsel0,
               `TB_LINUX_IC.rvalid_s0,
               `TB_LINUX_IC.rready_s0,
               `TB_LINUX_IC.rlast_s0);
      $display("HANG_SLV state=%h arready=%b arvalid=%b rvalid=%b rlast=%b arlen=%h read_step=%h write_step=%h mem_addr=%h mem_cen=%b",
               `TB_LINUX_SLV.cur_state,
               `TB_LINUX_SLV.arready_s0,
               `TB_LINUX_SLV.arvalid_s0,
               `TB_LINUX_SLV.rvalid_s0,
               `TB_LINUX_SLV.rlast_s0,
               `TB_LINUX_SLV.arlen,
               `TB_LINUX_SLV.read_step,
               `TB_LINUX_SLV.write_step,
               `TB_LINUX_SLV.mem_addr,
               `TB_LINUX_SLV.mem_cen);
      $display("HANG_BIU arbuf=%b rbuf=%b arvalid=%b arready=%b",
               `TB_LINUX_BIU.arbuf_vld,
               `TB_LINUX_BIU.rbuf_vld,
               `TB_LINUX_BIU.biu_pad_arvalid,
               `TB_LINUX_BIU.pad_biu_arready);
      // Pipeline-side view: is the core halted, in WFI, stalled on FP
      // dispatch, or waiting for an instruction that never completes?
      $display("HANG_RTU halted=%b in_lpmd=%b int_vld=%b no_retire=%b pipe_empty=%b flush=%b commit=%b expt=%b retire=%b",
               `TB_LINUX_CORE.x_aq_rtu_top.rtu_pad_halted,
               `TB_LINUX_CORE.x_aq_rtu_top.cp0_rtu_in_lpmd,
               `TB_LINUX_CORE.x_aq_rtu_top.cp0_rtu_int_vld,
               `TB_LINUX_CORE.x_aq_rtu_top.rtu_cpu_no_retire,
               `TB_LINUX_CORE.x_aq_rtu_top.rtu_idu_pipeline_empty,
               `TB_LINUX_CORE.x_aq_rtu_top.rtu_yy_xx_flush,
               `TB_LINUX_CORE.x_aq_rtu_top.rtu_idu_commit,
               `TB_LINUX_CORE.x_aq_rtu_top.rtu_yy_xx_expt_vld,
               `TB_LINUX_CORE.x_aq_rtu_top.rtu_pad_retire);
      $display("HANG_FP vex1_stall=%b leg_vex1=%b hold_busy=%b adp_full=%b arb_cnt=%0d arb_rd=%0d arb_wr=%0d arb_resp=%b arb_vpufwd=%b arb_pass=%b arb_head=%b adp_cnt=%0d gpr_wb_req=%b gpr_wb_grnt=%b",
               `TB_LINUX_CORE.vpu_vidu_vex1_fp_stall,
               `TB_LINUX_CORE.legacy_fp_vex1_stall,
               `TB_LINUX_CORE.fp_ld_arb_hold_busy,
               `TB_LINUX_CORE.fp_lsu_adapter_full,
               `TB_LINUX_CORE.x_aq_fp_ld_wb_arb.cnt,
               `TB_LINUX_CORE.x_aq_fp_ld_wb_arb.rd_ptr,
               `TB_LINUX_CORE.x_aq_fp_ld_wb_arb.wr_ptr,
               `TB_LINUX_CORE.x_aq_fp_ld_wb_arb.resp_vld,
               `TB_LINUX_CORE.x_aq_fp_ld_wb_arb.vpu_fwd_vld,
               `TB_LINUX_CORE.x_aq_fp_ld_wb_arb.pass,
               `TB_LINUX_CORE.x_aq_fp_ld_wb_arb.head_present,
               `TB_LINUX_CORE.x_aq_fp_lsu_adapter.cnt,
               `TB_LINUX_CORE.vpu_rtu_gpr_wb_req,
               `TB_LINUX_CORE.rtu_vpu_gpr_wb_grnt);
      $display("HANG_RVV wbt_fp_no_wb=%b wbt_fp_dis=%b swb_req=%b swb_fp=%b swb_ready=%b unit_busy=%b mem_busy=%b lsu_pend=%b idu_ready=%b vf_stall=%b",
               `TB_LINUX_CORE.x_aq_vidu_top.wbt_top_fp_gpr_no_wb,
               `TB_LINUX_CORE.x_aq_vidu_top.ctrl_wbt_fp_dis_inst_vld,
               `TB_LINUX_CORE.rvv_swb_req,
               `TB_LINUX_CORE.rvv_swb_fp,
               `TB_LINUX_CORE.rvv_swb_ready,
               `TB_LINUX_CORE.rvv_unit_busy,
               `TB_LINUX_CORE.rvv_mem_busy,
               `TB_LINUX_CORE.rvv_lsu_seq_pend,
               `TB_LINUX_CORE.idu_rvv_ready,
               `TB_LINUX_CORE.rvv_vf_fp_stall);
      $display("HANG_WBT wb=%h cnt=%h type=%h ce=%h we=%h",
               `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.wb_debug,
               {`TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_31.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_30.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_29.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_28.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_27.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_26.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_25.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_24.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_23.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_22.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_21.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_20.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_19.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_18.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_17.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_16.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_15.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_14.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_13.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_12.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_11.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_10.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_9.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_8.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_7.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_6.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_5.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_4.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_3.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_2.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_1.cnt,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_0.cnt},
               {`TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_31.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_30.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_29.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_28.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_27.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_26.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_25.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_24.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_23.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_22.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_21.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_20.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_19.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_18.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_17.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_16.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_15.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_14.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_13.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_12.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_11.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_10.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_9.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_8.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_7.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_6.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_5.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_4.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_3.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_2.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_1.inst_type,
                `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.x_aq_vidu_vid_wbt_entry_reg_0.inst_type},
               `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.create_en,
               `TB_LINUX_CORE.x_aq_vidu_top.x_aq_vidu_vid_wbt_fp.wb_en);
      $display("HANG_WBT2 wb0=%b/%0d wb1=%b/%0d ctrl_dis=%b dstv_vld=%b dstv_reg=%0d dstv_type=%b wbreg=%0d srcf_vld=%b%b%b srcf_reg=%0d/%0d/%0d srcinfo=%h/%h/%h split_inst=%b split_entry=%b",
               `TB_LINUX_CORE.vpu_vidu_wbt_fp_wb0_vld,
               `TB_LINUX_CORE.vpu_vidu_wbt_fp_wb0_reg,
               `TB_LINUX_CORE.vpu_vidu_wbt_fp_wb1_vld,
               `TB_LINUX_CORE.vpu_vidu_wbt_fp_wb1_reg,
               `TB_LINUX_CORE.x_aq_vidu_top.ctrl_wbt_fp_dis_inst_vld,
               `TB_LINUX_CORE.x_aq_vidu_top.dp_wbt_fp_dstv_vld,
               `TB_LINUX_CORE.x_aq_vidu_top.dp_wbt_fp_dstv_reg,
               `TB_LINUX_CORE.x_aq_vidu_top.dp_wbt_fp_dstv_type,
               `TB_LINUX_CORE.vpu_vidu_fp_wb_reg,
               `TB_LINUX_CORE.x_aq_vidu_top.dp_ctrl_dis_fp_inst_srcf2_vld,
               `TB_LINUX_CORE.x_aq_vidu_top.dp_ctrl_dis_fp_inst_srcf1_vld,
               `TB_LINUX_CORE.x_aq_vidu_top.dp_ctrl_dis_fp_inst_srcf0_vld,
               `TB_LINUX_CORE.x_aq_vidu_top.dp_wbt_fp_srcv0_reg,
               `TB_LINUX_CORE.x_aq_vidu_top.dp_wbt_fp_srcv1_reg,
               `TB_LINUX_CORE.x_aq_vidu_top.dp_wbt_fp_srcv2_reg,
               `TB_LINUX_CORE.x_aq_vidu_top.wbt_ctrl_fp_srcv0_info,
               `TB_LINUX_CORE.x_aq_vidu_top.wbt_ctrl_fp_srcv1_info,
               `TB_LINUX_CORE.x_aq_vidu_top.wbt_ctrl_fp_srcv2_info,
               `TB_LINUX_CORE.x_aq_vidu_top.split_fp_ctrl_inst_vld,
               `TB_LINUX_CORE.x_aq_vidu_top.split_fp_ctrl_entry_vld);
      $display("HANG_EV_WR wr=%0d", ev_wr);
      for (ev_i = 0; ev_i < 512; ev_i = ev_i + 1) begin
        ev_j = (ev_wr + ev_i) & 511;
        $display("HANG_EV %0d cyc=%0d flg=%h pc=%h d1=%h d2=%h",
                 ev_i, ev_cyc[ev_j], ev_flags[ev_j], ev_pc[ev_j],
                 ev_d1[ev_j], ev_d2[ev_j]);
      end
    end
    if (hang_throttle != 0)
      hang_throttle <= hang_throttle - 1;
  end
end

endmodule
