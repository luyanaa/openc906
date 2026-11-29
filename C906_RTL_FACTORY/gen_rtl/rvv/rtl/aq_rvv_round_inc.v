//======================================================================
// aq_rvv_round_inc.v -- P2v-2 shared rounding incrementer
//
// The increment decision is shared between IEEE FP rounding and the RVV
// fixed-point vxrm modes; the actual +1 is performed by the P2a shared
// 64-bit adder (aq_rvv_adder64), not a separate incrementer.
//
// FP rm: 000 RNE, 001 RTZ, 010 RDN, 011 RUP, 100 RMM.
// fixed vxrm: 00 rnu, 01 rne, 10 rdn, 11 rod (force result LSB).
// The caller supplies guard/round/sticky and the pre-round LSB/inexact
// bits from significand alignment/normalization.
//======================================================================
module aq_rvv_round_inc(
    input  [63:0] sig,
    input         sign,
    input         guard,
    input         round_bit,
    input         sticky,
    input         lsb,
    input         is_fp,
    input  [2:0]  rm,
    input  [1:0]  vxrm,
    output reg    inc,
    output [63:0] rounded,
    output        carry,
    output        inexact,
    output        rod_set
);
    always @(*) begin
        if (is_fp) begin
            case (rm)
            3'b000: inc = guard & (round_bit | sticky | lsb); // RNE
            3'b001: inc = 1'b0;                               // RTZ
            3'b010: inc = sign & (guard | round_bit | sticky);// RDN
            3'b011: inc = (~sign) & (guard | round_bit | sticky); // RUP
            3'b100: inc = guard;                              // RMM
            default: inc = 1'b0;
            endcase
        end
        else begin
            case (vxrm)
            2'b00: inc = guard;                               // rnu
            2'b01: inc = guard & (sticky | lsb);              // rne
            2'b10: inc = 1'b0;                                // rdn
            default: inc = 1'b0;                              // rod
            endcase
        end
    end

    assign inexact = guard | round_bit | sticky;
    assign rod_set = (!is_fp) && (vxrm == 2'b11) && inexact;

    wire [63:0] add_b = {63'b0, inc};
    wire [63:0] add_sum;
    wire [7:0]  add_elem, add_slice;
    aq_rvv_adder64 u_adder(
        .a(sig), .b(add_b), .sew(3'd3), .sub(1'b0), .seed(8'b0),
        .sum(add_sum), .elem_cout(add_elem), .slice_cout(add_slice));

    assign rounded = add_sum | {63'b0, rod_set};
    assign carry   = add_slice[7];
endmodule
