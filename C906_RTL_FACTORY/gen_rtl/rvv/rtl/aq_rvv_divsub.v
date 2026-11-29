//======================================================================
// aq_rvv_divsub.v -- 72-bit segmented subtractor for the vector divider
//
// The 72 bits are partitioned by SEW into independent fields:
//   e8  : 8 x 9-bit    (8 data bits + 1 remainder/borrow bit)
//   e16 : 4 x 17-bit
//   e32 : 2 x 33-bit
//   e64 : 1 x 65-bit
// Each field subtracts with its own borrow; the borrow never crosses a
// field boundary.  ge[i] is "field i >= field i" (no borrow out).
//======================================================================
module aq_rvv_divsub(
    input  [71:0] a,
    input  [71:0] b,
    input  [2:0]  sew,
    output reg [71:0] diff,
    output reg [7:0]  ge
);
    integer i;
    reg borrow;

    always @(*) begin
        diff = 72'b0;
        ge   = 8'b0;
        case (sew)
        3'd0: for (i = 0; i < 8; i = i + 1) begin
            {borrow, diff[9*i +: 9]} = {1'b0, a[9*i +: 9]} - {1'b0, b[9*i +: 9]};
            ge[i] = ~borrow;
        end
        3'd1: for (i = 0; i < 4; i = i + 1) begin
            {borrow, diff[17*i +: 17]} = {1'b0, a[17*i +: 17]} - {1'b0, b[17*i +: 17]};
            ge[i] = ~borrow;
        end
        3'd2: for (i = 0; i < 2; i = i + 1) begin
            {borrow, diff[33*i +: 33]} = {1'b0, a[33*i +: 33]} - {1'b0, b[33*i +: 33]};
            ge[i] = ~borrow;
        end
        default: begin
            {borrow, diff[64:0]} = {1'b0, a[64:0]} - {1'b0, b[64:0]};
            ge[0] = ~borrow;
        end
        endcase
    end
endmodule
