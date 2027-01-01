//======================================================================
// aq_rvv_scalar_fma.v -- A4 scalar FP MUL/FMA unit (Unified Math)
//
// Intercepted scalar FMUL/FMADD/FMSUB/FNMSUB/FNMADD (single and double)
// are captured at the VIQ0 EX1 broadcast edge and executed here:
//
//   1. the significand product comes from the shared product kernel
//      (client 1 of aq_rvv_shared_mdu: mode 5 FP32 / mode 1 FP64,
//      flushable=0 -- scalar FP work drains across every flush);
//   2. the combinational aq_rvv_fp_fma_top performs alignment,
//      normalization, gradual-subnormal rounding and flags;
//   3. a legacy-exact NaN propagation layer reproduces the vfmau
//      behavior: priority snan0 > snan1 > snan2 > qnan0 > qnan1 > qnan2,
//      ORIGINAL operand bits (sign preserved, quiet bit forced),
//      canonical positive qNaN for invalid-op results, misboxed (cNaN)
//      inputs and dqnan=0;
//   4. FP32 results are NaN-boxed {32'hffffffff, res32} into the FPR.
//
// Sign manipulation ( arithmetic path only, never the NaN layer ):
//   func[2] NEG flips the product sign;  func[1] SUB together with NEG
//   gives the RISC-V mapping  fmadd/fmsub/fnmadd/fnmsub:
//     product flip = neg ; addend flip = neg ^ sub.
//
// Single-outstanding, variable latency.  Writeback requests the
// dedicated ufma rbus slot and holds result/index/fflags stable until
// granted.  `kill` (async debug-halt flush) cancels an unaccepted kernel
// request, keeps draining an accepted one (response consumed and
// discarded, writeback/fflags suppressed) so the kernel never wedges;
// normal backend flush does not affect the unit at all because scalar FP
// already retired at dispatch.
//======================================================================
module aq_rvv_scalar_fma(
    input              clk,
    input              cpurst_b,
    input              kill,          // rtu async flush (debug halt)

    // capture interface: valid only on the qualified EX1 acceptance edge
    input              capture,
    input  [19:0]      func,
    input  [2:0]       rm,            // dynamic rm already resolved in VIQ
    input  [4:0]       dst,           // FP destination index
    input  [63:0]      srcv0,
    input  [63:0]      srcv1,
    input  [63:0]      srcv2,
    input              dqnan,
    output             busy,

    // shared product kernel client 1 (aq_rvv_shared_mdu fp_* ports)
    output             fp_req_valid,
    input              fp_req_ready,
    output [2:0]       fp_req_mode,
    output [63:0]      fp_req_a,
    output [63:0]      fp_req_b,
    input              fp_resp_valid,
    output             fp_resp_ready,
    input  [127:0]     fp_resp_prod,

    // dedicated writeback slot on the FPR rbus
    output             ufma_rbus_fpr_wb_req,
    input              ufma_rbus_fpr_wb_grnt,
    output [4:0]       ufma_rbus_fpr_wb_index,
    output [63:0]      ufma_rbus_fpr_wb_data,
    output [4:0]       ufma_rbus_fflags,
    output             ufma_rbus_fflags_vld
);

    //------------------------------------------------------------------
    // capture registers
    //------------------------------------------------------------------
    // 2e35: the shared FMA core registers its adder output internally,
    // so the cycle the kernel response arrives only ENTERS the pipeline;
    // ST_PIPE1 is the following cycle, when core outputs are valid.
    localparam [2:0] ST_IDLE = 3'd0, ST_WAIT = 3'd1,
                     ST_DRAIN = 3'd2, ST_WB = 3'd3, ST_PIPE1 = 3'd4;
    reg  [2:0]  state;
    reg  [19:0] func_r;
    reg  [2:0]  rm_r;
    reg  [4:0]  dst_r;
    reg  [63:0] s0_r, s1_r, s2_r;
    reg         dqnan_r;
    reg         acc_r;      // kernel request was accepted

    wire accepted = fp_req_valid & fp_req_ready;

    always @(posedge clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            state  <= ST_IDLE;
            func_r <= 20'd0;
            rm_r   <= 3'd0;
            dst_r  <= 5'd0;
            s0_r   <= 64'd0;
            s1_r   <= 64'd0;
            s2_r   <= 64'd0;
            dqnan_r<= 1'b0;
            acc_r  <= 1'b0;
        end
        else begin
            if (accepted)
                acc_r <= 1'b1;
            else if (state == ST_IDLE)
                acc_r <= 1'b0;
            case (state)
            ST_IDLE: if (capture) begin
                func_r  <= func;
                rm_r    <= rm;
                dst_r   <= dst;
                s0_r    <= srcv0;
                s1_r    <= srcv1;
                s2_r    <= srcv2;
                dqnan_r <= dqnan;
                state   <= ST_WAIT;
            end
            // ST_WAIT covers both requesting and waiting for the response
            ST_WAIT: if (kill) begin
                         // cancel an unaccepted request outright; an
                         // accepted kernel transaction must still drain.
                         if (!acc_r && !accepted)    state <= ST_IDLE;
                         else if (fp_resp_valid)     state <= ST_IDLE;
                         else                        state <= ST_DRAIN;
                     end
                     else if (fp_resp_valid)         state <= ST_PIPE1;
            ST_DRAIN: if (fp_resp_valid)             state <= ST_IDLE;
                      else if (!acc_r)               state <= ST_IDLE;
            ST_PIPE1: if (kill)                      state <= ST_IDLE;  // suppress wb
                      else                           state <= ST_WB;
            ST_WB:    if (ufma_rbus_fpr_wb_req & ufma_rbus_fpr_wb_grnt)
                                                    state <= ST_IDLE;
                      else if (kill)                state <= ST_IDLE;  // suppress wb
            default: state <= ST_IDLE;
            endcase
        end
    end

    assign busy = (state != ST_IDLE);

    //------------------------------------------------------------------
    // decode of the captured operation
    //------------------------------------------------------------------
    wire sgl   = func_r[5];
    wire dbl   = func_r[6];
    wire fused = func_r[0];
    wire sub   = func_r[1];
    wire neg   = func_r[2];
    wire prod_flip = neg;
    wire add_flip  = neg ^ sub;

    //------------------------------------------------------------------
    // operand preparation.
    //
    // NaN-boxing: a valid scalar single has srcv[63:32] all ones.  A
    // misboxed input is a canonical-qNaN input for every purpose: the
    // arithmetic path sees canonical qNaN and the propagation layer sees
    // a canonical-payload quiet NaN.
    //------------------------------------------------------------------
    wire msb0 = sgl & ~(&s0_r[63:32]);
    wire msb1 = sgl & ~(&s1_r[63:32]);
    wire msb2 = sgl & ~(&s2_r[63:32]);

    wire [63:0] a_raw = sgl ? {32'b0, msb0 ? 32'h7fc00000 : s0_r[31:0]} : s0_r;
    wire [63:0] b_raw = sgl ? {32'b0, msb1 ? 32'h7fc00000 : s1_r[31:0]} : s1_r;
    wire [63:0] c_raw = sgl ? {32'b0, msb2 ? 32'h7fc00000 : s2_r[31:0]} : s2_r;

    // arithmetic operands with sign manipulation (never used for the NaN
    // propagation payloads)
    wire [63:0] pflip = sgl ? {32'b0, prod_flip, 31'b0} : {prod_flip, 63'b0};
    wire [63:0] aflip = sgl ? {32'b0, add_flip, 31'b0}  : {add_flip, 63'b0};
    wire [63:0] a_ar = a_raw ^ pflip;
    wire [63:0] b_ar = b_raw;
    wire [63:0] c_ar = c_raw ^ aflip;

    //------------------------------------------------------------------
    // classification of the RAW inputs (pre sign flip, post boxing fix)
    //------------------------------------------------------------------
    wire [10:0] ea = dbl ? a_raw[62:52] : {3'b0, a_raw[30:23]};
    wire [10:0] eb = dbl ? b_raw[62:52] : {3'b0, b_raw[30:23]};
    wire [10:0] ec = dbl ? c_raw[62:52] : {3'b0, c_raw[30:23]};
    wire [51:0] fa = dbl ? a_raw[51:0]  : {29'b0, a_raw[22:0]};
    wire [51:0] fb = dbl ? b_raw[51:0]  : {29'b0, b_raw[22:0]};
    wire [51:0] fc = dbl ? c_raw[51:0]  : {29'b0, c_raw[22:0]};
    wire [10:0] eall = dbl ? 11'h7ff : 11'h0ff;

    wire nan_a  = (ea == eall) & (fa != 52'b0);
    wire nan_b  = (eb == eall) & (fb != 52'b0);
    wire nan_c  = ((ec == eall) & (fc != 52'b0)) & fused;
    // signaling: quiet bit (frac MSB of the width) clear.  A misboxed
    // input is canonical-qNaN, never signaling.
    wire [51:0] qbit = dbl ? 52'h8000000000000 : 52'h0000000400000; // bit51 / bit22
    wire snan_a = nan_a & ((fa & qbit) == 52'b0) & ~msb0;
    wire snan_b = nan_b & ((fb & qbit) == 52'b0) & ~msb1;
    wire snan_c = nan_c & ((fc & qbit) == 52'b0) & ~msb2;
    wire qnan_a = nan_a & ~snan_a;
    wire qnan_b = nan_b & ~snan_b;
    wire qnan_c = nan_c & ~snan_c;

    // legacy propagation priority snan0 > snan1 > snan2 > qnan0 > qnan1 > qnan2
    wire prop_any = snan_a | snan_b | snan_c | qnan_a | qnan_b | qnan_c;
    wire [2:0] prop_sel = snan_a ? 3'd0 : snan_b ? 3'd1 : snan_c ? 3'd2 :
                          qnan_a ? 3'd3 : qnan_b ? 3'd4 : 3'd5;
    wire [63:0] prop_src = (prop_sel == 3'd0 || prop_sel == 3'd3) ? a_raw :
                           (prop_sel == 3'd1 || prop_sel == 3'd4) ? b_raw : c_raw;
    // quiet bit forced into the ORIGINAL bits, sign preserved; a misboxed
    // input already carries the canonical payload through a_raw/b_raw/c_raw.
    wire [63:0] prop64 = prop_src | 64'h0008_0000_0000_0000;
    wire [31:0] prop32 = prop_src[31:0] | 32'h0040_0000;

    //------------------------------------------------------------------
    // kernel request: raw significand product
    //------------------------------------------------------------------
    wire hid_a = dbl ? (ea != 11'b0) : (ea[7:0] != 8'b0);
    wire hid_b = dbl ? (eb != 11'b0) : (eb[7:0] != 8'b0);
    // significands (hidden bit + fraction); NaN/inf inputs feed garbage
    // products which the finite path never uses.
    wire [52:0] sig_a = dbl ? {hid_a & ~nan_a, a_raw[51:0]} : {29'b0, hid_a & ~nan_a, a_raw[22:0]};
    wire [52:0] sig_b = dbl ? {hid_b & ~nan_b, b_raw[51:0]} : {29'b0, hid_b & ~nan_b, b_raw[22:0]};

    assign fp_req_valid = (state == ST_WAIT) & ~acc_r & ~fp_resp_valid;
    assign fp_req_mode  = dbl ? 3'd1 : 3'd5;
    assign fp_req_a     = dbl ? {11'b0, sig_a} : {32'b0, 8'b0, sig_a[23:0]};
    assign fp_req_b     = dbl ? {11'b0, sig_b} : {32'b0, 8'b0, sig_b[23:0]};
    assign fp_resp_ready = 1'b1;   // always consumed immediately

    //------------------------------------------------------------------
    // combinational FMA evaluation once the product arrives
    //------------------------------------------------------------------
    wire [47:0]  prod32 = fp_resp_prod[47:0];
    wire [105:0] prod64 = fp_resp_prod[105:0];

    wire [31:0] res32_core;
    wire [4:0]  fl32_core;
    wire [63:0] res64_core;
    wire [4:0]  fl64_core;

    aq_rvv_fp_fma_top #(.EXP_W(8), .FRAC_W(23), .W(75)) ufma32(
        .clk(clk),
        .a_fp(a_ar[31:0]), .b_fp(b_ar[31:0]), .c_fp(c_ar[31:0]),
        .prod(prod32), .fma(fused), .rm(rm_r),
        .result(res32_core), .fflags(fl32_core));

    aq_rvv_fp_fma_top #(.EXP_W(11), .FRAC_W(52), .W(162)) ufma64(
        .clk(clk),
        .a_fp(a_ar), .b_fp(b_ar), .c_fp(c_ar),
        .prod(prod64), .fma(fused), .rm(rm_r),
        .result(res64_core), .fflags(fl64_core));

    //------------------------------------------------------------------
    // legacy NaN propagation override.
    //
    // The core canonicalizes every NaN.  When the core result is a NaN
    // and a genuine NaN input exists, legacy propagates the selected
    // input payload (sign preserved) provided dqnan=1.  Invalid-op NaNs
    // (no NaN input), misboxed-only NaNs already carry canonical payload
    // through the boxing fixup, and dqnan=0 all yield canonical positive
    // qNaN -- which is exactly what the core produces.
    //------------------------------------------------------------------
    wire core_nan32 = (&res32_core[30:23]) & (res32_core[22:0] != 23'b0);
    wire core_nan64 = (&res64_core[62:52]) & (res64_core[51:0] != 52'b0);
    wire use_prop   = prop_any & dqnan_r;
    wire [31:0] res32 = (core_nan32 & use_prop) ? prop32 : res32_core;
    wire [63:0] res64 = (core_nan64 & use_prop) ? prop64 : res64_core;

    //------------------------------------------------------------------
    // writeback holding registers: the response cycle enters the core
    // pipeline; the result is captured in ST_PIPE1 one cycle later and
    // held stable until granted.
    //------------------------------------------------------------------
    reg  [63:0] wb_data_r;
    reg  [4:0]  wb_fflags_r;
    reg  [4:0]  wb_index_r;

    wire take_resp = (state == ST_PIPE1) & ~kill;
    wire [63:0] res_boxed = dbl ? res64 : {32'hffffffff, res32};

    always @(posedge clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            wb_data_r   <= 64'd0;
            wb_fflags_r <= 5'd0;
            wb_index_r  <= 5'd0;
        end
        else if (take_resp) begin
            wb_data_r   <= res_boxed;
            wb_fflags_r <= dbl ? fl64_core : fl32_core;
            wb_index_r  <= dst_r;
        end
    end

    assign ufma_rbus_fpr_wb_req   = (state == ST_WB);
    assign ufma_rbus_fpr_wb_index = wb_index_r;
    assign ufma_rbus_fpr_wb_data  = wb_data_r;
    assign ufma_rbus_fflags       = wb_fflags_r;
    assign ufma_rbus_fflags_vld   = (state == ST_WB);

endmodule
