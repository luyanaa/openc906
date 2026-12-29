//======================================================================
// aq_rvv_lane.v -- one 64-bit RVV integer lane
//
// R1: all element add/sub/compare/min/max arithmetic goes through the
// shared partitionable aq_rvv_adder64.  The lane also carries the R1
// control envelope:
//   src*_vld : per-byte source validity
//   byte_en  : per-byte output enable
//   vxrm     : fixed-point rounding mode
//   round_en : apply rounding before right shift
// and exposes per-element carry/overflow/saturation flags.
//
// Inactive/invalid bytes preserve src2 (the architectural merge value).
// The lane remains combinational.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_lane(
    input  [2:0]  sew,          // 0=e8, 1=e16, 2=e32, 3=e64
    input  [6:0]  op,           // 7 bits: legacy ALU/MDU codes + A3 >= 64
    input  [63:0] src0,
    input  [63:0] src1,
    input  [63:0] src2,         // vd: merge/accumulator input
    input  [63:0] slide_src,    // neighbor element for slide1up/down
    input  [7:0]  carry_in,     // per-element carry/borrow-in (ADC/SBC)
    input  [7:0]  mask,         // one active bit per element
    input  [7:0]  src0_vld,
    input  [7:0]  src1_vld,
    input  [7:0]  src2_vld,
    input  [7:0]  byte_en,
    input  [1:0]  vxrm,
    input         round_en,
    output reg [63:0] result,
    output reg [7:0]  cmp_mask,
    output reg [7:0]  carry,
    output reg [7:0]  ovf,
    output reg [7:0]  sat_v,
    output reg        sat
);
    localparam [6:0] OP_ALU_ADD         = {2'b0, `RVV_ALU_ADD};
    localparam [6:0] OP_ALU_AND         = {2'b0, `RVV_ALU_AND};
    localparam [6:0] OP_ALU_BSLL        = {2'b0, `RVV_ALU_BSLL};
    localparam [6:0] OP_ALU_BSRL        = {2'b0, `RVV_ALU_BSRL};
    localparam [6:0] OP_ALU_MAX         = {2'b0, `RVV_ALU_MAX};
    localparam [6:0] OP_ALU_MAXU        = {2'b0, `RVV_ALU_MAXU};
    localparam [6:0] OP_ALU_MERGE       = {2'b0, `RVV_ALU_MERGE};
    localparam [6:0] OP_ALU_MIN         = {2'b0, `RVV_ALU_MIN};
    localparam [6:0] OP_ALU_MINU        = {2'b0, `RVV_ALU_MINU};
    localparam [6:0] OP_ALU_MV          = {2'b0, `RVV_ALU_MV};
    localparam [6:0] OP_ALU_OR          = {2'b0, `RVV_ALU_OR};
    localparam [6:0] OP_ALU_ROL         = {2'b0, `RVV_ALU_ROL};
    localparam [6:0] OP_ALU_ROR         = {2'b0, `RVV_ALU_ROR};
    localparam [6:0] OP_ALU_RSUB        = {2'b0, `RVV_ALU_RSUB};
    localparam [6:0] OP_ALU_SADD        = {1'b0, `RVV_ALU_SADD};
    localparam [6:0] OP_ALU_SADDU       = {1'b0, `RVV_ALU_SADDU};
    localparam [6:0] OP_ALU_SEQ         = {2'b0, `RVV_ALU_SEQ};
    localparam [6:0] OP_ALU_SGT         = {2'b0, `RVV_ALU_SGT};
    localparam [6:0] OP_ALU_SGTU        = {2'b0, `RVV_ALU_SGTU};
    localparam [6:0] OP_ALU_SLE         = {2'b0, `RVV_ALU_SLE};
    localparam [6:0] OP_ALU_SLEU        = {2'b0, `RVV_ALU_SLEU};
    localparam [6:0] OP_ALU_SLIDE1DOWN  = {2'b0, `RVV_ALU_SLIDE1DOWN};
    localparam [6:0] OP_ALU_SLIDE1UP    = {2'b0, `RVV_ALU_SLIDE1UP};
    localparam [6:0] OP_ALU_SLL         = {2'b0, `RVV_ALU_SLL};
    localparam [6:0] OP_ALU_SLT         = {2'b0, `RVV_ALU_SLT};
    localparam [6:0] OP_ALU_SLTU        = {2'b0, `RVV_ALU_SLTU};
    localparam [6:0] OP_ALU_SNE         = {2'b0, `RVV_ALU_SNE};
    localparam [6:0] OP_ALU_SRA         = {2'b0, `RVV_ALU_SRA};
    localparam [6:0] OP_ALU_SRL         = {2'b0, `RVV_ALU_SRL};
    localparam [6:0] OP_ALU_SSRA        = {1'b0, `RVV_ALU_SSRA};
    localparam [6:0] OP_ALU_SSRL        = {1'b0, `RVV_ALU_SSRL};
    localparam [6:0] OP_ALU_SSUB        = {1'b0, `RVV_ALU_SSUB};
    localparam [6:0] OP_ALU_SSUBU       = {1'b0, `RVV_ALU_SSUBU};
    localparam [6:0] OP_ALU_SUB         = {2'b0, `RVV_ALU_SUB};
    localparam [6:0] OP_ALU_VAADD       = {1'b0, `RVV_ALU_VAADD};
    localparam [6:0] OP_ALU_VAADDU      = {1'b0, `RVV_ALU_VAADDU};
    localparam [6:0] OP_ALU_VASUB       = {1'b0, `RVV_ALU_VASUB};
    localparam [6:0] OP_ALU_VASUBU      = {1'b0, `RVV_ALU_VASUBU};
    localparam [6:0] OP_ALU_VNCLIP      = `RVV_ALU_VNCLIP;
    localparam [6:0] OP_ALU_VNCLIPU     = `RVV_ALU_VNCLIPU;
    localparam [6:0] OP_ALU_VNSRA       = `RVV_ALU_VNSRA;
    localparam [6:0] OP_ALU_VNSRL       = `RVV_ALU_VNSRL;
    localparam [6:0] OP_ALU_VSEXT       = `RVV_ALU_VSEXT;
    localparam [6:0] OP_ALU_VSMUL       = `RVV_ALU_VSMUL;
    localparam [6:0] OP_ALU_VWSLL       = `RVV_ALU_VWSLL;
    localparam [6:0] OP_ALU_VZEXT       = `RVV_ALU_VZEXT;
    localparam [6:0] OP_ALU_WADD        = `RVV_ALU_WADD;
    localparam [6:0] OP_ALU_WADDU       = `RVV_ALU_WADDU;
    localparam [6:0] OP_ALU_WADDUW      = `RVV_ALU_WADDUW;
    localparam [6:0] OP_ALU_WADDW       = `RVV_ALU_WADDW;
    localparam [6:0] OP_ALU_WSUB        = `RVV_ALU_WSUB;
    localparam [6:0] OP_ALU_WSUBU       = `RVV_ALU_WSUBU;
    localparam [6:0] OP_ALU_WSUBUW      = `RVV_ALU_WSUBUW;
    localparam [6:0] OP_ALU_WSUBW       = `RVV_ALU_WSUBW;
    localparam [6:0] OP_ALU_XOR         = {2'b0, `RVV_ALU_XOR};
    localparam [6:0] OP_ALU_VMAND       = `RVV_ALU_VMAND;
    localparam [6:0] OP_ALU_VMNAND      = `RVV_ALU_VMNAND;
    localparam [6:0] OP_ALU_VMANDN      = `RVV_ALU_VMANDN;
    localparam [6:0] OP_ALU_VMXOR       = `RVV_ALU_VMXOR;
    localparam [6:0] OP_ALU_VMOR        = `RVV_ALU_VMOR;
    localparam [6:0] OP_ALU_VMNOR       = `RVV_ALU_VMNOR;
    localparam [6:0] OP_ALU_VMORN       = `RVV_ALU_VMORN;
    localparam [6:0] OP_ALU_VMXNOR      = `RVV_ALU_VMXNOR;
    localparam [6:0] OP_ALU_ANDN        = `RVV_ALU_ANDN;
    localparam [6:0] OP_ALU_VADC        = `RVV_ALU_VADC;
    localparam [6:0] OP_ALU_VSBC        = `RVV_ALU_VSBC;
    localparam [6:0] OP_ALU_VMADC       = `RVV_ALU_VMADC;
    localparam [6:0] OP_ALU_VMSBC       = `RVV_ALU_VMSBC;
    localparam [6:0] OP_ALU_VBREV8      = `RVV_ALU_VBREV8;
    localparam [6:0] OP_ALU_VREV8       = `RVV_ALU_VREV8;
    localparam [6:0] OP_ALU_VBREV       = `RVV_ALU_VBREV;
    localparam [6:0] OP_ALU_VCLZ        = `RVV_ALU_VCLZ;
    localparam [6:0] OP_ALU_VCTZ        = `RVV_ALU_VCTZ;
    localparam [6:0] OP_ALU_VCPOPV      = `RVV_ALU_VCPOPV;
    localparam [6:0] OP_ALU_VMV1R       = `RVV_ALU_VMV1R;
    localparam [6:0] OP_ALU_VMV2R       = `RVV_ALU_VMV2R;
    localparam [6:0] OP_ALU_VMV4R       = `RVV_ALU_VMV4R;
    localparam [6:0] OP_ALU_VMV8R       = `RVV_ALU_VMV8R;
    localparam [6:0] OP_ALU_VMVXS       = `RVV_ALU_VMVXS;
    localparam [6:0] OP_ALU_VMVSX       = `RVV_ALU_VMVSX;

    // Zvbb bit-manipulation helpers.  These are purely combinational and
    // unrolled per element by the case below; keeping them as functions
    // avoids repeating the width decode four times.
    function [7:0] rev8_byte;
        input [7:0] v;
        integer k;
        begin
            for (k = 0; k < 8; k = k + 1) rev8_byte[k] = v[7-k];
        end
    endfunction
    function [63:0] bitrev_elem;
        input [63:0] v;
        input [2:0] s;
        integer k;
        begin
            bitrev_elem = 64'b0;
            case (s)
            3'd0: for (k = 0; k < 8;  k = k + 1) bitrev_elem[k] = v[7-k];
            3'd1: for (k = 0; k < 16; k = k + 1) bitrev_elem[k] = v[15-k];
            3'd2: for (k = 0; k < 32; k = k + 1) bitrev_elem[k] = v[31-k];
            default: for (k = 0; k < 64; k = k + 1) bitrev_elem[k] = v[63-k];
            endcase
        end
    endfunction
    function [6:0] clz_elem;
        input [63:0] v;
        input [2:0] s;
        integer k;
        reg found;
        begin
            clz_elem = 7'd0;
            found = 1'b0;
            case (s)
            3'd0: for (k = 7; k >= 0; k = k - 1)
                if (!found) begin if (v[k]) found = 1'b1; else clz_elem = clz_elem + 7'd1; end
            3'd1: for (k = 15; k >= 0; k = k - 1)
                if (!found) begin if (v[k]) found = 1'b1; else clz_elem = clz_elem + 7'd1; end
            3'd2: for (k = 31; k >= 0; k = k - 1)
                if (!found) begin if (v[k]) found = 1'b1; else clz_elem = clz_elem + 7'd1; end
            default: for (k = 63; k >= 0; k = k - 1)
                if (!found) begin if (v[k]) found = 1'b1; else clz_elem = clz_elem + 7'd1; end
            endcase
        end
    endfunction
    function [6:0] ctz_elem;
        input [63:0] v;
        input [2:0] s;
        integer k;
        reg found;
        begin
            ctz_elem = 7'd0;
            found = 1'b0;
            case (s)
            3'd0: for (k = 0; k < 8; k = k + 1)
                if (!found) begin if (v[k]) found = 1'b1; else ctz_elem = ctz_elem + 7'd1; end
            3'd1: for (k = 0; k < 16; k = k + 1)
                if (!found) begin if (v[k]) found = 1'b1; else ctz_elem = ctz_elem + 7'd1; end
            3'd2: for (k = 0; k < 32; k = k + 1)
                if (!found) begin if (v[k]) found = 1'b1; else ctz_elem = ctz_elem + 7'd1; end
            default: for (k = 0; k < 64; k = k + 1)
                if (!found) begin if (v[k]) found = 1'b1; else ctz_elem = ctz_elem + 7'd1; end
            endcase
        end
    endfunction
    function [6:0] cpop_elem;
        input [63:0] v;
        input [2:0] s;
        integer k;
        begin
            cpop_elem = 7'd0;
            case (s)
            3'd0: for (k = 0; k < 8; k = k + 1)  cpop_elem = cpop_elem + v[k];
            3'd1: for (k = 0; k < 16; k = k + 1) cpop_elem = cpop_elem + v[k];
            3'd2: for (k = 0; k < 32; k = k + 1) cpop_elem = cpop_elem + v[k];
            default: for (k = 0; k < 64; k = k + 1) cpop_elem = cpop_elem + v[k];
            endcase
        end
    endfunction

    integer e, b, k;
    reg [7:0]  q0_e;            // Q[0] per element, for RNE and ROD
    reg [7:0]  inc_e;           // decide +1 per element, not a 64-bit vector
    reg        lt_e;
    reg        sat_e;           // this element left its range
    reg [63:0] br_tmp;

    wire [63:0] shift_result;
    wire [63:0] shift_src;
    wire [63:0] add_sum;
    wire [7:0]  add_cout;
    wire [7:0]  elem_lsb = (sew == 3'd0) ? 8'hff :
                           (sew == 3'd1) ? 8'h0f :
                           (sew == 3'd2) ? 8'h03 : 8'h01;
    wire        is_adc  = (op == OP_ALU_VADC) || (op == OP_ALU_VMADC);
    wire        is_sbc  = (op == OP_ALU_VSBC) || (op == OP_ALU_VMSBC);
    wire        is_sub  = (op == OP_ALU_SUB) ||
                          (op == OP_ALU_WSUBU) || (op == OP_ALU_WSUB) ||
                          (op == OP_ALU_WSUBUW) || (op == OP_ALU_WSUBW);
    // saturating add/sub read the adder as an adder or a subtractor and then
    // clamp, so they join add_sub below rather than the compare group
    wire        is_sat_u = (op == OP_ALU_SADDU) || (op == OP_ALU_SSUBU);
    wire        is_sat_s = (op == OP_ALU_SADD)  || (op == OP_ALU_SSUB);
    wire        is_sat   = is_sat_u || is_sat_s;

    //------------------------------------------------------------------
    // Fixed-point scaling shifts and averaging
    //
    // vssrl/vssra are the existing right shifts with the rounding increment
    // switched on, so they reuse inc_e; their only new piece is the
    // saturation report.  The averaging ops need one bit more than SEW: the
    // exact sum or difference, whose extra bit the adder's carry (or the
    // borrow) already is, plus -- for the signed forms -- the sign of the
    // exact result, which is the same test the compares use.  Shifting that
    // (SEW+1)-bit value right by one is then the incrementer above with
    // guard = bit 0 and sticky = 0.
    //------------------------------------------------------------------
    wire        is_ssrl = (op == OP_ALU_SSRL);
    wire        is_ssra = (op == OP_ALU_SSRA);
    wire        is_ssr  = is_ssrl || is_ssra;
    wire        is_avg_u   = (op == OP_ALU_VAADDU) || (op == OP_ALU_VASUBU);
    wire        is_avg_s   = (op == OP_ALU_VAADD)  || (op == OP_ALU_VASUB);
    wire        is_avg_sub = (op == OP_ALU_VASUBU) || (op == OP_ALU_VASUB);
    wire        is_avg     = is_avg_u || is_avg_s;
    // A3 mixed-width / fractional multiply operations.  The widening
    // add/sub codes reuse the same adder as ADD/SUB once the engine has
    // formatted both operands to the destination width.  vwsll reuses the
    // left shifter.  Narrowing ops run the shifter at the wide source width
    // and keep the low half in each wide field for the beat converter.
    wire        is_vwsll   = (op == OP_ALU_VWSLL);
    wire        is_nsrl    = (op == OP_ALU_VNSRL);
    wire        is_nsra    = (op == OP_ALU_VNSRA);
    wire        is_nclipu  = (op == OP_ALU_VNCLIPU);
    wire        is_nclip   = (op == OP_ALU_VNCLIP);
    wire        is_narrow_op = is_nsrl || is_nsra || is_nclipu || is_nclip;
    wire        is_narrow_clip = is_nclipu || is_nclip;
    wire        is_smul    = (op == OP_ALU_VSMUL);
    // Every op that reads the adder as a *subtractor*: the min/max select, the
    // two less-than compares, and the six mask compares added on top of them.
    // Missing one of these silently makes that op compare src0 + src1 instead
    // of src0 - src1, which is why the directed cases below exist.
    wire        is_cmp  = (op == OP_ALU_SLT)  || (op == OP_ALU_SLTU) ||
                          (op == OP_ALU_MIN)  || (op == OP_ALU_MAX)  ||
                          (op == OP_ALU_MINU) || (op == OP_ALU_MAXU) ||
                          (op >= OP_ALU_SEQ && op <= OP_ALU_SGTU);
    // vrsub.vx/vi is x[rs1] - vs2, so the arithmetic operands swap.  The swap
    // lives on the adder inputs so the carry/overflow logic below stays one
    // statement per case instead of a second copy with the operands exchanged.
    wire        is_rsub  = (op == OP_ALU_RSUB);
    wire        add_sub  = is_sub || is_cmp || is_rsub || is_avg_sub ||
                           (op == OP_ALU_SSUBU) || (op == OP_ALU_SSUB) ||
                           is_sbc;
    wire [7:0]  add_seed = is_adc ? carry_in :
                           is_sbc ? ~carry_in :
                           (add_sub ? elem_lsb : 8'b0);
    wire [63:0] add_a    = is_rsub ? src1 : src0;
    wire [63:0] add_b    = is_rsub ? src0 : src1;

    // Main arithmetic/compare adder.
    aq_rvv_adder64 u_add(
        .a(add_a), .b(add_b), .sew(sew), .sub(add_sub), .seed(add_seed),
        .sum(add_sum), .elem_cout(add_cout), .slice_cout());

    //------------------------------------------------------------------
    // Rounding increment (RVV 1.0, applied AFTER the shift)
    //
    //   Q = X >> d        G = X[d-1]        S = |X[d-2:0]
    //   RNU: G            RNE: G & (S | Q[0])
    //   RDN: 0            ROD: ~Q[0] & (G | S)
    //
    // G and S come from the shifter, which already knows which bits it threw
    // away.  The decision is then one bit per element, so the +1 is a
    // segmented incrementer and not a second 64-bit adder, and the four
    // methods appear once instead of once per SEW.
    //
    // The shifter always sees the raw source: rounding is a post-shift add.
    //------------------------------------------------------------------
    assign shift_src = src0;

    // vssrl/vssra are the same barrel shifted right with rounding, so the
    // shifter is told the shift code rather than the fixed-point opcode.
    wire [4:0] sh_op = is_ssrl ? OP_ALU_SRL[4:0] :
                       is_ssra ? OP_ALU_SRA[4:0] :
                       is_vwsll ? OP_ALU_SLL[4:0] :
                       (is_nsrl || is_nclipu) ? OP_ALU_SRL[4:0] :
                       (is_nsra || is_nclip)  ? OP_ALU_SRA[4:0] : op[4:0];
    wire [7:0] sh_guard, sh_sticky;
    wire       round_vld = (round_en &&
                            ((op == OP_ALU_SRL) || (op == OP_ALU_SRA)))
                           || is_ssr || is_narrow_clip;

    always @(*) begin
        q0_e = 8'b0;
        case (sew)
        3'd0: for (e = 0; e < 8; e = e + 1) q0_e[e] = shift_result[e*8];
        3'd1: for (e = 0; e < 4; e = e + 1) q0_e[e] = shift_result[e*16];
        3'd2: for (e = 0; e < 2; e = e + 1) q0_e[e] = shift_result[e*32];
        default: q0_e[0] = shift_result[0];
        endcase
    end

    always @(*) begin
        inc_e = 8'b0;
        if (round_vld) begin
            case (vxrm)
            2'b00:   inc_e = sh_guard;                           // rnu
            2'b01:   inc_e = sh_guard & (sh_sticky | q0_e);       // rne
            2'b10:   inc_e = 8'b0;                                // rdn
            default: inc_e = (~q0_e) & (sh_guard | sh_sticky);    // rod
            endcase
            // Only real elements may increment; elem_lsb is the per-element
            // validity mask already used by the adder partition.
            inc_e = inc_e & elem_lsb;
        end
    end

    aq_rvv_shifter u_shifter (
        .sew      (sew),
        .op       (sh_op),
        .src      (shift_src),
        .src1     (src1),
        .slide_src(slide_src),
        .result   (shift_result),
        .guard    (sh_guard),
        .sticky   (sh_sticky)
    );

    //------------------------------------------------------------------
    // One segmented incrementer, two clients
    //
    // R = Q + inc with inc in {0,1} per element is needed twice: the scaling
    // shifts and the rounded plain shifts add to shift_result, and the
    // averaging group adds to avg_q.  No opcode is both -- the case that
    // produces `result` selects exactly one of them -- so the two 64-bit
    // incrementers this file used to instantiate are one, with the operand and
    // the increment byte selected ahead of it.  The select is 64 bits of 2:1
    // mux against a second copy of the prefix network, and the networks are
    // what the area is made of; the comparison is in regress/README.md.
    //------------------------------------------------------------------
    wire [63:0] inc_a   = is_avg ? avg_q : shift_result;
    wire [7:0]  inc_sel = is_avg ? avg_inc : inc_e;
    wire [63:0] inc_sum;

    aq_rvv_inc_seg u_inc (
        .sew(sew), .a(inc_a), .inc(inc_sel), .sum(inc_sum));

    wire [63:0] round_result = inc_sum;
    wire [63:0] avg_result   = inc_sum;

    //------------------------------------------------------------------
    // Averaging: Q = (a +/- b) >> 1 with the (SEW+1)-bit exact value, so Q's
    // top bit is the carry (unsigned) or the sign of the exact result
    // (signed).  Guard is bit 0 of the sum, sticky is empty, and Q[0] is
    // bit 1 -- the same three quantities the shift rounding above uses.
    //------------------------------------------------------------------
    reg  [63:0] avg_q;
    reg  [7:0]  avg_g, avg_q0, avg_inc;
    reg         xm;

    always @(*) begin
        avg_q  = 64'b0;
        avg_g  = 8'b0;
        avg_q0 = 8'b0;
        case (sew)
        3'd0: for (e = 0; e < 8; e = e + 1) begin
            xm = is_avg_u ? (is_avg_sub ? ~add_cout[e] : add_cout[e])
                          : (is_avg_sub
                             ? ((add_a[e*8+7] != add_b[e*8+7]) ? add_a[e*8+7]
                                                              : add_sum[e*8+7])
                             : ((add_a[e*8+7] == add_b[e*8+7]) ? add_a[e*8+7]
                                                              : add_sum[e*8+7]));
            avg_q[e*8 +: 8] = {xm, add_sum[e*8+1 +: 7]};
            avg_g[e]   = add_sum[e*8];
            avg_q0[e]  = add_sum[e*8+1];
        end
        3'd1: for (e = 0; e < 4; e = e + 1) begin
            xm = is_avg_u ? (is_avg_sub ? ~add_cout[e] : add_cout[e])
                          : (is_avg_sub
                             ? ((add_a[e*16+15] != add_b[e*16+15]) ? add_a[e*16+15]
                                                                  : add_sum[e*16+15])
                             : ((add_a[e*16+15] == add_b[e*16+15]) ? add_a[e*16+15]
                                                                  : add_sum[e*16+15]));
            avg_q[e*16 +: 16] = {xm, add_sum[e*16+1 +: 15]};
            avg_g[e]  = add_sum[e*16];
            avg_q0[e] = add_sum[e*16+1];
        end
        3'd2: for (e = 0; e < 2; e = e + 1) begin
            xm = is_avg_u ? (is_avg_sub ? ~add_cout[e] : add_cout[e])
                          : (is_avg_sub
                             ? ((add_a[e*32+31] != add_b[e*32+31]) ? add_a[e*32+31]
                                                                  : add_sum[e*32+31])
                             : ((add_a[e*32+31] == add_b[e*32+31]) ? add_a[e*32+31]
                                                                  : add_sum[e*32+31]));
            avg_q[e*32 +: 32] = {xm, add_sum[e*32+1 +: 31]};
            avg_g[e]  = add_sum[e*32];
            avg_q0[e] = add_sum[e*32+1];
        end
        default: begin
            xm = is_avg_u ? (is_avg_sub ? ~add_cout[0] : add_cout[0])
                          : (is_avg_sub
                             ? ((add_a[63] != add_b[63]) ? add_a[63] : add_sum[63])
                             : ((add_a[63] == add_b[63]) ? add_a[63] : add_sum[63]));
            avg_q  = {xm, add_sum[63:1]};
            avg_g[0]  = add_sum[0];
            avg_q0[0] = add_sum[1];
        end
        endcase
    end

    always @(*) begin
        case (vxrm)
        2'b00:   avg_inc = avg_g;                              // rnu
        2'b01:   avg_inc = avg_g & avg_q0;                      // rne
        2'b10:   avg_inc = 8'b0;                                // rdn
        default: avg_inc = (~avg_q0) & avg_g;                   // rod
        endcase
        avg_inc = avg_inc & elem_lsb;
    end

    // avg_result is the shared incrementer above, selected by is_avg.

    //------------------------------------------------------------------
    // A3 fractional multiply: per-element signed 2*SEW product rounding
    // and saturation.  The MDU returns the low and high SEW halves in
    // src0/src1; each element's 2*SEW product is assembled with its sign
    // bit, shifted right by SEW-1 using vxrm, and clipped to signed SEW.
    //------------------------------------------------------------------
    reg [127:0] vsm_p_r;
    reg [64:0]  vsm_t_r;

    function [64:0] vsmul_elem;
        input [127:0] pbits;
        input [1:0]   rm;
        input [2:0]   sw;
        reg signed [127:0] p, q;
        reg g, st, q0, inc, sat;
        reg [63:0] res;
        integer d;
        begin
            d   = (8 << sw) - 1;
            p   = pbits;
            g   = pbits[d-1];
            st  = ((pbits & ((128'd1 << (d-1)) - 128'd1)) != 128'd0);
            q0  = pbits[d];
            case (rm)
            2'b00:   inc = g;
            2'b01:   inc = g & (st | q0);
            2'b10:   inc = 1'b0;
            default: inc = (~q0) & (g | st);
            endcase
            // Keep the arithmetic shift on its own statement: adding an
            // unsigned 1-bit increment in the same expression can make the
            // whole expression context-unsigned and turn >>> into a logical
            // shift in some simulators, destroying the sign extension.
            q = p >>> d;
            if (inc) q = q + 1'b1;
            sat = 1'b0;
            res = 64'b0;
            case (sw)
            3'd0: begin
                if ((&q[127:7]) || (~|q[127:7])) res[7:0] = q[7:0];
                else begin sat = 1'b1; res[7:0] = q[127] ? 8'h80 : 8'h7f; end
            end
            3'd1: begin
                if ((&q[127:15]) || (~|q[127:15])) res[15:0] = q[15:0];
                else begin sat = 1'b1; res[15:0] = q[127] ? 16'h8000 : 16'h7fff; end
            end
            3'd2: begin
                if ((&q[127:31]) || (~|q[127:31])) res[31:0] = q[31:0];
                else begin sat = 1'b1; res[31:0] = q[127] ? 32'h8000_0000 : 32'h7fff_ffff; end
            end
            default: begin
                if ((&q[127:63]) || (~|q[127:63])) res = q[63:0];
                else begin sat = 1'b1; res = q[127] ? 64'h8000_0000_0000_0000
                                                    : 64'h7fff_ffff_ffff_ffff; end
            end
            endcase
            vsmul_elem = {sat, res};
        end
    endfunction

    // vssrl/vssra are scaling shifts, not saturating operations: a rounding
    // increment that carries out of the element simply wraps.  vxsat records a
    // result that had to be clamped to fit its format, and 0xff + 1 wrapping to
    // 0x00 is ordinary two's complement, not saturation, so the flag is left
    // alone.  Measured on spike with vxsat cleared first: vssra.vi v2, v1, 1 on
    // 0xff at vxrm=RNU gives 0x00 and vxsat stays 0; the vsaddu control on the
    // same operands gives 1.  An earlier round of this work claimed the flag was
    // set here, from a run that only read the result byte back.

    always @(*) begin
        result   = 64'b0;
        cmp_mask = 8'b0;
        carry    = 8'b0;
        ovf      = 8'b0;
        sat_v    = 8'b0;
        sat      = 1'b0;

        case (op)
        //--------------------------------------------------------------
        // add / subtract: one partitionable adder, no inter-element carry
        //--------------------------------------------------------------
        OP_ALU_ADD: begin
            result = add_sum;
        end
        OP_ALU_SUB: begin
            result = add_sum;
        end
        OP_ALU_RSUB: begin
            result = add_sum;
        end
        // widening add/sub: operands arrive already widened to the
        // destination width, so the shared partitioned adder is the op
        OP_ALU_WADDU, OP_ALU_WADD, OP_ALU_WADDUW, OP_ALU_WADDW,
        OP_ALU_WSUBU, OP_ALU_WSUB, OP_ALU_WSUBUW, OP_ALU_WSUBW: begin
            result = add_sum;
        end
        //--------------------------------------------------------------
        // bitwise
        //--------------------------------------------------------------
        OP_ALU_AND: result = src0 & src1;
        OP_ALU_OR:  result = src0 | src1;
        OP_ALU_XOR: result = src0 ^ src1;
        //--------------------------------------------------------------
        // mask logical (.mm): full 64-bit bitwise, independent of SEW/LMUL.
        // The engine drives all bytes valid so the envelope cannot inject
        // src2; bit-level tail/vstart merge happens at writeback.
        //--------------------------------------------------------------
        OP_ALU_VMAND:  result =  src0 &  src1;
        OP_ALU_VMNAND: result = ~(src0 &  src1);
        OP_ALU_VMANDN: result =  src0 & ~src1;
        OP_ALU_VMXOR:  result =  src0 ^  src1;
        OP_ALU_VMOR:   result =  src0 |  src1;
        OP_ALU_VMNOR:  result = ~(src0 |  src1);
        OP_ALU_VMORN:  result =  src0 | ~src1;
        OP_ALU_VMXNOR: result = ~(src0 ^  src1);
        //--------------------------------------------------------------
        // shifts: the amount is the low bits of each element
        //--------------------------------------------------------------
        // Rounding only applies to the right shifts; the increment is a
        // post-shift add, so the rounded value comes from u_round.
        OP_ALU_SRL, OP_ALU_SRA:
            result = round_vld ? round_result : shift_result;
        OP_ALU_SLL, OP_ALU_ROL, OP_ALU_ROR,
        OP_ALU_BSLL, OP_ALU_BSRL,
        OP_ALU_VWSLL,
        OP_ALU_SLIDE1UP, OP_ALU_SLIDE1DOWN:
            result = shift_result;
        //--------------------------------------------------------------
        // compares: use the subtractor's carry/sign
        //--------------------------------------------------------------
        OP_ALU_SLT: begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1)
                cmp_mask[e] = (src0[e*8+7] ^ src1[e*8+7]) ? src0[e*8+7]
                                                           : add_sum[e*8+7];
            3'd1: for (e = 0; e < 4; e = e + 1)
                cmp_mask[e] = (src0[e*16+15] ^ src1[e*16+15]) ? src0[e*16+15]
                                                               : add_sum[e*16+15];
            3'd2: for (e = 0; e < 2; e = e + 1)
                cmp_mask[e] = (src0[e*32+31] ^ src1[e*32+31]) ? src0[e*32+31]
                                                               : add_sum[e*32+31];
            default:
                cmp_mask[0] = (src0[63] ^ src1[63]) ? src0[63] : add_sum[63];
            endcase
        end
        OP_ALU_SLTU: begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) cmp_mask[e] = ~add_cout[e];
            3'd1: for (e = 0; e < 4; e = e + 1) cmp_mask[e] = ~add_cout[e];
            3'd2: for (e = 0; e < 2; e = e + 1) cmp_mask[e] = ~add_cout[e];
            default: cmp_mask[0] = ~add_cout[0];
            endcase
        end
        //--------------------------------------------------------------
        // the remaining mask compares
        //
        // Two primitives cover all six: the element sum is zero exactly when
        // the operands are equal, and the signed/unsigned less-than is what
        // the SLT/SLTU cases above already compute.  less-or-equal is
        // lt | eq, greater-than its complement.
        //--------------------------------------------------------------
        OP_ALU_SEQ: begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1)
                cmp_mask[e] = (add_sum[e*8 +: 8] == 8'b0);
            3'd1: for (e = 0; e < 4; e = e + 1)
                cmp_mask[e] = (add_sum[e*16 +: 16] == 16'b0);
            3'd2: for (e = 0; e < 2; e = e + 1)
                cmp_mask[e] = (add_sum[e*32 +: 32] == 32'b0);
            default:
                cmp_mask[0] = (add_sum == 64'b0);
            endcase
        end
        OP_ALU_SNE: begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1)
                cmp_mask[e] = (add_sum[e*8 +: 8] != 8'b0);
            3'd1: for (e = 0; e < 4; e = e + 1)
                cmp_mask[e] = (add_sum[e*16 +: 16] != 16'b0);
            3'd2: for (e = 0; e < 2; e = e + 1)
                cmp_mask[e] = (add_sum[e*32 +: 32] != 32'b0);
            default:
                cmp_mask[0] = (add_sum != 64'b0);
            endcase
        end
        OP_ALU_SLE, OP_ALU_SLEU, OP_ALU_SGT, OP_ALU_SGTU: begin
            // le = lt | eq, gt = !le; the signed/unsigned choice is the same
            // one SLT and SLTU make.
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) begin
                if ((op == OP_ALU_SLE) || (op == OP_ALU_SGT))
                    lt_e = (src0[e*8+7] ^ src1[e*8+7]) ? src0[e*8+7]
                                                       : add_sum[e*8+7];
                else
                    lt_e = ~add_cout[e];
                cmp_mask[e] = ((op == OP_ALU_SGT) || (op == OP_ALU_SGTU))
                              ? ~(lt_e | (add_sum[e*8 +: 8] == 8'b0))
                              :  (lt_e | (add_sum[e*8 +: 8] == 8'b0));
            end
            3'd1: for (e = 0; e < 4; e = e + 1) begin
                if ((op == OP_ALU_SLE) || (op == OP_ALU_SGT))
                    lt_e = (src0[e*16+15] ^ src1[e*16+15]) ? src0[e*16+15]
                                                           : add_sum[e*16+15];
                else
                    lt_e = ~add_cout[e];
                cmp_mask[e] = ((op == OP_ALU_SGT) || (op == OP_ALU_SGTU))
                              ? ~(lt_e | (add_sum[e*16 +: 16] == 16'b0))
                              :  (lt_e | (add_sum[e*16 +: 16] == 16'b0));
            end
            3'd2: for (e = 0; e < 2; e = e + 1) begin
                if ((op == OP_ALU_SLE) || (op == OP_ALU_SGT))
                    lt_e = (src0[e*32+31] ^ src1[e*32+31]) ? src0[e*32+31]
                                                           : add_sum[e*32+31];
                else
                    lt_e = ~add_cout[e];
                cmp_mask[e] = ((op == OP_ALU_SGT) || (op == OP_ALU_SGTU))
                              ? ~(lt_e | (add_sum[e*32 +: 32] == 32'b0))
                              :  (lt_e | (add_sum[e*32 +: 32] == 32'b0));
            end
            default: begin
                if ((op == OP_ALU_SLE) || (op == OP_ALU_SGT))
                    lt_e = (src0[63] ^ src1[63]) ? src0[63] : add_sum[63];
                else
                    lt_e = ~add_cout[0];
                cmp_mask[0] = ((op == OP_ALU_SGT) || (op == OP_ALU_SGTU))
                              ? ~(lt_e | (add_sum == 64'b0))
                              :  (lt_e | (add_sum == 64'b0));
            end
            endcase
        end
        //--------------------------------------------------------------
        // fixed-point saturating add/sub
        //
        // The clamp needs no second adder: the element carry says whether an
        // unsigned operation left its range (carry for the add, borrow for the
        // subtract) and the sign test says the same for the signed ones.  The
        // clamped value is all ones, all zeros, or the element's own maximum or
        // minimum, chosen by the sign of the first operand -- which is the side
        // the result ran off.
        //--------------------------------------------------------------
        OP_ALU_SADDU, OP_ALU_SADD, OP_ALU_SSUBU, OP_ALU_SSUB: begin
            result = add_sum;
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) begin
                if (is_sat_u)
                    sat_e = (op == OP_ALU_SADDU) ? add_cout[e] : ~add_cout[e];
                else
                    sat_e = (op == OP_ALU_SADD)
                            ? ((add_a[e*8+7] == add_b[e*8+7]) &&
                               (add_sum[e*8+7] != add_a[e*8+7]))
                            : ((add_a[e*8+7] != add_b[e*8+7]) &&
                               (add_sum[e*8+7] != add_a[e*8+7]));
                sat_v[e] = sat_e;
                if (sat_e) begin
                    if (op == OP_ALU_SADDU)       result[e*8 +: 8] = 8'hff;
                    else if (op == OP_ALU_SSUBU)  result[e*8 +: 8] = 8'h00;
                    else result[e*8 +: 8] = add_a[e*8+7] ? 8'h80 : 8'h7f;
                end
            end
            3'd1: for (e = 0; e < 4; e = e + 1) begin
                if (is_sat_u)
                    sat_e = (op == OP_ALU_SADDU) ? add_cout[e] : ~add_cout[e];
                else
                    sat_e = (op == OP_ALU_SADD)
                            ? ((add_a[e*16+15] == add_b[e*16+15]) &&
                               (add_sum[e*16+15] != add_a[e*16+15]))
                            : ((add_a[e*16+15] != add_b[e*16+15]) &&
                               (add_sum[e*16+15] != add_a[e*16+15]));
                sat_v[e] = sat_e;
                if (sat_e) begin
                    if (op == OP_ALU_SADDU)       result[e*16 +: 16] = 16'hffff;
                    else if (op == OP_ALU_SSUBU)  result[e*16 +: 16] = 16'h0000;
                    else result[e*16 +: 16] = add_a[e*16+15] ? 16'h8000 : 16'h7fff;
                end
            end
            3'd2: for (e = 0; e < 2; e = e + 1) begin
                if (is_sat_u)
                    sat_e = (op == OP_ALU_SADDU) ? add_cout[e] : ~add_cout[e];
                else
                    sat_e = (op == OP_ALU_SADD)
                            ? ((add_a[e*32+31] == add_b[e*32+31]) &&
                               (add_sum[e*32+31] != add_a[e*32+31]))
                            : ((add_a[e*32+31] != add_b[e*32+31]) &&
                               (add_sum[e*32+31] != add_a[e*32+31]));
                sat_v[e] = sat_e;
                if (sat_e) begin
                    if (op == OP_ALU_SADDU)       result[e*32 +: 32] = 32'hffff_ffff;
                    else if (op == OP_ALU_SSUBU)  result[e*32 +: 32] = 32'h0000_0000;
                    else result[e*32 +: 32] = add_a[e*32+31] ? 32'h8000_0000
                                                             : 32'h7fff_ffff;
                end
            end
            default: begin
                if (is_sat_u)
                    sat_e = (op == OP_ALU_SADDU) ? add_cout[0] : ~add_cout[0];
                else
                    sat_e = (op == OP_ALU_SADD)
                            ? ((add_a[63] == add_b[63]) && (add_sum[63] != add_a[63]))
                            : ((add_a[63] != add_b[63]) && (add_sum[63] != add_a[63]));
                sat_v[0] = sat_e;
                if (sat_e) begin
                    if (op == OP_ALU_SADDU)
                        result = 64'hffff_ffff_ffff_ffff;
                    else if (op == OP_ALU_SSUBU)
                        result = 64'h0000_0000_0000_0000;
                    else result = add_a[63] ? 64'h8000_0000_0000_0000
                                            : 64'h7fff_ffff_ffff_ffff;
                end
            end
            endcase
        end
        //--------------------------------------------------------------
        // fixed-point scaling shifts: round and wrap, never clamp
        //--------------------------------------------------------------
        OP_ALU_SSRL, OP_ALU_SSRA: begin
            // rounded, and wrapped if the increment carried out; no clamp, so
            // no vxsat
            result = round_result;
        end
        //--------------------------------------------------------------
        // fixed-point averaging: (a +/- b) >> 1, rounded, no clamp
        //--------------------------------------------------------------
        OP_ALU_VAADDU, OP_ALU_VAADD, OP_ALU_VASUBU, OP_ALU_VASUB: begin
            result = avg_result;
        end
        //--------------------------------------------------------------
        // min / max, selected by the same subtractor comparison
        //--------------------------------------------------------------
        OP_ALU_MIN, OP_ALU_MAX, OP_ALU_MINU, OP_ALU_MAXU: begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) begin
                if ((op == OP_ALU_MIN) || (op == OP_ALU_MAX))
                    lt_e = (src0[e*8+7] ^ src1[e*8+7]) ? src0[e*8+7]
                                                       : add_sum[e*8+7];
                else
                    lt_e = ~add_cout[e];
                result[e*8 +: 8] = (lt_e == ((op == OP_ALU_MIN) ||
                                             (op == OP_ALU_MINU)))
                                    ? src0[e*8 +: 8] : src1[e*8 +: 8];
            end
            3'd1: for (e = 0; e < 4; e = e + 1) begin
                if ((op == OP_ALU_MIN) || (op == OP_ALU_MAX))
                    lt_e = (src0[e*16+15] ^ src1[e*16+15]) ? src0[e*16+15]
                                                           : add_sum[e*16+15];
                else
                    lt_e = ~add_cout[e];
                result[e*16 +: 16] = (lt_e == ((op == OP_ALU_MIN) ||
                                               (op == OP_ALU_MINU)))
                                      ? src0[e*16 +: 16] : src1[e*16 +: 16];
            end
            3'd2: for (e = 0; e < 2; e = e + 1) begin
                if ((op == OP_ALU_MIN) || (op == OP_ALU_MAX))
                    lt_e = (src0[e*32+31] ^ src1[e*32+31]) ? src0[e*32+31]
                                                           : add_sum[e*32+31];
                else
                    lt_e = ~add_cout[e];
                result[e*32 +: 32] = (lt_e == ((op == OP_ALU_MIN) ||
                                               (op == OP_ALU_MINU)))
                                      ? src0[e*32 +: 32] : src1[e*32 +: 32];
            end
            default: begin
                lt_e = (src0[63] ^ src1[63]) ? src0[63] : add_sum[63];
                if ((op == OP_ALU_MINU) || (op == OP_ALU_MAXU))
                    lt_e = ~add_cout[0];
                result = (lt_e == ((op == OP_ALU_MIN) ||
                                   (op == OP_ALU_MINU)))
                         ? src0 : src1;
            end
            endcase
        end
        //--------------------------------------------------------------
        // A3 extension / narrowing / fractional multiply
        //--------------------------------------------------------------
        OP_ALU_VZEXT, OP_ALU_VSEXT: begin
            result = src0;
        end
        OP_ALU_VNSRL, OP_ALU_VNSRA: begin
            result = shift_result;
        end
        OP_ALU_VNCLIPU, OP_ALU_VNCLIP: begin
            result = 64'b0;
            sat_v  = 8'b0;
            case (sew)
            3'd1: for (e = 0; e < 4; e = e + 1) begin
                if (is_nclipu) begin
                    if (round_result[e*16+8 +: 8] != 8'b0) begin
                        sat_v[e] = 1'b1;
                        result[e*16 +: 16] = {8'b0, 8'hff};
                    end else
                        result[e*16 +: 16] = {8'b0, round_result[e*16 +: 8]};
                end else begin
                    if ((&round_result[e*16+7 +: 9]) ||
                        (~|round_result[e*16+7 +: 9]))
                        result[e*16 +: 16] = {8'b0, round_result[e*16 +: 8]};
                    else begin
                        sat_v[e] = 1'b1;
                        result[e*16 +: 16] = {8'b0,
                            round_result[e*16+15] ? 8'h80 : 8'h7f};
                    end
                end
            end
            3'd2: for (e = 0; e < 2; e = e + 1) begin
                if (is_nclipu) begin
                    if (round_result[e*32+16 +: 16] != 16'b0) begin
                        sat_v[e] = 1'b1;
                        result[e*32 +: 32] = {16'b0, 16'hffff};
                    end else
                        result[e*32 +: 32] = {16'b0, round_result[e*32 +: 16]};
                end else begin
                    if ((&round_result[e*32+15 +: 17]) ||
                        (~|round_result[e*32+15 +: 17]))
                        result[e*32 +: 32] = {16'b0, round_result[e*32 +: 16]};
                    else begin
                        sat_v[e] = 1'b1;
                        result[e*32 +: 32] = {16'b0,
                            round_result[e*32+31] ? 16'h8000 : 16'h7fff};
                    end
                end
            end
            default: begin
                if (is_nclipu) begin
                    if (round_result[32 +: 32] != 32'b0) begin
                        sat_v[0] = 1'b1;
                        result = {32'b0, 32'hffff_ffff};
                    end else
                        result = {32'b0, round_result[31:0]};
                end else begin
                    if ((&round_result[31 +: 33]) ||
                        (~|round_result[31 +: 33]))
                        result = {32'b0, round_result[31:0]};
                    else begin
                        sat_v[0] = 1'b1;
                        result = {32'b0,
                            round_result[63] ? 32'h8000_0000 : 32'h7fff_ffff};
                    end
                end
            end
            endcase
        end
        OP_ALU_VSMUL: begin
            result = 64'b0;
            sat_v  = 8'b0;
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) begin
                vsm_p_r = {{112{src1[e*8+7]}}, src1[e*8 +: 8],
                           src0[e*8 +: 8]};
                vsm_t_r = vsmul_elem(vsm_p_r, vxrm, 3'd0);
                result[e*8 +: 8] = vsm_t_r[7:0];
                sat_v[e] = vsm_t_r[64];
            end
            3'd1: for (e = 0; e < 4; e = e + 1) begin
                vsm_p_r = {{96{src1[e*16+15]}}, src1[e*16 +: 16],
                           src0[e*16 +: 16]};
                vsm_t_r = vsmul_elem(vsm_p_r, vxrm, 3'd1);
                result[e*16 +: 16] = vsm_t_r[15:0];
                sat_v[e] = vsm_t_r[64];
            end
            3'd2: for (e = 0; e < 2; e = e + 1) begin
                vsm_p_r = {{64{src1[e*32+31]}}, src1[e*32 +: 32],
                           src0[e*32 +: 32]};
                vsm_t_r = vsmul_elem(vsm_p_r, vxrm, 3'd2);
                result[e*32 +: 32] = vsm_t_r[31:0];
                sat_v[e] = vsm_t_r[64];
            end
            default: begin
                vsm_p_r = {src1, src0};
                vsm_t_r = vsmul_elem(vsm_p_r, vxrm, 3'd3);
                result  = vsm_t_r[63:0];
                sat_v[0] = vsm_t_r[64];
            end
            endcase
        end
        //--------------------------------------------------------------
        // carry-in add/subtract and mask-result carry forms
        //--------------------------------------------------------------
        OP_ALU_VADC, OP_ALU_VSBC: begin
            result = add_sum;
        end
        OP_ALU_VMADC: begin
            result = 64'b0;
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) cmp_mask[e] = add_cout[e];
            3'd1: for (e = 0; e < 4; e = e + 1) cmp_mask[e] = add_cout[e];
            3'd2: for (e = 0; e < 2; e = e + 1) cmp_mask[e] = add_cout[e];
            default: cmp_mask[0] = add_cout[0];
            endcase
        end
        OP_ALU_VMSBC: begin
            result = 64'b0;
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) cmp_mask[e] = ~add_cout[e];
            3'd1: for (e = 0; e < 4; e = e + 1) cmp_mask[e] = ~add_cout[e];
            3'd2: for (e = 0; e < 2; e = e + 1) cmp_mask[e] = ~add_cout[e];
            default: cmp_mask[0] = ~add_cout[0];
            endcase
        end
        //--------------------------------------------------------------
        // Zvbb bit manipulation
        //--------------------------------------------------------------
        OP_ALU_ANDN: result = src0 & ~src1;
        OP_ALU_VBREV8: begin
            for (b = 0; b < 8; b = b + 1)
                result[b*8 +: 8] = rev8_byte(src0[b*8 +: 8]);
        end
        OP_ALU_VREV8: begin
            case (sew)
            3'd0: result = src0;
            3'd1: for (e = 0; e < 4; e = e + 1)
                result[e*16 +: 16] = {src0[e*16 +: 8], src0[e*16+8 +: 8]};
            3'd2: for (e = 0; e < 2; e = e + 1)
                result[e*32 +: 32] = {src0[e*32 +: 8], src0[e*32+8 +: 8],
                                      src0[e*32+16 +: 8], src0[e*32+24 +: 8]};
            default: result = {src0[7:0],   src0[15:8],  src0[23:16], src0[31:24],
                               src0[39:32], src0[47:40], src0[55:48], src0[63:56]};
            endcase
        end
        OP_ALU_VBREV: begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) begin
                br_tmp = bitrev_elem(src0[e*8 +: 8], sew);
                result[e*8 +: 8] = br_tmp[7:0];
            end
            3'd1: for (e = 0; e < 4; e = e + 1) begin
                br_tmp = bitrev_elem(src0[e*16 +: 16], sew);
                result[e*16 +: 16] = br_tmp[15:0];
            end
            3'd2: for (e = 0; e < 2; e = e + 1) begin
                br_tmp = bitrev_elem(src0[e*32 +: 32], sew);
                result[e*32 +: 32] = br_tmp[31:0];
            end
            default: begin
                br_tmp = bitrev_elem(src0, sew);
                result = br_tmp;
            end
            endcase
        end
        OP_ALU_VCLZ: begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1)
                result[e*8 +: 8] = {1'b0, clz_elem(src0[e*8 +: 8], sew)};
            3'd1: for (e = 0; e < 4; e = e + 1)
                result[e*16 +: 16] = {9'b0, clz_elem(src0[e*16 +: 16], sew)};
            3'd2: for (e = 0; e < 2; e = e + 1)
                result[e*32 +: 32] = {25'b0, clz_elem(src0[e*32 +: 32], sew)};
            default: result = {57'b0, clz_elem(src0, sew)};
            endcase
        end
        OP_ALU_VCTZ: begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1)
                result[e*8 +: 8] = {1'b0, ctz_elem(src0[e*8 +: 8], sew)};
            3'd1: for (e = 0; e < 4; e = e + 1)
                result[e*16 +: 16] = {9'b0, ctz_elem(src0[e*16 +: 16], sew)};
            3'd2: for (e = 0; e < 2; e = e + 1)
                result[e*32 +: 32] = {25'b0, ctz_elem(src0[e*32 +: 32], sew)};
            default: result = {57'b0, ctz_elem(src0, sew)};
            endcase
        end
        OP_ALU_VCPOPV: begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1)
                result[e*8 +: 8] = {1'b0, cpop_elem(src0[e*8 +: 8], sew)};
            3'd1: for (e = 0; e < 4; e = e + 1)
                result[e*16 +: 16] = {9'b0, cpop_elem(src0[e*16 +: 16], sew)};
            3'd2: for (e = 0; e < 2; e = e + 1)
                result[e*32 +: 32] = {25'b0, cpop_elem(src0[e*32 +: 32], sew)};
            default: result = {57'b0, cpop_elem(src0, sew)};
            endcase
        end
        // A whole-register copy transports vs2 unchanged beat by beat.
        OP_ALU_VMV1R, OP_ALU_VMV2R, OP_ALU_VMV4R, OP_ALU_VMV8R:
            result = src0;
        //--------------------------------------------------------------
        // merge / move
        //--------------------------------------------------------------
        OP_ALU_MERGE: begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1)
                result[e*8 +: 8] = mask[e] ? src1[e*8 +: 8] : src2[e*8 +: 8];
            3'd1: for (e = 0; e < 4; e = e + 1)
                result[e*16 +: 16] = mask[e] ? src1[e*16 +: 16] : src2[e*16 +: 16];
            3'd2: for (e = 0; e < 2; e = e + 1)
                result[e*32 +: 32] = mask[e] ? src1[e*32 +: 32] : src2[e*32 +: 32];
            default:
                result = mask[0] ? src1 : src2;
            endcase
        end
        OP_ALU_MV: result = src1;
        default: begin
            result   = 64'b0;
            cmp_mask = 8'b0;
        end
        endcase

        //------------------------------------------------------------------
        // carry/overflow flags for add/sub
        //------------------------------------------------------------------
        if ((op == OP_ALU_ADD) || (op == OP_ALU_SUB) ||
            (op == OP_ALU_RSUB) || is_adc || is_sbc) begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) begin
                carry[e] = add_cout[e];
                ovf[e]   = (op == OP_ALU_ADD)
                           ? ((add_a[e*8+7] == add_b[e*8+7]) &&
                              (add_sum[e*8+7] != add_a[e*8+7]))
                           : ((add_a[e*8+7] != add_b[e*8+7]) &&
                              (add_sum[e*8+7] != add_a[e*8+7]));
            end
            3'd1: for (e = 0; e < 4; e = e + 1) begin
                carry[e] = add_cout[e];
                ovf[e]   = (op == OP_ALU_ADD)
                           ? ((add_a[e*16+15] == add_b[e*16+15]) &&
                              (add_sum[e*16+15] != add_a[e*16+15]))
                           : ((add_a[e*16+15] != add_b[e*16+15]) &&
                              (add_sum[e*16+15] != add_a[e*16+15]));
            end
            3'd2: for (e = 0; e < 2; e = e + 1) begin
                carry[e] = add_cout[e];
                ovf[e]   = (op == OP_ALU_ADD)
                           ? ((add_a[e*32+31] == add_b[e*32+31]) &&
                              (add_sum[e*32+31] != add_a[e*32+31]))
                           : ((add_a[e*32+31] != add_b[e*32+31]) &&
                              (add_sum[e*32+31] != add_a[e*32+31]));
            end
            default: begin
                carry[0] = add_cout[0];
                ovf[0]   = (op == OP_ALU_ADD)
                           ? ((add_a[63] == add_b[63]) && (add_sum[63] != add_a[63]))
                           : ((add_a[63] != add_b[63]) && (add_sum[63] != add_a[63]));
            end
            endcase
        end

        //------------------------------------------------------------------
        // source validity / byte enable envelope.  Bytes that are not
        // enabled preserve the architectural merge value.
        //------------------------------------------------------------------
        for (b = 0; b < 8; b = b + 1) begin
            if (!(byte_en[b] && src0_vld[b] && src1_vld[b] && src2_vld[b]))
                result[b*8 +: 8] = src2[b*8 +: 8];
        end
        //------------------------------------------------------------------
        // Saturation is a *committed* fact, so it follows the same element
        // validity as the writeback: an element that is masked off, in the
        // tail, or below vstart is not written and must not raise vxsat
        // either.  Measured on spike, vxsat cleared before each run:
        //
        //   vsaddu, saturating element active        vxsat = 1
        //   same element masked off (v0.t, v0 = 0)   vxsat = 0
        //   same element in the tail (vl = 8, e8)    vxsat = 0
        //
        // The element's first byte carries its validity; the byte merge above
        // is per byte, this is per element.
        //------------------------------------------------------------------
        for (e = 0; e < 8; e = e + 1) begin
            b = (sew == 3'd0) ? e : (sew == 3'd1) ? 2*e : (sew == 3'd2) ? 4*e : 0;
            if (!(byte_en[b] && src0_vld[b] && src1_vld[b] && src2_vld[b]))
                sat_v[e] = 1'b0;
        end
        sat = |sat_v;
    end

endmodule
