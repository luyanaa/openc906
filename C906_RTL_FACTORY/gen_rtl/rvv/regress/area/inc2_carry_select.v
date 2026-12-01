//======================================================================
// aq_rvv_inc_seg.v -- segmented conditional incrementer (carry-select)
//
//   R = Q + inc,   inc in {0,1} per element
//
// +1 flips the run of trailing ones below the first zero and nothing else, so
//
//   p[i] = AND of a[j] for j in [element_start(i), i)
//
// restarting at every element boundary, because a carry may not cross one.
//
// The chain is cut into eight-bit groups with a carry-select: each group
// evaluates its chain twice, once assuming the lower groups propagate into it
// and once assuming they do not, and the real choice is made by a select.  The
// deep chain is then only the eight group select signals; within a group it is
// seven links, and the two evaluations run in parallel.
//======================================================================
module aq_rvv_inc_seg(
    input  [2:0]  sew,
    input  [63:0] a,
    input  [7:0]  inc,
    output [63:0] sum
);
    reg [63:0] start_mask;
    reg [63:0] inc_vec;
    reg [63:0] q0, q1;      // group chain with pin = 0 and pin = 1
    reg [7:0]  pin;         // does the chain below reach this group
    reg [63:0] p_excl;
    integer    i, e, g;
    reg        pn;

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
        for (g = 0; g < 8; g = g + 1) begin
            q0[g*8] = start_mask[g*8] ? 1'b1 : 1'b0;   // pin = 0
            q1[g*8] = 1'b1;                            // pin = 1
            for (i = 1; i < 8; i = i + 1) begin
                q0[g*8 + i] = start_mask[g*8 + i] ? 1'b1
                                                  : (q0[g*8 + i - 1] & a[g*8 + i - 1]);
                q1[g*8 + i] = start_mask[g*8 + i] ? 1'b1
                                                  : (q1[g*8 + i - 1] & a[g*8 + i - 1]);
            end
        end

        pin[0] = 1'b0;
        for (g = 1; g < 8; g = g + 1) begin
            pn = pin[g-1] ? q1[g*8 - 1] : q0[g*8 - 1];
            pin[g] = pn & a[g*8 - 1];
        end

        for (i = 0; i < 64; i = i + 1)
            p_excl[i] = pin[i/8] ? q1[i] : q0[i];
    end

    assign sum = a ^ (inc_vec & p_excl);
endmodule
