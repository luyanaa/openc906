`timescale 1ns/1ps
//======================================================================
// tb_aq_iu_mdu.v
//
// Focused test for the scalar IU MDU adapter.
//
// The adapter is driven through the legacy IDU mul and div EX1 ports.
// Its shared-MDU client port is attached to a behavioural scalar
// responder that implements the fixed aq_rvv_shared_mdu scalar contract
// (one outstanding request, ready independent of valid, response held
// until handshake).  Physical multiply and divide arithmetic is covered
// by the backend unit tests; this test checks the adapter mapping,
// operand normalisation, word sign extension, response metadata,
// writeback holding, flush behaviour and IDU backpressure.
//
// Covered:
//   - MUL, MULW, MULH, MULHU, MULHSU
//   - MULA, MULS, MULAW, MULSW, MULAH, MULSH (legacy encodings)
//   - DIV, DIVU, DIVW, DIVUW, REM, REMU, REMW, REMUW
//   - unsigned word quotient and remainder sign extension
//   - high signed and mixed-sign products
//   - delayed request acceptance, delayed response and delayed grant
//   - back-to-back different operations
//   - capture blocked while busy, flush suppresses capture
//   - pending scalar operation drains across a front-end flush
//======================================================================
module tb_aq_iu_mdu;

// Legacy IDU M function encodings (aq_idu_cfig.h).
localparam [11:0] F_MUL    = 12'b000000100001,
                  F_MULW   = 12'b000000100010,
                  F_MULH   = 12'b000100100001,
                  F_MULHU  = 12'b000110000001,
                  F_MULHSU = 12'b000101000001,
                  F_MULA   = 12'b000000101001,
                  F_MULAH  = 12'b000000101100,
                  F_MULAW  = 12'b000000101010,
                  F_MULS   = 12'b000000110001,
                  F_MULSW  = 12'b000000110010,
                  F_MULSH  = 12'b000000110100,
                  F_DIV    = 12'b000000000110,
                  F_DIVU   = 12'b000000000010,
                  F_DIVW   = 12'b000000000111,
                  F_DIVUW  = 12'b000000000011,
                  F_REM    = 12'b000000000100,
                  F_REMU   = 12'b000000000000,
                  F_REMW   = 12'b000000000101,
                  F_REMUW  = 12'b000000000001;

reg         clk;
reg         cpurst_b;
reg         rtu_yy_xx_flush_fe;
reg         idu_iu_ex1_mult_sel;
reg         idu_iu_ex1_mult_dp_sel;
reg         idu_iu_ex1_div_sel;
reg         idu_iu_ex1_div_dp_sel;
reg  [19:0] idu_iu_ex1_func;
reg  [63:0] idu_iu_ex1_src0;
reg  [63:0] idu_iu_ex1_src1;
reg  [63:0] idu_iu_ex1_src2;
reg  [5 :0] idu_iu_ex1_dst_preg;
reg         rtu_iu_mul_wb_grant;
reg         rtu_iu_div_wb_grant;

wire        iu_idu_mult_full;
wire        iu_idu_div_full;
wire        iu_idu_mult_issue_stall;
wire        iu_rtu_ex1_mul_cmplt;
wire        iu_rtu_ex1_mul_cmplt_dp;
wire        iu_rtu_ex1_div_cmplt;
wire        iu_rtu_ex1_div_cmplt_dp;
wire [63:0] iu_rtu_ex3_mul_data;
wire [5 :0] iu_rtu_ex3_mul_preg;
wire        iu_rtu_ex3_mul_wb_vld;
wire [63:0] iu_rtu_div_data;
wire [5 :0] iu_rtu_div_preg;
wire        iu_rtu_div_wb_dp;
wire        iu_rtu_div_wb_vld;
wire        mul_ctrl_no_op;
wire [1 :0] mul_dbginfo;
wire        div_ctrl_no_op;
wire [2 :0] div_dbginfo;

wire        mdu_req_valid;
wire        mdu_req_ready;
wire [3 :0] mdu_req_op;
wire [2 :0] mdu_req_sew;
wire [63:0] mdu_req_a;
wire [63:0] mdu_req_b;
wire [63:0] mdu_req_c;
wire        mdu_resp_valid;
wire        mdu_resp_ready;
wire [63:0] mdu_resp_data;

integer errors;

// expected result for the operation currently being checked
reg [63:0] exp_val;

aq_iu_mdu dut(
  .cpurst_b                (cpurst_b                ),
  .forever_cpuclk          (clk                     ),
  .idu_iu_ex1_div_dp_sel   (idu_iu_ex1_div_dp_sel   ),
  .idu_iu_ex1_div_sel      (idu_iu_ex1_div_sel      ),
  .idu_iu_ex1_dst_preg     (idu_iu_ex1_dst_preg     ),
  .idu_iu_ex1_func         (idu_iu_ex1_func         ),
  .idu_iu_ex1_mult_dp_sel  (idu_iu_ex1_mult_dp_sel  ),
  .idu_iu_ex1_mult_sel     (idu_iu_ex1_mult_sel     ),
  .idu_iu_ex1_src0         (idu_iu_ex1_src0         ),
  .idu_iu_ex1_src1         (idu_iu_ex1_src1         ),
  .idu_iu_ex1_src2         (idu_iu_ex1_src2         ),
  .iu_idu_div_full         (iu_idu_div_full         ),
  .iu_idu_mult_full        (iu_idu_mult_full        ),
  .iu_idu_mult_issue_stall (iu_idu_mult_issue_stall ),
  .iu_rtu_div_data         (iu_rtu_div_data         ),
  .iu_rtu_div_preg         (iu_rtu_div_preg         ),
  .iu_rtu_div_wb_dp        (iu_rtu_div_wb_dp        ),
  .iu_rtu_div_wb_vld       (iu_rtu_div_wb_vld       ),
  .iu_rtu_ex1_div_cmplt    (iu_rtu_ex1_div_cmplt    ),
  .iu_rtu_ex1_div_cmplt_dp (iu_rtu_ex1_div_cmplt_dp ),
  .iu_rtu_ex1_mul_cmplt    (iu_rtu_ex1_mul_cmplt    ),
  .iu_rtu_ex1_mul_cmplt_dp (iu_rtu_ex1_mul_cmplt_dp ),
  .iu_rtu_ex3_mul_data     (iu_rtu_ex3_mul_data     ),
  .iu_rtu_ex3_mul_preg     (iu_rtu_ex3_mul_preg     ),
  .iu_rtu_ex3_mul_wb_vld   (iu_rtu_ex3_mul_wb_vld   ),
  .mdu_req_a               (mdu_req_a               ),
  .mdu_req_b               (mdu_req_b               ),
  .mdu_req_c               (mdu_req_c               ),
  .mdu_req_op              (mdu_req_op              ),
  .mdu_req_ready           (mdu_req_ready           ),
  .mdu_req_sew             (mdu_req_sew             ),
  .mdu_req_valid           (mdu_req_valid           ),
  .mdu_resp_data           (mdu_resp_data           ),
  .mdu_resp_ready          (mdu_resp_ready          ),
  .mdu_resp_valid          (mdu_resp_valid          ),
  .mul_ctrl_no_op          (mul_ctrl_no_op          ),
  .mul_dbginfo             (mul_dbginfo             ),
  .div_ctrl_no_op          (div_ctrl_no_op          ),
  .div_dbginfo             (div_dbginfo             ),
  .rtu_iu_div_wb_grant     (rtu_iu_div_wb_grant     ),
  .rtu_iu_mul_wb_grant     (rtu_iu_mul_wb_grant     ),
  .rtu_yy_xx_flush_fe      (rtu_yy_xx_flush_fe      )
);

//======================================================================
// Shared MDU scalar port behavioural responder
//======================================================================
localparam R_IDLE = 2'd0,
           R_CALC = 2'd1,
           R_RESP = 2'd2;

reg  [1:0]  rstate;
reg         req_ready_r;
reg         resp_valid_r;
reg  [63:0] resp_data_r;
reg  [3 :0] op_l;
reg  [63:0] a_l;
reg  [63:0] b_l;
reg  [63:0] c_l;
reg  [7 :0] rcnt;
reg  [7 :0] ready_cnt;
reg  [7 :0] ready_wait_sel;
reg  [7 :0] resp_delay_sel;

wire ready_gate = (ready_wait_sel == 8'b0) ? 1'b1 : (ready_cnt == 8'b0);

assign mdu_req_ready = req_ready_r && ready_gate;
assign mdu_resp_valid = resp_valid_r;
assign mdu_resp_data = resp_data_r;

// Shared MDU contract arithmetic, e64 scalar.
function [63:0] mdu_calc;
  input [3:0]  op;
  input [63:0] a;
  input [63:0] b;
  input [63:0] c;
  reg [127:0] up;
  reg [127:0] sp;
  begin
    up = {64'b0, a} * {64'b0, b};
    sp = {{64{a[63]}}, a} * {{64{b[63]}}, b};
    case (op)
      4'd0: mdu_calc = up[63:0];
      4'd1: mdu_calc = up[127:64];
      4'd2: mdu_calc = sp[127:64];
      4'd3: begin
        sp = {{64{a[63]}}, a} * {64'b0, b};
        mdu_calc = sp[127:64];
      end
      4'd4: mdu_calc = c + up[63:0];
      4'd5: mdu_calc = c - up[63:0];
      4'd8: mdu_calc = (b == 64'b0) ? 64'hffff_ffff_ffff_ffff
                                    : (a / b);
      4'd9: begin
        if (b == 64'b0)
          mdu_calc = 64'hffff_ffff_ffff_ffff;
        else if (a == 64'h8000_0000_0000_0000 &&
                 b == 64'hffff_ffff_ffff_ffff)
          mdu_calc = 64'h8000_0000_0000_0000;
        else
          mdu_calc = $signed(a) / $signed(b);
      end
      4'd10: mdu_calc = (b == 64'b0) ? a : (a % b);
      4'd11: begin
        if (b == 64'b0)
          mdu_calc = a;
        else if (a == 64'h8000_0000_0000_0000 &&
                 b == 64'hffff_ffff_ffff_ffff)
          mdu_calc = 64'b0;
        else
          mdu_calc = $signed(a) % $signed(b);
      end
      default: mdu_calc = 64'b0;
    endcase
  end
endfunction

// Free-running request-ready cadence: ready_wait_sel low cycles followed
// by one high cycle.  This verifies that the adapter holds the request
// fields stable while the shared port is not ready.
always @(posedge clk or negedge cpurst_b)
begin
  if (!cpurst_b)
    ready_cnt <= 8'b0;
  else if (ready_wait_sel != 8'b0) begin
    if (ready_cnt >= ready_wait_sel)
      ready_cnt <= 8'b0;
    else
      ready_cnt <= ready_cnt + 8'b1;
  end
  else
    ready_cnt <= 8'b0;
end

always @(posedge clk or negedge cpurst_b)
begin
  if (!cpurst_b) begin
    rstate       <= R_IDLE;
    req_ready_r  <= 1'b1;
    resp_valid_r <= 1'b0;
    resp_data_r  <= 64'b0;
    op_l         <= 4'b0;
    a_l          <= 64'b0;
    b_l          <= 64'b0;
    c_l          <= 64'b0;
    rcnt         <= 8'b0;
  end
  else begin
    case (rstate)
      R_IDLE: begin
        if (mdu_req_valid && req_ready_r && ready_gate) begin
          op_l        <= mdu_req_op;
          a_l         <= mdu_req_a;
          b_l         <= mdu_req_b;
          c_l         <= mdu_req_c;
          req_ready_r <= 1'b0;
          rcnt        <= resp_delay_sel;
          rstate      <= R_CALC;
        end
        else
          req_ready_r <= 1'b1;
      end
      R_CALC: begin
        req_ready_r <= 1'b0;
        if (rcnt == 8'b0) begin
          resp_data_r  <= mdu_calc(op_l, a_l, b_l, c_l);
          resp_valid_r <= 1'b1;
          rstate       <= R_RESP;
        end
        else
          rcnt <= rcnt - 8'b1;
      end
      R_RESP: begin
        req_ready_r  <= 1'b0;
        resp_valid_r <= 1'b1;
        if (mdu_resp_ready) begin
          resp_valid_r <= 1'b0;
          rstate       <= R_IDLE;
        end
      end
      default: rstate <= R_IDLE;
    endcase
  end
end

//======================================================================
// Reference model helpers
//======================================================================
task failmsg;
  input [8*40-1:0] msg;
  begin
    $display("FAIL t=%0t: %0s", $time, msg);
    errors = errors + 1;
  end
endtask

// Architectural result for a legacy mul class function.
task calc_exp_mul;
  input [11:0] f;
  input [63:0] a;
  input [63:0] b;
  input [63:0] c;
  reg signed [127:0] sp;
  reg [127:0] up;
  reg signed [127:0] sx;
  reg signed [63:0] acc;
  begin
    up = {64'b0, a} * {64'b0, b};
    sp = {{64{a[63]}}, a} * {{64{b[63]}}, b};
    case (f)
      F_MUL:  exp_val = up[63:0];
      F_MULW: begin
        sx = {{96{a[31]}}, a[31:0]} * {{96{b[31]}}, b[31:0]};
        exp_val = {{32{sx[31]}}, sx[31:0]};
      end
      F_MULH:  exp_val = sp[127:64];
      F_MULHU: exp_val = up[127:64];
      F_MULHSU: begin
        sx = {{64{a[63]}}, a} * $signed({1'b0, b});
        exp_val = sx[127:64];
      end
      F_MULA:  exp_val = c + sp[63:0];
      F_MULS:  exp_val = c - sp[63:0];
      F_MULAW: begin
        acc = $signed(a[31:0]) * $signed(b[31:0]) + $signed(c[31:0]);
        exp_val = {{32{acc[31]}}, acc[31:0]};
      end
      F_MULSW: begin
        acc = $signed(c[31:0]) - $signed(a[31:0]) * $signed(b[31:0]);
        exp_val = {{32{acc[31]}}, acc[31:0]};
      end
      F_MULAH: begin
        acc = $signed(a[15:0]) * $signed(b[15:0]) + $signed(c[31:0]);
        exp_val = {{32{acc[31]}}, acc[31:0]};
      end
      F_MULSH: begin
        acc = $signed(c[31:0]) - $signed(a[15:0]) * $signed(b[15:0]);
        exp_val = {{32{acc[31]}}, acc[31:0]};
      end
      default: exp_val = 64'b0;
    endcase
  end
endtask

// Architectural result for a legacy div class function.
task calc_exp_div;
  input [2:0]  f;
  input [63:0] a;
  input [63:0] b;
  reg [63:0] ua;
  reg [63:0] ub;
  reg [63:0] raw;
  begin
    ua = 64'b0;
    ub = 64'b0;
    if (f[0]) begin
      if (f[2]) begin
        ua = {{32{a[31]}}, a[31:0]};
        ub = {{32{b[31]}}, b[31:0]};
      end
      else begin
        ua = {32'b0, a[31:0]};
        ub = {32'b0, b[31:0]};
      end
    end
    else begin
      ua = a;
      ub = b;
    end

    raw = 64'b0;
    if (!f[2]) begin
      if (ub == 64'b0)
        raw = f[1] ? 64'hffff_ffff_ffff_ffff : ua;
      else if (f[1])
        raw = ua / ub;
      else
        raw = ua % ub;
    end
    else begin
      if (ub == 64'b0)
        raw = f[1] ? 64'hffff_ffff_ffff_ffff : ua;
      else if (ua == 64'h8000_0000_0000_0000 &&
               ub == 64'hffff_ffff_ffff_ffff)
        raw = f[1] ? 64'h8000_0000_0000_0000 : 64'b0;
      else if (f[1])
        raw = $signed(ua) / $signed(ub);
      else
        raw = $signed(ua) % $signed(ub);
    end

    exp_val = f[0] ? {{32{raw[31]}}, raw[31:0]} : raw;
  end
endtask

//======================================================================
// IDU and RTU stimulus
//======================================================================
task issue_mul;
  input [11:0] f;
  input [63:0] a;
  input [63:0] b;
  input [63:0] c;
  input [5 :0] preg;
  begin
    @(negedge clk);
    while (iu_idu_mult_full)
      @(negedge clk);
    idu_iu_ex1_mult_sel    = 1'b1;
    idu_iu_ex1_mult_dp_sel = 1'b1;
    idu_iu_ex1_div_sel     = 1'b0;
    idu_iu_ex1_div_dp_sel  = 1'b0;
    idu_iu_ex1_func        = {8'b0, f};
    idu_iu_ex1_src0        = a;
    idu_iu_ex1_src1        = b;
    idu_iu_ex1_src2        = c;
    idu_iu_ex1_dst_preg    = preg;
    #1;
    if (!iu_rtu_ex1_mul_cmplt)
      failmsg("mul ex1 cmplt missing");
    if (iu_rtu_ex1_div_cmplt)
      failmsg("unexpected div ex1 cmplt");
    if (iu_rtu_ex1_mul_cmplt_dp !== 1'b1)
      failmsg("mul ex1 cmplt dp missing");
    if (iu_idu_mult_issue_stall !== 1'b0)
      failmsg("mult issue stall asserted");
    @(posedge clk);
    @(negedge clk);
    idu_iu_ex1_mult_sel    = 1'b0;
    idu_iu_ex1_mult_dp_sel = 1'b0;
  end
endtask

task issue_div;
  input [11:0] f;
  input [63:0] a;
  input [63:0] b;
  input [5 :0] preg;
  begin
    @(negedge clk);
    while (iu_idu_div_full)
      @(negedge clk);
    idu_iu_ex1_mult_sel    = 1'b0;
    idu_iu_ex1_mult_dp_sel = 1'b0;
    idu_iu_ex1_div_sel     = 1'b1;
    idu_iu_ex1_div_dp_sel  = 1'b1;
    idu_iu_ex1_func        = {8'b0, f};
    idu_iu_ex1_src0        = a;
    idu_iu_ex1_src1        = b;
    idu_iu_ex1_src2        = 64'b0;
    idu_iu_ex1_dst_preg    = preg;
    #1;
    if (!iu_rtu_ex1_div_cmplt)
      failmsg("div ex1 cmplt missing");
    if (iu_rtu_ex1_mul_cmplt)
      failmsg("unexpected mul ex1 cmplt");
    if (iu_rtu_ex1_div_cmplt_dp !== 1'b1)
      failmsg("div ex1 cmplt dp missing");
    if (iu_idu_mult_issue_stall !== 1'b0)
      failmsg("mult issue stall asserted");
    @(posedge clk);
    @(negedge clk);
    idu_iu_ex1_div_sel    = 1'b0;
    idu_iu_ex1_div_dp_sel = 1'b0;
  end
endtask

task wait_mul_wb;
  input [63:0] e;
  input [5 :0] p;
  integer n;
  integer k;
  begin
    n = 0;
    while (!iu_rtu_ex3_mul_wb_vld && n < 400) begin
      @(posedge clk);
      #1;
      n = n + 1;
    end
    if (!iu_rtu_ex3_mul_wb_vld) begin
      failmsg("mul writeback timeout");
    end
    else begin
      if (iu_rtu_ex3_mul_data !== e) begin
        $display("FAIL mul data got=%h exp=%h", iu_rtu_ex3_mul_data, e);
        errors = errors + 1;
      end
      if (iu_rtu_ex3_mul_preg !== p) begin
        $display("FAIL mul preg got=%h exp=%h", iu_rtu_ex3_mul_preg, p);
        errors = errors + 1;
      end
      if (iu_rtu_div_wb_vld)
        failmsg("div writeback valid with mul result");
      if (!iu_idu_mult_full || !iu_idu_div_full)
        failmsg("full dropped while mul result pending");
      if (mul_ctrl_no_op)
        failmsg("mul ctrl_no_op asserted with mul result pending");
      if (!div_ctrl_no_op)
        failmsg("div ctrl_no_op low with mul result pending");
      if (mdu_resp_ready)
        failmsg("resp_ready asserted while writeback pending");
      for (k = 0; k < 3; k = k + 1) begin
        @(posedge clk);
        #1;
        if (!iu_rtu_ex3_mul_wb_vld)
          failmsg("mul writeback dropped before grant");
        if (iu_rtu_ex3_mul_data !== e)
          failmsg("mul data changed before grant");
        if (iu_rtu_ex3_mul_preg !== p)
          failmsg("mul preg changed before grant");
        if (!iu_idu_mult_full)
          failmsg("mult full dropped before grant");
      end
      @(negedge clk);
      rtu_iu_mul_wb_grant = 1'b1;
      @(posedge clk);
      #1;
      rtu_iu_mul_wb_grant = 1'b0;
      if (iu_rtu_ex3_mul_wb_vld)
        failmsg("mul writeback valid after grant");
      if (iu_idu_mult_full)
        failmsg("mult full set after grant");
    end
  end
endtask

task wait_div_wb;
  input [63:0] e;
  input [5 :0] p;
  integer n;
  integer k;
  begin
    n = 0;
    while (!iu_rtu_div_wb_vld && n < 400) begin
      @(posedge clk);
      #1;
      n = n + 1;
    end
    if (!iu_rtu_div_wb_vld) begin
      failmsg("div writeback timeout");
    end
    else begin
      if (iu_rtu_div_data !== e) begin
        $display("FAIL div data got=%h exp=%h", iu_rtu_div_data, e);
        errors = errors + 1;
      end
      if (iu_rtu_div_preg !== p) begin
        $display("FAIL div preg got=%h exp=%h", iu_rtu_div_preg, p);
        errors = errors + 1;
      end
      if (iu_rtu_div_wb_dp !== 1'b1)
        failmsg("div writeback dp low");
      if (iu_rtu_ex3_mul_wb_vld)
        failmsg("mul writeback valid with div result");
      if (!iu_idu_mult_full || !iu_idu_div_full)
        failmsg("full dropped while div result pending");
      if (div_ctrl_no_op)
        failmsg("div ctrl_no_op asserted with div result pending");
      if (!mul_ctrl_no_op)
        failmsg("mul ctrl_no_op low with div result pending");
      if (mdu_resp_ready)
        failmsg("resp_ready asserted while writeback pending");
      for (k = 0; k < 3; k = k + 1) begin
        @(posedge clk);
        #1;
        if (!iu_rtu_div_wb_vld)
          failmsg("div writeback dropped before grant");
        if (iu_rtu_div_data !== e)
          failmsg("div data changed before grant");
        if (iu_rtu_div_preg !== p)
          failmsg("div preg changed before grant");
        if (!iu_idu_div_full)
          failmsg("div full dropped before grant");
      end
      @(negedge clk);
      rtu_iu_div_wb_grant = 1'b1;
      @(posedge clk);
      #1;
      rtu_iu_div_wb_grant = 1'b0;
      if (iu_rtu_div_wb_vld)
        failmsg("div writeback valid after grant");
      if (iu_idu_div_full)
        failmsg("div full set after grant");
    end
  end
endtask

task run_mul;
  input [11:0] f;
  input [63:0] a;
  input [63:0] b;
  input [63:0] c;
  input [5 :0] p;
  input integer rdly;
  input integer adly;
  begin
    calc_exp_mul(f, a, b, c);
    resp_delay_sel  = rdly;
    ready_wait_sel  = adly;
    issue_mul(f, a, b, c, p);
    wait_mul_wb(exp_val, p);
  end
endtask

task run_div;
  input [11:0] f;
  input [63:0] a;
  input [63:0] b;
  input [5 :0] p;
  input integer rdly;
  input integer adly;
  begin
    calc_exp_div(f[2:0], a, b);
    resp_delay_sel  = rdly;
    ready_wait_sel  = adly;
    issue_div(f, a, b, p);
    wait_div_wb(exp_val, p);
  end
endtask

task expect64;
  input [63:0] e;
  begin
    if (exp_val !== e) begin
      $display("FAIL t=%0t: reference %h does not match ISA expected %h",
               $time, exp_val, e);
      errors = errors + 1;
    end
  end
endtask

// Run a legacy MAC form and cross-check the reference against the
// published C906 THEAD ISA extension result before comparing the DUT.
task run_mul_isa;
  input [11:0] f;
  input [63:0] a;
  input [63:0] b;
  input [63:0] c;
  input [5 :0] p;
  input [63:0] isa;
  begin
    calc_exp_mul(f, a, b, c);
    expect64(isa);
    resp_delay_sel = 8'd0;
    ready_wait_sel = 8'd0;
    issue_mul(f, a, b, c, p);
    wait_mul_wb(exp_val, p);
  end
endtask

//======================================================================
// Protocol monitors
//======================================================================
integer mon_errors;

reg        prev_req_valid;
reg [3 :0] prev_req_op;
reg [63:0] prev_req_a;
reg [63:0] prev_req_b;
reg [63:0] prev_req_c;
reg [2 :0] prev_req_sew;

always @(posedge clk or negedge cpurst_b)
begin
  if (!cpurst_b) begin
    prev_req_valid <= 1'b0;
    prev_req_op    <= 4'b0;
    prev_req_a     <= 64'b0;
    prev_req_b     <= 64'b0;
    prev_req_c     <= 64'b0;
    prev_req_sew   <= 3'b0;
  end
  else begin
    if (mdu_req_valid) begin
      if (mdu_req_sew !== 3'b011) begin
        $display("FAIL t=%0t: request sew=%0d not e64", $time, mdu_req_sew);
        mon_errors = mon_errors + 1;
      end
      if (!iu_idu_mult_full || !iu_idu_div_full) begin
        $display("FAIL t=%0t: request presented without full", $time);
        mon_errors = mon_errors + 1;
      end
    end
    if (prev_req_valid) begin
      if (!mdu_req_valid || mdu_req_op !== prev_req_op ||
          mdu_req_a !== prev_req_a || mdu_req_b !== prev_req_b ||
          mdu_req_c !== prev_req_c || mdu_req_sew !== prev_req_sew) begin
        $display("FAIL t=%0t: request changed while not ready", $time);
        mon_errors = mon_errors + 1;
      end
    end
    if (iu_idu_mult_issue_stall !== 1'b0) begin
      $display("FAIL t=%0t: mult issue stall asserted", $time);
      mon_errors = mon_errors + 1;
    end
    if (iu_rtu_ex1_mul_cmplt && !idu_iu_ex1_mult_sel) begin
      $display("FAIL t=%0t: mul ex1 cmplt without mult select", $time);
      mon_errors = mon_errors + 1;
    end
    if (iu_rtu_ex1_div_cmplt && !idu_iu_ex1_div_sel) begin
      $display("FAIL t=%0t: div ex1 cmplt without div select", $time);
      mon_errors = mon_errors + 1;
    end
    if (rtu_yy_xx_flush_fe &&
        (iu_rtu_ex1_mul_cmplt || iu_rtu_ex1_div_cmplt)) begin
      $display("FAIL t=%0t: ex1 cmplt asserted during flush", $time);
      mon_errors = mon_errors + 1;
    end
    prev_req_valid <= mdu_req_valid && !mdu_req_ready;
    prev_req_op    <= mdu_req_op;
    prev_req_a     <= mdu_req_a;
    prev_req_b     <= mdu_req_b;
    prev_req_c     <= mdu_req_c;
    prev_req_sew   <= mdu_req_sew;
  end
end

task check_idle_status;
  begin
    if (!mul_ctrl_no_op || !div_ctrl_no_op) begin
      $display("FAIL t=%0t: ctrl_no_op low while idle", $time);
      errors = errors + 1;
    end
    if (mul_dbginfo !== 2'b00 || div_dbginfo !== 3'b000) begin
      $display("FAIL t=%0t: dbginfo nonzero while idle", $time);
      errors = errors + 1;
    end
  end
endtask

//======================================================================
// Directed tests
//======================================================================
integer i;
reg [63:0] ta;
reg [63:0] tb;
reg [63:0] tc;

initial begin
  clk = 1'b0;
  cpurst_b = 1'b0;
  rtu_yy_xx_flush_fe = 1'b0;
  idu_iu_ex1_mult_sel = 1'b0;
  idu_iu_ex1_mult_dp_sel = 1'b0;
  idu_iu_ex1_div_sel = 1'b0;
  idu_iu_ex1_div_dp_sel = 1'b0;
  idu_iu_ex1_func = 20'b0;
  idu_iu_ex1_src0 = 64'b0;
  idu_iu_ex1_src1 = 64'b0;
  idu_iu_ex1_src2 = 64'b0;
  idu_iu_ex1_dst_preg = 6'b0;
  rtu_iu_mul_wb_grant = 1'b0;
  rtu_iu_div_wb_grant = 1'b0;
  ready_wait_sel = 0;
  resp_delay_sel = 0;
  errors = 0;
  mon_errors = 0;

  repeat (3) @(posedge clk);
  cpurst_b = 1'b1;
  repeat (2) @(posedge clk);
  #1;
  check_idle_status();

  //--------------------------------------------------------------
  // Multiply class
  //--------------------------------------------------------------
  run_mul(F_MUL, 64'h1234_5678_9abc_def0, 64'h0fed_cba9_8765_4321,
          64'b0, 6'd5, 0, 0);
  run_mul(F_MULW, 64'hffff_ffff_ffff_ffff, 64'h0000_0000_0000_0005,
          64'b0, 6'd6, 1, 0);
  run_mul(F_MULW, 64'h0000_0000_8000_0000, 64'h0000_0000_8000_0000,
          64'b0, 6'd7, 0, 1);
  run_mul(F_MULH, 64'h8000_0000_0000_0000, 64'h8000_0000_0000_0000,
          64'b0, 6'd8, 0, 0);
  run_mul(F_MULH, 64'hffff_ffff_ffff_ffff, 64'hffff_ffff_ffff_ffff,
          64'b0, 6'd9, 2, 0);
  run_mul(F_MULHU, 64'hffff_ffff_ffff_ffff, 64'hffff_ffff_ffff_ffff,
          64'b0, 6'd10, 0, 2);
  run_mul(F_MULHSU, 64'hffff_ffff_ffff_ffff, 64'h0000_0000_0000_0002,
          64'b0, 6'd11, 0, 0);
  run_mul(F_MULHSU, 64'h8000_0000_0000_0000, 64'h0000_0000_0000_0002,
          64'b0, 6'd12, 3, 0);

  // Legacy multiply-accumulate forms against the published C906 THEAD
  // ISA extension vectors (C906_THEAD_ISA_EXTENSION.s).
  run_mul_isa(F_MULA, 64'h8000_0000_0000_0000, 64'b0,
              64'h0000_00ab_cdea_bcde, 6'd13, 64'h0000_00ab_cdea_bcde);
  run_mul_isa(F_MULA, 64'b0, 64'h7fff_ffff_ffff_ffff,
              64'h0000_00ab_cdea_bcde, 6'd14, 64'h0000_00ab_cdea_bcde);
  run_mul_isa(F_MULA, 64'h0000_00ab_cdea_bcde, 64'h0000_00ab_cdea_bcde,
              64'hffff_ffff_ffff_ffff, 6'd15, 64'hbd3a_1a4d_5d2e_d083);
  run_mul_isa(F_MULS, 64'h8000_0000_0000_0000, 64'b0,
              64'h0000_00ab_cdea_bcde, 6'd16, 64'h0000_00ab_cdea_bcde);
  run_mul_isa(F_MULS, 64'b0, 64'h7fff_ffff_ffff_ffff,
              64'h0000_00ab_cdea_bcde, 6'd17, 64'h0000_00ab_cdea_bcde);
  run_mul_isa(F_MULS, 64'h0000_00ab_cdea_bcde, 64'h0000_00ab_cdea_bcde,
              64'hffff_ffff_ffff_ffff, 6'd18, 64'h42c5_e5b2_a2d1_2f7b);
  run_mul_isa(F_MULAW, 64'h0000_0000_abcd_abcd, 64'b0,
              64'h0000_0000_abcd_abcd, 6'd19, 64'hffff_ffff_abcd_abcd);
  run_mul_isa(F_MULAW, 64'b0, 64'h0000_0000_ffff_ffff,
              64'h0000_0000_abcd_abcd, 6'd20, 64'hffff_ffff_abcd_abcd);
  run_mul_isa(F_MULAW, 64'h0000_00ab_cdea_bcde, 64'h0000_00ab_cdea_bcde,
              64'h0000_0000_ffff_ffff, 6'd21, 64'h0000_0000_5d2e_d083);
  run_mul_isa(F_MULSW, 64'hffff_ffff_ffff_ffff, 64'b0,
              64'h0000_0000_abcd_abcd, 6'd22, 64'hffff_ffff_abcd_abcd);
  run_mul_isa(F_MULSW, 64'b0, 64'h0000_0000_abcd_abcd,
              64'h0000_0000_abcd_abcd, 6'd23, 64'hffff_ffff_abcd_abcd);
  run_mul_isa(F_MULSW, 64'h0000_00ab_cdea_bcde, 64'h0000_00ab_cdea_bcde,
              64'hffff_ffff_ffff_ffff, 6'd24, 64'hffff_ffff_a2d1_2f7b);
  run_mul_isa(F_MULAH, 64'h0000_0000_abcd_abcd, 64'b0,
              64'h0000_0000_abcd_abcd, 6'd25, 64'hffff_ffff_abcd_abcd);
  run_mul_isa(F_MULAH, 64'b0, 64'h0000_0000_ffff_ffff,
              64'h0000_0000_abcd_abcd, 6'd26, 64'hffff_ffff_abcd_abcd);
  run_mul_isa(F_MULAH, 64'h0000_0000_abcd_abcd, 64'h0000_0000_abcd_abcd,
              64'h0000_0000_ffff_ffff, 6'd27, 64'h0000_0000_1bb1_8228);
  run_mul_isa(F_MULSH, 64'hffff_ffff_ffff_ffff, 64'b0,
              64'h0000_0000_abcd_abcd, 6'd28, 64'hffff_ffff_abcd_abcd);
  run_mul_isa(F_MULSH, 64'b0, 64'h0000_0000_abcd_abcd,
              64'h0000_0000_abcd_abcd, 6'd29, 64'hffff_ffff_abcd_abcd);
  run_mul_isa(F_MULSH, 64'h0000_0000_abcd_abcd, 64'h0000_0000_abcd_abcd,
              64'h0000_0000_ffff_ffff, 6'd30, 64'hffff_ffff_e44e_7dd6);

  //--------------------------------------------------------------
  // Divide class
  //--------------------------------------------------------------
  run_div(F_DIV, 64'hffff_ffff_ffff_fff9, 64'h3, 6'd4, 0, 0);
  run_div(F_DIVU, 64'hffff_ffff_ffff_ffff, 64'h2, 6'd5, 0, 0);
  run_div(F_REM, 64'hffff_ffff_ffff_fff9, 64'h3, 6'd6, 0, 0);
  run_div(F_REMU, 64'hffff_ffff_ffff_ffff, 64'h10, 6'd7, 2, 0);
  run_div(F_DIVW, 64'h0000_0000_8000_0000, 64'hffff_ffff_ffff_ffff,
          6'd8, 0, 0);
  run_div(F_REMW, 64'h0000_0000_8000_0000, 64'hffff_ffff_ffff_ffff,
          6'd9, 0, 0);
  run_div(F_DIVUW, 64'h0000_0000_ffff_ffff, 64'h1, 6'd10, 0, 0);
  run_div(F_REMUW, 64'h0000_0000_ffff_fffd, 64'h0000_0000_ffff_fffe,
          6'd11, 0, 0);
  run_div(F_DIVW, 64'h0000_0000_ffff_fffb, 64'h3, 6'd12, 0, 0);
  run_div(F_REMW, 64'h0000_0000_ffff_fffb, 64'h3, 6'd13, 0, 0);
  run_div(F_DIVU, 64'h1234_5678_9abc_def0, 64'b0, 6'd14, 0, 0);
  run_div(F_DIV, 64'h8000_0000_0000_0000, 64'hffff_ffff_ffff_ffff,
          6'd15, 0, 0);
  run_div(F_REM, 64'h8000_0000_0000_0000, 64'hffff_ffff_ffff_ffff,
          6'd16, 0, 0);
  run_div(F_DIVUW, 64'h0000_0000_8000_0001, 64'b0, 6'd17, 0, 0);
  run_div(F_REMUW, 64'h0000_0000_8000_0001, 64'b0, 6'd18, 0, 0);

  //--------------------------------------------------------------
  // Back-to-back different operations; each stimulus task waits for
  // release, so these are consecutive committed scalar M operations.
  //--------------------------------------------------------------
  run_mul(F_MUL, 64'hdead_beef_0000_0001, 64'h0000_0000_0000_0003,
          64'b0, 6'd19, 0, 0);
  run_div(F_DIVU, 64'hffff_ffff_ffff_ffff, 64'h3, 6'd20, 0, 0);
  run_mul(F_MULW, 64'hffff_ffff_ffff_fff9, 64'h0000_0000_0000_0003,
          64'b0, 6'd21, 0, 0);
  run_div(F_DIV, 64'hffff_ffff_ffff_fff9, 64'h3, 6'd22, 0, 0);
  run_mul(F_MULHSU, 64'hffff_ffff_ffff_ffff, 64'h0000_0000_0000_0003,
          64'b0, 6'd23, 1, 1);
  run_div(F_REMUW, 64'h0000_0000_ffff_fff9, 64'h0000_0000_0000_0005,
          6'd24, 0, 0);

  //--------------------------------------------------------------
  // Full backpressure: a held instruction driven while the adapter is
  // busy must not be captured, and the owned request must survive.
  //--------------------------------------------------------------
  calc_exp_mul(F_MUL, 64'h1111_2222_3333_4444, 64'h5555_6666_7777_8888,
               64'b0);
  resp_delay_sel = 8;
  ready_wait_sel = 0;
  issue_mul(F_MUL, 64'h1111_2222_3333_4444, 64'h5555_6666_7777_8888,
            64'b0, 6'd25);
  @(negedge clk);
  if (!iu_idu_div_full)
    failmsg("div full low while mul pending");
  idu_iu_ex1_div_sel = 1'b1;
  idu_iu_ex1_div_dp_sel = 1'b1;
  idu_iu_ex1_func = {8'b0, F_DIV};
  idu_iu_ex1_src0 = 64'h9999_0000_0000_0007;
  idu_iu_ex1_src1 = 64'h2;
  idu_iu_ex1_dst_preg = 6'd26;
  #1;
  if (iu_rtu_ex1_div_cmplt)
    failmsg("held div captured while mul pending");
  @(posedge clk);
  #1;
  if (iu_rtu_ex1_div_cmplt)
    failmsg("held div captured at busy edge");
  if (mdu_req_valid && mdu_req_op !== 4'd0)
    failmsg("held div request leaked to shared port");
  @(negedge clk);
  idu_iu_ex1_div_sel = 1'b0;
  idu_iu_ex1_div_dp_sel = 1'b0;
  wait_mul_wb(exp_val, 6'd25);
  run_div(F_DIV, 64'h9999_0000_0000_0007, 64'h2, 6'd26, 0, 0);

  //--------------------------------------------------------------
  // Flush must suppress a fresh capture.
  //--------------------------------------------------------------
  @(negedge clk);
  rtu_yy_xx_flush_fe = 1'b1;
  idu_iu_ex1_mult_sel = 1'b1;
  idu_iu_ex1_mult_dp_sel = 1'b1;
  idu_iu_ex1_func = {8'b0, F_MUL};
  idu_iu_ex1_src0 = 64'h1234;
  idu_iu_ex1_src1 = 64'h5678;
  idu_iu_ex1_src2 = 64'b0;
  idu_iu_ex1_dst_preg = 6'd27;
  #1;
  if (iu_rtu_ex1_mul_cmplt)
    failmsg("mul captured while flush asserted");
  @(posedge clk);
  #1;
  if (iu_rtu_ex1_mul_cmplt)
    failmsg("mul captured at flush edge");
  if (mdu_req_valid)
    failmsg("request presented during flush-suppressed capture");
  @(negedge clk);
  idu_iu_ex1_mult_sel = 1'b0;
  idu_iu_ex1_mult_dp_sel = 1'b0;
  rtu_yy_xx_flush_fe = 1'b0;
  check_idle_status();

  //--------------------------------------------------------------
  // A captured scalar operation and its writeback drain across flush.
  //--------------------------------------------------------------
  calc_exp_div(F_DIV, 64'hffff_ffff_ffff_fff9, 64'h3);
  resp_delay_sel = 6;
  ready_wait_sel = 2;
  issue_div(F_DIV, 64'hffff_ffff_ffff_fff9, 64'h3, 6'd28);
  @(negedge clk);
  rtu_yy_xx_flush_fe = 1'b1;
  @(posedge clk);
  #1;
  if (!iu_idu_div_full)
    failmsg("flush cancelled pending div ownership");
  @(negedge clk);
  rtu_yy_xx_flush_fe = 1'b0;
  @(posedge clk);
  #1;
  if (!iu_idu_div_full)
    failmsg("flush cancellation after one cycle");
  wait_div_wb(exp_val, 6'd28);

  //--------------------------------------------------------------
  // A few randomised delay combinations over mul and div classes.
  //--------------------------------------------------------------
  for (i = 0; i < 8; i = i + 1) begin
    ta = {$random, $random};
    tb = {$random, $random};
    tc = {$random, $random};
    case (i % 4)
      0: run_mul(F_MUL, ta, tb, tc, 6'd0, i % 3, (i + 1) % 3);
      1: run_mul(F_MULA, ta, tb, tc, 6'd1, (i + 2) % 4, (i) % 3);
      2: run_div(F_DIV, ta, tb, 6'd2, i % 4, (i + 1) % 3);
      3: run_div(F_REMUW, ta, tb, 6'd3, (i + 3) % 4, i % 3);
      default: run_mul(F_MULH, ta, tb, 64'b0, 6'd4, 0, 0);
    endcase
  end

  //--------------------------------------------------------------
  if (errors == 0 && mon_errors == 0)
    $display("PASS: aq_iu_mdu scalar adapter");
  else
    $display("FAIL: %0d task errors, %0d monitor errors",
             errors, mon_errors);
  $finish;
end

always #5 clk = ~clk;

endmodule
