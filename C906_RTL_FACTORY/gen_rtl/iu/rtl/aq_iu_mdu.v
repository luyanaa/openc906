//======================================================================
// aq_iu_mdu.v
//
// Scalar integer M adapter for the shared RVV integer MDU.
//
// This block replaces the separate aq_iu_mul and aq_iu_div engines with
// one scalar client of aq_rvv_shared_mdu.  It
//   - decodes the existing IDU M function encodings,
//   - normalises word and halfword multiply-accumulate operands,
//   - serialises exactly one outstanding scalar M request,
//   - stores the response with the legacy mul or div writeback metadata,
//   - holds result and preg stable until the matching RTU grant.
//
// No arithmetic kernel lives here: products, quotients and remainders
// are produced by the shared MDU.  Scalar operations always use e64;
// word class operations are normalised before the request and sign
// extended from bit 31 when the response is captured.
//
// A scalar request that has been captured from EX1 is already committed
// and is never cancelled by a front-end flush.  A fresh capture is
// suppressed while the flush input is asserted.
//======================================================================

module aq_iu_mdu(
  cpurst_b,
  forever_cpuclk,
  idu_iu_ex1_div_dp_sel,
  idu_iu_ex1_div_sel,
  idu_iu_ex1_dst_preg,
  idu_iu_ex1_func,
  idu_iu_ex1_mult_dp_sel,
  idu_iu_ex1_mult_sel,
  idu_iu_ex1_src0,
  idu_iu_ex1_src1,
  idu_iu_ex1_src2,
  iu_idu_div_full,
  iu_idu_mult_full,
  iu_idu_mult_issue_stall,
  iu_rtu_div_data,
  iu_rtu_div_preg,
  iu_rtu_div_wb_dp,
  iu_rtu_div_wb_vld,
  iu_rtu_ex1_div_cmplt,
  iu_rtu_ex1_div_cmplt_dp,
  iu_rtu_ex1_mul_cmplt,
  iu_rtu_ex1_mul_cmplt_dp,
  iu_rtu_ex3_mul_data,
  iu_rtu_ex3_mul_preg,
  iu_rtu_ex3_mul_wb_vld,
  mdu_req_a,
  mdu_req_b,
  mdu_req_c,
  mdu_req_op,
  mdu_req_ready,
  mdu_req_sew,
  mdu_req_valid,
  mdu_resp_data,
  mdu_resp_ready,
  mdu_resp_valid,
  mul_ctrl_no_op,
  mul_dbginfo,
  div_ctrl_no_op,
  div_dbginfo,
  rtu_iu_div_wb_grant,
  rtu_iu_mul_wb_grant,
  rtu_yy_xx_flush_fe
);

// &Ports;
input            cpurst_b;
input            forever_cpuclk;
input            idu_iu_ex1_div_dp_sel;
input            idu_iu_ex1_div_sel;
input   [5 :0]   idu_iu_ex1_dst_preg;
input   [19:0]   idu_iu_ex1_func;
input            idu_iu_ex1_mult_dp_sel;
input            idu_iu_ex1_mult_sel;
input   [63:0]   idu_iu_ex1_src0;
input   [63:0]   idu_iu_ex1_src1;
input   [63:0]   idu_iu_ex1_src2;
input            mdu_req_ready;
input   [63:0]   mdu_resp_data;
input            mdu_resp_valid;
input            rtu_iu_div_wb_grant;
input            rtu_iu_mul_wb_grant;
input            rtu_yy_xx_flush_fe;
output           iu_idu_div_full;
output           iu_idu_mult_full;
output           iu_idu_mult_issue_stall;
output  [63:0]   iu_rtu_div_data;
output  [5 :0]   iu_rtu_div_preg;
output           iu_rtu_div_wb_dp;
output           iu_rtu_div_wb_vld;
output           iu_rtu_ex1_div_cmplt;
output           iu_rtu_ex1_div_cmplt_dp;
output           iu_rtu_ex1_mul_cmplt;
output           iu_rtu_ex1_mul_cmplt_dp;
output  [63:0]   iu_rtu_ex3_mul_data;
output  [5 :0]   iu_rtu_ex3_mul_preg;
output           iu_rtu_ex3_mul_wb_vld;
output  [63:0]   mdu_req_a;
output  [63:0]   mdu_req_b;
output  [63:0]   mdu_req_c;
output  [3 :0]   mdu_req_op;
output  [2 :0]   mdu_req_sew;
output           mdu_req_valid;
output           mdu_resp_ready;
output           mul_ctrl_no_op;
output  [1 :0]   mul_dbginfo;
output           div_ctrl_no_op;
output  [2 :0]   div_dbginfo;

