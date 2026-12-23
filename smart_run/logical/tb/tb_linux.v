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

endmodule
