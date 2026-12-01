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
    input  [5:0]  op,           // 6 bits: the ALU block ends at 28, the MDU at 32..43
    input  [63:0] src0,
    input  [63:0] src1,
    input  [63:0] src2,         // vd: merge/accumulator input
    input  [63:0] slide_src,    // neighbor element for slide1up/down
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
    integer e, b, k;
    reg [7:0]  q0_e;            // Q[0] per element, for RNE and ROD
    reg [7:0]  inc_e;           // decide +1 per element, not a 64-bit vector
    reg        lt_e;
    reg        sat_e;           // this element left its range

    wire [63:0] shift_result;
    wire [63:0] shift_src;
    wire [63:0] add_sum;
    wire [7:0]  add_cout;
    wire [7:0]  elem_lsb = (sew == 3'd0) ? 8'hff :
                           (sew == 3'd1) ? 8'h0f :
                           (sew == 3'd2) ? 8'h03 : 8'h01;
    wire        is_sub  = (op == `RVV_ALU_SUB);
    // saturating add/sub read the adder as an adder or a subtractor and then
    // clamp, so they join add_sub below rather than the compare group
    wire        is_sat_u = (op == `RVV_ALU_SADDU) || (op == `RVV_ALU_SSUBU);
    wire        is_sat_s = (op == `RVV_ALU_SADD)  || (op == `RVV_ALU_SSUB);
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
    wire        is_ssrl = (op == `RVV_ALU_SSRL);
    wire        is_ssra = (op == `RVV_ALU_SSRA);
    wire        is_ssr  = is_ssrl || is_ssra;
    wire        is_avg_u   = (op == `RVV_ALU_VAADDU) || (op == `RVV_ALU_VASUBU);
    wire        is_avg_s   = (op == `RVV_ALU_VAADD)  || (op == `RVV_ALU_VASUB);
    wire        is_avg_sub = (op == `RVV_ALU_VASUBU) || (op == `RVV_ALU_VASUB);
    wire        is_avg     = is_avg_u || is_avg_s;
    // Every op that reads the adder as a *subtractor*: the min/max select, the
    // two less-than compares, and the six mask compares added on top of them.
    // Missing one of these silently makes that op compare src0 + src1 instead
    // of src0 - src1, which is why the directed cases below exist.
    wire        is_cmp  = (op == `RVV_ALU_SLT)  || (op == `RVV_ALU_SLTU) ||
                          (op == `RVV_ALU_MIN)  || (op == `RVV_ALU_MAX)  ||
                          (op == `RVV_ALU_MINU) || (op == `RVV_ALU_MAXU) ||
                          (op >= `RVV_ALU_SEQ && op <= `RVV_ALU_SGTU);
    // vrsub.vx/vi is x[rs1] - vs2, so the arithmetic operands swap.  The swap
    // lives on the adder inputs so the carry/overflow logic below stays one
    // statement per case instead of a second copy with the operands exchanged.
    wire        is_rsub  = (op == `RVV_ALU_RSUB);
    wire        add_sub  = is_sub || is_cmp || is_rsub || is_avg_sub ||
                           (op == `RVV_ALU_SSUBU) || (op == `RVV_ALU_SSUB);
    wire [7:0]  add_seed = add_sub ? elem_lsb : 8'b0;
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
    wire [4:0] sh_op = is_ssrl ? `RVV_ALU_SRL :
                       is_ssra ? `RVV_ALU_SRA : op[4:0];
    wire [7:0] sh_guard, sh_sticky;
    wire       round_vld = (round_en &&
                            ((op == `RVV_ALU_SRL) || (op == `RVV_ALU_SRA)))
                           || is_ssr;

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
        `RVV_ALU_ADD: begin
            result = add_sum;
        end
        `RVV_ALU_SUB: begin
            result = add_sum;
        end
        `RVV_ALU_RSUB: begin
            result = add_sum;
        end
        //--------------------------------------------------------------
        // bitwise
        //--------------------------------------------------------------
        `RVV_ALU_AND: result = src0 & src1;
        `RVV_ALU_OR:  result = src0 | src1;
        `RVV_ALU_XOR: result = src0 ^ src1;
        //--------------------------------------------------------------
        // shifts: the amount is the low bits of each element
        //--------------------------------------------------------------
        // Rounding only applies to the right shifts; the increment is a
        // post-shift add, so the rounded value comes from u_round.
        `RVV_ALU_SRL, `RVV_ALU_SRA:
            result = round_vld ? round_result : shift_result;
        `RVV_ALU_SLL, `RVV_ALU_ROL, `RVV_ALU_ROR,
        `RVV_ALU_BSLL, `RVV_ALU_BSRL,
        `RVV_ALU_SLIDE1UP, `RVV_ALU_SLIDE1DOWN:
            result = shift_result;
        //--------------------------------------------------------------
        // compares: use the subtractor's carry/sign
        //--------------------------------------------------------------
        `RVV_ALU_SLT: begin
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
        `RVV_ALU_SLTU: begin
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
        `RVV_ALU_SEQ: begin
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
        `RVV_ALU_SNE: begin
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
        `RVV_ALU_SLE, `RVV_ALU_SLEU, `RVV_ALU_SGT, `RVV_ALU_SGTU: begin
            // le = lt | eq, gt = !le; the signed/unsigned choice is the same
            // one SLT and SLTU make.
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) begin
                if ((op == `RVV_ALU_SLE) || (op == `RVV_ALU_SGT))
                    lt_e = (src0[e*8+7] ^ src1[e*8+7]) ? src0[e*8+7]
                                                       : add_sum[e*8+7];
                else
                    lt_e = ~add_cout[e];
                cmp_mask[e] = ((op == `RVV_ALU_SGT) || (op == `RVV_ALU_SGTU))
                              ? ~(lt_e | (add_sum[e*8 +: 8] == 8'b0))
                              :  (lt_e | (add_sum[e*8 +: 8] == 8'b0));
            end
            3'd1: for (e = 0; e < 4; e = e + 1) begin
                if ((op == `RVV_ALU_SLE) || (op == `RVV_ALU_SGT))
                    lt_e = (src0[e*16+15] ^ src1[e*16+15]) ? src0[e*16+15]
                                                           : add_sum[e*16+15];
                else
                    lt_e = ~add_cout[e];
                cmp_mask[e] = ((op == `RVV_ALU_SGT) || (op == `RVV_ALU_SGTU))
                              ? ~(lt_e | (add_sum[e*16 +: 16] == 16'b0))
                              :  (lt_e | (add_sum[e*16 +: 16] == 16'b0));
            end
            3'd2: for (e = 0; e < 2; e = e + 1) begin
                if ((op == `RVV_ALU_SLE) || (op == `RVV_ALU_SGT))
                    lt_e = (src0[e*32+31] ^ src1[e*32+31]) ? src0[e*32+31]
                                                           : add_sum[e*32+31];
                else
                    lt_e = ~add_cout[e];
                cmp_mask[e] = ((op == `RVV_ALU_SGT) || (op == `RVV_ALU_SGTU))
                              ? ~(lt_e | (add_sum[e*32 +: 32] == 32'b0))
                              :  (lt_e | (add_sum[e*32 +: 32] == 32'b0));
            end
            default: begin
                if ((op == `RVV_ALU_SLE) || (op == `RVV_ALU_SGT))
                    lt_e = (src0[63] ^ src1[63]) ? src0[63] : add_sum[63];
                else
                    lt_e = ~add_cout[0];
                cmp_mask[0] = ((op == `RVV_ALU_SGT) || (op == `RVV_ALU_SGTU))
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
        `RVV_ALU_SADDU, `RVV_ALU_SADD, `RVV_ALU_SSUBU, `RVV_ALU_SSUB: begin
            result = add_sum;
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) begin
                if (is_sat_u)
                    sat_e = (op == `RVV_ALU_SADDU) ? add_cout[e] : ~add_cout[e];
                else
                    sat_e = (op == `RVV_ALU_SADD)
                            ? ((add_a[e*8+7] == add_b[e*8+7]) &&
                               (add_sum[e*8+7] != add_a[e*8+7]))
                            : ((add_a[e*8+7] != add_b[e*8+7]) &&
                               (add_sum[e*8+7] != add_a[e*8+7]));
                sat_v[e] = sat_e;
                if (sat_e) begin
                    if (op == `RVV_ALU_SADDU)       result[e*8 +: 8] = 8'hff;
                    else if (op == `RVV_ALU_SSUBU)  result[e*8 +: 8] = 8'h00;
                    else result[e*8 +: 8] = add_a[e*8+7] ? 8'h80 : 8'h7f;
                end
            end
            3'd1: for (e = 0; e < 4; e = e + 1) begin
                if (is_sat_u)
                    sat_e = (op == `RVV_ALU_SADDU) ? add_cout[e] : ~add_cout[e];
                else
                    sat_e = (op == `RVV_ALU_SADD)
                            ? ((add_a[e*16+15] == add_b[e*16+15]) &&
                               (add_sum[e*16+15] != add_a[e*16+15]))
                            : ((add_a[e*16+15] != add_b[e*16+15]) &&
                               (add_sum[e*16+15] != add_a[e*16+15]));
                sat_v[e] = sat_e;
                if (sat_e) begin
                    if (op == `RVV_ALU_SADDU)       result[e*16 +: 16] = 16'hffff;
                    else if (op == `RVV_ALU_SSUBU)  result[e*16 +: 16] = 16'h0000;
                    else result[e*16 +: 16] = add_a[e*16+15] ? 16'h8000 : 16'h7fff;
                end
            end
            3'd2: for (e = 0; e < 2; e = e + 1) begin
                if (is_sat_u)
                    sat_e = (op == `RVV_ALU_SADDU) ? add_cout[e] : ~add_cout[e];
                else
                    sat_e = (op == `RVV_ALU_SADD)
                            ? ((add_a[e*32+31] == add_b[e*32+31]) &&
                               (add_sum[e*32+31] != add_a[e*32+31]))
                            : ((add_a[e*32+31] != add_b[e*32+31]) &&
                               (add_sum[e*32+31] != add_a[e*32+31]));
                sat_v[e] = sat_e;
                if (sat_e) begin
                    if (op == `RVV_ALU_SADDU)       result[e*32 +: 32] = 32'hffff_ffff;
                    else if (op == `RVV_ALU_SSUBU)  result[e*32 +: 32] = 32'h0000_0000;
                    else result[e*32 +: 32] = add_a[e*32+31] ? 32'h8000_0000
                                                             : 32'h7fff_ffff;
                end
            end
            default: begin
                if (is_sat_u)
                    sat_e = (op == `RVV_ALU_SADDU) ? add_cout[0] : ~add_cout[0];
                else
                    sat_e = (op == `RVV_ALU_SADD)
                            ? ((add_a[63] == add_b[63]) && (add_sum[63] != add_a[63]))
                            : ((add_a[63] != add_b[63]) && (add_sum[63] != add_a[63]));
                sat_v[0] = sat_e;
                if (sat_e) begin
                    if (op == `RVV_ALU_SADDU)
                        result = 64'hffff_ffff_ffff_ffff;
                    else if (op == `RVV_ALU_SSUBU)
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
        `RVV_ALU_SSRL, `RVV_ALU_SSRA: begin
            // rounded, and wrapped if the increment carried out; no clamp, so
            // no vxsat
            result = round_result;
        end
        //--------------------------------------------------------------
        // fixed-point averaging: (a +/- b) >> 1, rounded, no clamp
        //--------------------------------------------------------------
        `RVV_ALU_VAADDU, `RVV_ALU_VAADD, `RVV_ALU_VASUBU, `RVV_ALU_VASUB: begin
            result = avg_result;
        end
        //--------------------------------------------------------------
        // min / max, selected by the same subtractor comparison
        //--------------------------------------------------------------
        `RVV_ALU_MIN, `RVV_ALU_MAX, `RVV_ALU_MINU, `RVV_ALU_MAXU: begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) begin
                if ((op == `RVV_ALU_MIN) || (op == `RVV_ALU_MAX))
                    lt_e = (src0[e*8+7] ^ src1[e*8+7]) ? src0[e*8+7]
                                                       : add_sum[e*8+7];
                else
                    lt_e = ~add_cout[e];
                result[e*8 +: 8] = (lt_e == ((op == `RVV_ALU_MIN) ||
                                             (op == `RVV_ALU_MINU)))
                                    ? src0[e*8 +: 8] : src1[e*8 +: 8];
            end
            3'd1: for (e = 0; e < 4; e = e + 1) begin
                if ((op == `RVV_ALU_MIN) || (op == `RVV_ALU_MAX))
                    lt_e = (src0[e*16+15] ^ src1[e*16+15]) ? src0[e*16+15]
                                                           : add_sum[e*16+15];
                else
                    lt_e = ~add_cout[e];
                result[e*16 +: 16] = (lt_e == ((op == `RVV_ALU_MIN) ||
                                               (op == `RVV_ALU_MINU)))
                                      ? src0[e*16 +: 16] : src1[e*16 +: 16];
            end
            3'd2: for (e = 0; e < 2; e = e + 1) begin
                if ((op == `RVV_ALU_MIN) || (op == `RVV_ALU_MAX))
                    lt_e = (src0[e*32+31] ^ src1[e*32+31]) ? src0[e*32+31]
                                                           : add_sum[e*32+31];
                else
                    lt_e = ~add_cout[e];
                result[e*32 +: 32] = (lt_e == ((op == `RVV_ALU_MIN) ||
                                               (op == `RVV_ALU_MINU)))
                                      ? src0[e*32 +: 32] : src1[e*32 +: 32];
            end
            default: begin
                lt_e = (src0[63] ^ src1[63]) ? src0[63] : add_sum[63];
                if ((op == `RVV_ALU_MINU) || (op == `RVV_ALU_MAXU))
                    lt_e = ~add_cout[0];
                result = (lt_e == ((op == `RVV_ALU_MIN) ||
                                   (op == `RVV_ALU_MINU)))
                         ? src0 : src1;
            end
            endcase
        end
        //--------------------------------------------------------------
        // merge / move
        //--------------------------------------------------------------
        `RVV_ALU_MERGE: begin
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
        `RVV_ALU_MV: result = src1;
        default: begin
            result   = 64'b0;
            cmp_mask = 8'b0;
        end
        endcase

        //------------------------------------------------------------------
        // carry/overflow flags for add/sub
        //------------------------------------------------------------------
        if ((op == `RVV_ALU_ADD) || (op == `RVV_ALU_SUB) ||
            (op == `RVV_ALU_RSUB)) begin
            case (sew)
            3'd0: for (e = 0; e < 8; e = e + 1) begin
                carry[e] = add_cout[e];
                ovf[e]   = (op == `RVV_ALU_ADD)
                           ? ((add_a[e*8+7] == add_b[e*8+7]) &&
                              (add_sum[e*8+7] != add_a[e*8+7]))
                           : ((add_a[e*8+7] != add_b[e*8+7]) &&
                              (add_sum[e*8+7] != add_a[e*8+7]));
            end
            3'd1: for (e = 0; e < 4; e = e + 1) begin
                carry[e] = add_cout[e];
                ovf[e]   = (op == `RVV_ALU_ADD)
                           ? ((add_a[e*16+15] == add_b[e*16+15]) &&
                              (add_sum[e*16+15] != add_a[e*16+15]))
                           : ((add_a[e*16+15] != add_b[e*16+15]) &&
                              (add_sum[e*16+15] != add_a[e*16+15]));
            end
            3'd2: for (e = 0; e < 2; e = e + 1) begin
                carry[e] = add_cout[e];
                ovf[e]   = (op == `RVV_ALU_ADD)
                           ? ((add_a[e*32+31] == add_b[e*32+31]) &&
                              (add_sum[e*32+31] != add_a[e*32+31]))
                           : ((add_a[e*32+31] != add_b[e*32+31]) &&
                              (add_sum[e*32+31] != add_a[e*32+31]));
            end
            default: begin
                carry[0] = add_cout[0];
                ovf[0]   = (op == `RVV_ALU_ADD)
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