// &Regs;
reg              req_valid_q;
reg              resp_wait_q;
reg              wb_pending_q;
reg              req_is_div_q;
reg              req_word_q;
reg     [3 :0]   req_op_q;
reg     [63:0]   req_a_q;
reg     [63:0]   req_b_q;
reg     [63:0]   req_c_q;
reg     [5 :0]   req_preg_q;
reg              wb_is_div_q;
reg     [63:0]   wb_data_q;
reg     [5 :0]   wb_preg_q;

// &Wires;
wire             cpurst_b;
wire             forever_cpuclk;
wire             idu_iu_ex1_div_dp_sel;
wire             idu_iu_ex1_div_sel;
wire    [5 :0]   idu_iu_ex1_dst_preg;
wire    [19:0]   idu_iu_ex1_func;
wire             idu_iu_ex1_mult_dp_sel;
wire             idu_iu_ex1_mult_sel;
wire    [63:0]   idu_iu_ex1_src0;
wire    [63:0]   idu_iu_ex1_src1;
wire    [63:0]   idu_iu_ex1_src2;
wire             iu_idu_div_full;
wire             iu_idu_mult_full;
wire             iu_idu_mult_issue_stall;
wire    [63:0]   iu_rtu_div_data;
wire    [5 :0]   iu_rtu_div_preg;
wire             iu_rtu_div_wb_dp;
wire             iu_rtu_div_wb_vld;
wire             iu_rtu_ex1_div_cmplt;
wire             iu_rtu_ex1_div_cmplt_dp;
wire             iu_rtu_ex1_mul_cmplt;
wire             iu_rtu_ex1_mul_cmplt_dp;
wire    [63:0]   iu_rtu_ex3_mul_data;
wire    [5 :0]   iu_rtu_ex3_mul_preg;
wire             iu_rtu_ex3_mul_wb_vld;
wire    [63:0]   mdu_req_a;
wire    [63:0]   mdu_req_b;
wire    [63:0]   mdu_req_c;
wire    [3 :0]   mdu_req_op;
wire             mdu_req_ready;
wire    [2 :0]   mdu_req_sew;
wire             mdu_req_valid;
wire    [63:0]   mdu_resp_data;
wire             mdu_resp_ready;
wire             mdu_resp_valid;
wire             mul_ctrl_no_op;
wire    [1 :0]   mul_dbginfo;
wire             div_ctrl_no_op;
wire    [2 :0]   div_dbginfo;
wire             rtu_iu_div_wb_grant;
wire             rtu_iu_mul_wb_grant;
wire             rtu_yy_xx_flush_fe;

// Shared MDU operation encoding.  This must match aq_rvv_shared_mdu.
localparam [3:0] MDU_OP_MUL    = 4'd0,
                 MDU_OP_MULHU  = 4'd1,
                 MDU_OP_MULH   = 4'd2,
                 MDU_OP_MULHSU = 4'd3,
                 MDU_OP_MAC    = 4'd4,
                 MDU_OP_NMSAC  = 4'd5,
                 MDU_OP_MADD   = 4'd6,
                 MDU_OP_NMSUB  = 4'd7,
                 MDU_OP_DIVU   = 4'd8,
                 MDU_OP_DIV    = 4'd9,
                 MDU_OP_REMU   = 4'd10,
                 MDU_OP_REM    = 4'd11;

