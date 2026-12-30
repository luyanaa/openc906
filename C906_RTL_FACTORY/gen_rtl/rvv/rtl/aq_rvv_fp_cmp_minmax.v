//======================================================================
// aq_rvv_fp_cmp_minmax.v -- vector FP compare / min / max element op
//
// One combinational element operation for RVV FP compares and vfmin/vfmax.
// Operation codes: 0 EQ, 1 NE, 2 LT, 3 LE, 4 GT, 5 GE, 6 MIN, 7 MAX.
//
// IEEE/RVV semantics (matched against qemu-riscv64):
//   * vmfeq/vmfne are quiet comparisons: only sNaN sets NV; vmfne is true
//     when either operand is NaN (eq is false).
//   * vmflt/vmfle/vmfgt/vmfge are signaling comparisons: any NaN sets NV;
//     the result is false for unordered inputs.
//   * vfmin/vfmax return the non-NaN operand when one input is NaN, the
//     canonical positive qNaN when both are NaN, -0 wins min and +0 wins
//     max, and sNaN inputs set NV.
//======================================================================
module aq_rvv_fp_cmp_minmax #(
    parameter EXP_W  = 8,
    parameter FRAC_W = 23
)(
    input  [EXP_W+FRAC_W:0] a_fp,
    input  [EXP_W+FRAC_W:0] b_fp,
    input  [2:0]            op,
    output reg [EXP_W+FRAC_W:0] result,
    output reg              cmp,
    output reg [4:0]        fflags
);
    localparam integer EW = EXP_W + FRAC_W + 1;

    wire sa, sb;
    wire [EXP_W-1:0] ea, eb;
    wire [FRAC_W-1:0] fa, fb;
    wire [FRAC_W:0] ma, mb;
    wire [2:0] ca, cb;
    wire za, zsa, na, ia, qa;
    wire zb, zsb, nb, ib, qb;

    aq_rvv_fp_unpack #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) ua(
        .fp(a_fp), .sign(sa), .exp(ea), .frac(fa), .sig(ma), .cls(ca),
        .is_zero(za), .is_sub(zsa), .is_norm(na), .is_inf(ia), .is_nan(qa));
    aq_rvv_fp_unpack #(.EXP_W(EXP_W), .FRAC_W(FRAC_W)) ub(
        .fp(b_fp), .sign(sb), .exp(eb), .frac(fb), .sig(mb), .cls(cb),
        .is_zero(zb), .is_sub(zsb), .is_norm(nb), .is_inf(ib), .is_nan(qb));

    wire sna = qa & ~fa[FRAC_W-1];
    wire snb = qb & ~fb[FRAC_W-1];
    wire unordered = qa | qb;
    wire both_zero = za & zb;

    // Magnitude comparison is valid for all non-NaN classes including
    // subnormals and infinity because exponent+fraction is monotonic.
    wire mag_lt_ab = ({ea, fa} < {eb, fb});
    wire mag_gt_ab = ({ea, fa} > {eb, fb});
    wire same_repr = (sa == sb) & (ea == eb) & (fa == fb);
    wire eq_raw = !unordered &
                  (both_zero | same_repr);
    wire lt_raw = !unordered & !both_zero &
                  ((sa != sb) ? sa :
                   (sa ? mag_gt_ab : mag_lt_ab));
    wire gt_raw = !unordered & !both_zero &
                  ((sa != sb) ? sb :
                   (sa ? mag_lt_ab : mag_gt_ab));
    wire le_raw = lt_raw | eq_raw;
    wire ge_raw = gt_raw | eq_raw;
    wire ne_raw = !eq_raw;

    wire [EW-1:0] qnan = {1'b0, {EXP_W{1'b1}}, 1'b1,
                          {(FRAC_W-1){1'b0}}};
    reg choose_a;

    always @(*) begin
        result = {EW{1'b0}};
        cmp = 1'b0;
        fflags = 5'b0;
        choose_a = 1'b0;
        case (op)
        3'd0: cmp = eq_raw;
        3'd1: cmp = ne_raw;
        3'd2: cmp = lt_raw;
        3'd3: cmp = le_raw;
        3'd4: cmp = gt_raw;
        3'd5: cmp = ge_raw;
        3'd6: begin
            if (qa && qb) result = qnan;
            else if (qa) result = b_fp;
            else if (qb) result = a_fp;
            else begin
                choose_a = lt_raw | (eq_raw & sa);
                result = choose_a ? a_fp : b_fp;
            end
        end
        default: begin  // 7 = MAX
            if (qa && qb) result = qnan;
            else if (qa) result = b_fp;
            else if (qb) result = a_fp;
            else begin
                choose_a = gt_raw | (eq_raw & sb);
                result = choose_a ? a_fp : b_fp;
            end
        end
        endcase

        // vfmin/vfmax: only sNaN raises NV.
        // vmfeq/vmfne: only sNaN raises NV.
        // vmflt/vmfle/vmfgt/vmfge: every NaN raises NV.
        if (op == 3'd2 || op == 3'd3 || op == 3'd4 || op == 3'd5)
            fflags = {unordered, 4'b0};
        else
            fflags = {(sna | snb), 4'b0};
    end
endmodule
