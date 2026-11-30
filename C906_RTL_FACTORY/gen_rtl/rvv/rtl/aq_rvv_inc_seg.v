//======================================================================
// aq_rvv_inc_seg.v -- segmented conditional incrementer
//
// The fixed-point rounding datapath adds at most one per element:
//
//   R = Q + inc,   inc in {0,1} per element
//
// so the second 64-bit aq_rvv_adder64 that used to sit in the lane was
// paying full carry-lookahead and element-seed cost for a +1.
//
// +1 is a prefix-AND problem, not an add problem.  Adding one flips the run
// of trailing ones plus the first zero and touches nothing else:
//
//   p[i]   = AND of a[j] for j in [element_start(i), i)
//   sum[i] = a[i] ^ (inc[element(i)] & p[i])
//
// No carry can cross an element boundary because the propagate chain
// restarts there, which is the same partition property the adder had.
//
// The element masks are vectors rather than four unrolled copies:
// start_mask marks the LSB of each element and inc_vec expands the
// per-element increment bit over its element, so one 64-bit loop covers
// every SEW.
//======================================================================
module aq_rvv_inc_seg(
    input  [2:0]  sew,       // 0=e8, 1=e16, 2=e32, 3=e64
    input  [63:0] a,
    input  [7:0]  inc,       // one increment bit per element
    output [63:0] sum
);
    reg [63:0] start_mask;
    reg [63:0] inc_vec;
    reg [63:0] p_excl;
    reg        p;
    integer    i, e;

    always @(*) begin
        start_mask = 64'b0;
        inc_vec    = 64'b0;
        case (sew)
        3'd0: for (e = 0; e < 8; e = e + 1) begin
            start_mask[e*8]     = 1'b1;
            inc_vec[e*8 +: 8]   = {8{inc[e]}};
        end
        3'd1: for (e = 0; e < 4; e = e + 1) begin
            start_mask[e*16]    = 1'b1;
            inc_vec[e*16 +: 16] = {16{inc[e]}};
        end
        3'd2: for (e = 0; e < 2; e = e + 1) begin
            start_mask[e*32]    = 1'b1;
            inc_vec[e*32 +: 32] = {32{inc[e]}};
        end
        default: begin
            start_mask[0] = 1'b1;
            inc_vec       = {64{inc[0]}};
        end
        endcase
    end

    always @(*) begin
        p = 1'b1;
        for (i = 0; i < 64; i = i + 1) begin
            // The first bit of an element propagates without condition; the
            // incoming chain belongs to the element below it.
            p_excl[i] = p | start_mask[i];
            // An element boundary restarts the carry-propagate chain here,
            // so the prefix never crosses an element: (p | start) & a makes
            // the first bit of an element contribute only itself.
            p = (p | start_mask[i]) & a[i];
        end
    end

    assign sum = a ^ (inc_vec & p_excl);
endmodule