// Legacy IDU M function encodings.
localparam [11:0] FUNC_MUL_LEG   = 12'b000000100001,
                  FUNC_MULW_LEG  = 12'b000000100010,
                  FUNC_MULH_LEG  = 12'b000100100001,
                  FUNC_MULHU_LEG = 12'b000110000001,
                  FUNC_MULHSU_LEG= 12'b000101000001,
                  FUNC_MULA_LEG  = 12'b000000101001,
                  FUNC_MULAH_LEG = 12'b000000101100,
                  FUNC_MULAW_LEG = 12'b000000101010,
                  FUNC_MULS_LEG  = 12'b000000110001,
                  FUNC_MULSW_LEG = 12'b000000110010,
                  FUNC_MULSH_LEG = 12'b000000110100;

//==========================================================
//              Operand normalisation
//==========================================================
wire [63:0] src0_sext32 = {{32{idu_iu_ex1_src0[31]}}, idu_iu_ex1_src0[31:0]};
wire [63:0] src1_sext32 = {{32{idu_iu_ex1_src1[31]}}, idu_iu_ex1_src1[31:0]};
wire [63:0] src2_sext32 = {{32{idu_iu_ex1_src2[31]}}, idu_iu_ex1_src2[31:0]};
wire [63:0] src0_zext32 = {32'b0, idu_iu_ex1_src0[31:0]};
wire [63:0] src1_zext32 = {32'b0, idu_iu_ex1_src1[31:0]};
wire [63:0] src0_sext16 = {{48{idu_iu_ex1_src0[15]}}, idu_iu_ex1_src0[15:0]};
wire [63:0] src1_sext16 = {{48{idu_iu_ex1_src1[15]}}, idu_iu_ex1_src1[15:0]};

wire [11:0] mul_func_w = idu_iu_ex1_func[11:0];
wire [2 :0] div_func_w = idu_iu_ex1_func[2:0];

reg  [3 :0] mul_op;
reg         mul_word;
reg  [63:0] mul_a;
reg  [63:0] mul_b;
reg  [63:0] mul_c;

always @(mul_func_w or idu_iu_ex1_src0 or idu_iu_ex1_src1 or idu_iu_ex1_src2
         or src0_sext16 or src1_sext16 or src0_sext32 or src1_sext32
         or src2_sext32)
begin
  mul_op   = MDU_OP_MUL;
  mul_word = 1'b0;
  mul_a    = idu_iu_ex1_src0;
  mul_b    = idu_iu_ex1_src1;
  mul_c    = 64'b0;
  case (mul_func_w)
    FUNC_MUL_LEG: begin
      mul_op = MDU_OP_MUL;
    end
    FUNC_MULW_LEG: begin
      mul_op   = MDU_OP_MUL;
      mul_word = 1'b1;
      mul_a    = src0_sext32;
      mul_b    = src1_sext32;
    end
    FUNC_MULH_LEG: begin
      mul_op = MDU_OP_MULH;
    end
    FUNC_MULHU_LEG: begin
      mul_op = MDU_OP_MULHU;
    end
    FUNC_MULHSU_LEG: begin
      mul_op = MDU_OP_MULHSU;
    end
    FUNC_MULA_LEG: begin
      mul_op = MDU_OP_MAC;
      mul_c  = idu_iu_ex1_src2;
    end
    FUNC_MULAW_LEG: begin
      mul_op   = MDU_OP_MAC;
      mul_word = 1'b1;
      mul_a    = src0_sext32;
      mul_b    = src1_sext32;
      mul_c    = src2_sext32;
    end
    FUNC_MULAH_LEG: begin
      mul_op   = MDU_OP_MAC;
      mul_word = 1'b1;
      mul_a    = src0_sext16;
      mul_b    = src1_sext16;
      mul_c    = src2_sext32;
    end
    FUNC_MULS_LEG: begin
      mul_op = MDU_OP_NMSAC;
      mul_c  = idu_iu_ex1_src2;
    end
    FUNC_MULSW_LEG: begin
      mul_op   = MDU_OP_NMSAC;
      mul_word = 1'b1;
      mul_a    = src0_sext32;
      mul_b    = src1_sext32;
      mul_c    = src2_sext32;
    end
    FUNC_MULSH_LEG: begin
      mul_op   = MDU_OP_NMSAC;
      mul_word = 1'b1;
      mul_a    = src0_sext16;
      mul_b    = src1_sext16;
      mul_c    = src2_sext32;
    end
    default: begin
      mul_op = MDU_OP_MUL;
    end
  endcase
end

reg  [3 :0] div_op;
reg         div_word;
reg  [63:0] div_a;
reg  [63:0] div_b;

always @(div_func_w or idu_iu_ex1_src0 or idu_iu_ex1_src1
         or src0_sext32 or src1_sext32 or src0_zext32 or src1_zext32)
begin
  div_word = div_func_w[0];
  if (div_func_w[2])
    div_op = div_func_w[1] ? MDU_OP_DIV : MDU_OP_REM;
  else
    div_op = div_func_w[1] ? MDU_OP_DIVU : MDU_OP_REMU;

  if (div_word) begin
    div_a = div_func_w[2] ? src0_sext32 : src0_zext32;
    div_b = div_func_w[2] ? src1_sext32 : src1_zext32;
  end
  else begin
    div_a = idu_iu_ex1_src0;
    div_b = idu_iu_ex1_src1;
  end
end

//==========================================================
//              Scalar request ownership
//==========================================================
wire mdu_idle    = !req_valid_q && !resp_wait_q && !wb_pending_q;
wire capture_mul = idu_iu_ex1_mult_sel && !rtu_yy_xx_flush_fe && mdu_idle;
wire capture_div = idu_iu_ex1_div_sel  && !rtu_yy_xx_flush_fe && mdu_idle;
wire capture_any = capture_mul || capture_div;

wire        cap_is_div = capture_div;
wire [3 :0] cap_op     = cap_is_div ? div_op : mul_op;
wire        cap_word   = cap_is_div ? div_word : mul_word;
wire [63:0] cap_a      = cap_is_div ? div_a : mul_a;
wire [63:0] cap_b      = cap_is_div ? div_b : mul_b;
wire [63:0] cap_c      = cap_is_div ? 64'b0 : mul_c;

// A request is held stable until the shared MDU accepts it.
assign mdu_req_valid = req_valid_q;
assign mdu_req_op    = req_op_q;
assign mdu_req_sew   = 3'b011;
assign mdu_req_a     = req_a_q;
assign mdu_req_b     = req_b_q;
assign mdu_req_c     = req_c_q;

// The response is only accepted for an owned request, and only while
// the writeback slot is free.  The shared MDU holds the response.
assign mdu_resp_ready = !wb_pending_q && (req_valid_q || resp_wait_q);

wire req_acc  = req_valid_q && mdu_req_ready;
wire resp_acc = mdu_resp_valid && mdu_resp_ready;

//==========================================================
//              Response and writeback state
//==========================================================
wire wb_grant = wb_pending_q &&
                (wb_is_div_q ? rtu_iu_div_wb_grant : rtu_iu_mul_wb_grant);

wire [63:0] resp_data_norm = req_word_q
                           ? {{32{mdu_resp_data[31]}}, mdu_resp_data[31:0]}
                           : mdu_resp_data;

always @(posedge forever_cpuclk or negedge cpurst_b)
begin
  if (!cpurst_b) begin
    req_valid_q  <= 1'b0;
    req_is_div_q <= 1'b0;
    req_word_q   <= 1'b0;
    req_op_q     <= 4'b0;
    req_a_q      <= 64'b0;
    req_b_q      <= 64'b0;
    req_c_q      <= 64'b0;
    req_preg_q   <= 6'b0;
  end
  else if (capture_any) begin
    req_valid_q  <= 1'b1;
    req_is_div_q <= cap_is_div;
    req_word_q   <= cap_word;
    req_op_q     <= cap_op;
    req_a_q      <= cap_a;
    req_b_q      <= cap_b;
    req_c_q      <= cap_c;
    req_preg_q   <= idu_iu_ex1_dst_preg;
  end
  else if (mdu_req_ready) begin
    req_valid_q  <= 1'b0;
  end
end

always @(posedge forever_cpuclk or negedge cpurst_b)
begin
  if (!cpurst_b) begin
    resp_wait_q  <= 1'b0;
    wb_pending_q <= 1'b0;
    wb_is_div_q  <= 1'b0;
    wb_data_q    <= 64'b0;
    wb_preg_q    <= 6'b0;
  end
  else begin
    if (resp_acc)
      resp_wait_q <= 1'b0;
    else if (req_acc)
      resp_wait_q <= 1'b1;

    if (wb_pending_q) begin
      if (wb_grant)
        wb_pending_q <= 1'b0;
    end
    else if (resp_acc) begin
      wb_pending_q <= 1'b1;
    end

    if (resp_acc) begin
      wb_is_div_q <= req_is_div_q;
      wb_data_q   <= resp_data_norm;
      wb_preg_q   <= req_preg_q;
    end
  end
end

//==========================================================
//              IDU backpressure
//==========================================================
// One scalar request owns the shared MDU.  Both legacy issue ports are
// blocked while that request or its writeback is outstanding so the
// IDU holds an M instruction in EX1 instead of dropping or reissuing.
assign iu_idu_mult_full        = !mdu_idle;
assign iu_idu_div_full         = !mdu_idle;
assign iu_idu_mult_issue_stall = 1'b0;

//==========================================================
//              EX1 completion pulses
//==========================================================
assign iu_rtu_ex1_mul_cmplt    = capture_mul;
assign iu_rtu_ex1_mul_cmplt_dp = capture_mul && idu_iu_ex1_mult_dp_sel;
assign iu_rtu_ex1_div_cmplt    = capture_div;
assign iu_rtu_ex1_div_cmplt_dp = capture_div && idu_iu_ex1_div_dp_sel;

//==========================================================
//              RTU writeback
//==========================================================
assign iu_rtu_ex3_mul_wb_vld = wb_pending_q && !wb_is_div_q;
assign iu_rtu_ex3_mul_data   = wb_data_q;
assign iu_rtu_ex3_mul_preg   = {1'b0, wb_preg_q[4:0]};

assign iu_rtu_div_wb_vld = wb_pending_q && wb_is_div_q;
assign iu_rtu_div_wb_dp  = wb_pending_q && wb_is_div_q;
assign iu_rtu_div_data   = wb_data_q;
assign iu_rtu_div_preg   = {1'b0, wb_preg_q[4:0]};

//==========================================================
//              Status and debug
//==========================================================
wire mul_inflight = ((req_valid_q || resp_wait_q) && !req_is_div_q) ||
                    (wb_pending_q && !wb_is_div_q);
wire div_inflight = ((req_valid_q || resp_wait_q) &&  req_is_div_q) ||
                    (wb_pending_q &&  wb_is_div_q);

assign mul_ctrl_no_op = !mul_inflight;
assign div_ctrl_no_op = !div_inflight;

assign mul_dbginfo[0] = (req_valid_q || resp_wait_q) && !req_is_div_q;
assign mul_dbginfo[1] = wb_pending_q && !wb_is_div_q;
assign div_dbginfo[0] = (req_valid_q || resp_wait_q) && req_is_div_q;
assign div_dbginfo[1] = wb_pending_q && wb_is_div_q;
assign div_dbginfo[2] = 1'b0;

endmodule
