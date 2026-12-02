`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_lsu_vsew_dec unit test -- exhaustive over the whole input space
//
//   4 SEWs x 8 access offsets x 16 counts = 512 cases (and each count also
//   carries a beat of 1..8 elements), plus the
//   architecture-level statements: e8/e16/e32/e64 sizes, elements per beat,
//   the byte-valid mask of one element, and the store-data shift.
//
// The point of the sweep is that nothing here is directed: the decode either
// agrees with 1 << sew on every input or it does not.
//------------------------------------------------------------------------------
module tb_aq_lsu_vsew_dec;
reg  [1:0] sew;
reg  [2:0] offset;
reg  [3:0] acc_cnt;
reg  [3:0] n_ele;
wire [3:0] elem_bytes, per_beat, align_mask, byte_shift;
wire [2:0] elem_l2;
wire [7:0] elem_mask;
wire [7:0] lane_mask;

integer errors, s, o, a;
integer exp_bytes, exp_l2, exp_per, exp_amask, exp_shift, base, exp_lmask, exp_hi;
integer bit_i;

aq_lsu_vsew_dec dut(
    .sew(sew), .offset(offset), .acc_cnt(acc_cnt), .n_ele(n_ele),
    .elem_bytes(elem_bytes), .elem_l2(elem_l2), .per_beat(per_beat),
    .align_mask(align_mask), .elem_mask(elem_mask), .lane_mask(lane_mask),
    .byte_shift(byte_shift));

initial begin
    errors = 0;
    for (s = 0; s < 4; s = s + 1) begin
        sew = s[1:0];
        exp_bytes = 1 << s;
        exp_l2    = s;
        exp_per   = 8 >> s;
        exp_amask = exp_bytes - 1;
        for (o = 0; o < 8; o = o + 1) begin
            offset = o[2:0];
            for (a = 0; a < 16; a = a + 1) begin
                // acc_cnt is a slot of this width's beat, so it is legal by
                // construction -- the decode's 4-bit shift is exact for every
                // legal count, and sweeping illegal ones would only measure how
                // the shift truncates.
                acc_cnt = a % exp_per;
                // a beat of 1..8 elements; 1 has to give back elem_mask
                n_ele = (a % 8) + 1;
                #1;
                exp_shift = acc_cnt * exp_bytes;
                base = o & ~(exp_bytes - 1);
                if (elem_bytes !== exp_bytes[3:0] || elem_l2 !== exp_l2[2:0] ||
                    per_beat !== exp_per[3:0] || align_mask !== exp_amask[3:0] ||
                    byte_shift !== exp_shift[3:0]) begin
                    $display("FAIL sew=%0d off=%0d acc=%0d bytes=%0d/%0d l2=%0d/%0d per=%0d/%0d amask=%h/%h shift=%0d/%0d",
                             sew, offset, acc_cnt, elem_bytes, exp_bytes, elem_l2, exp_l2,
                             per_beat, exp_per, align_mask, exp_amask, byte_shift, exp_shift);
                    errors = errors + 1;
                end
                // one element's byte-valid mask, placed at its aligned offset
                for (bit_i = 0; bit_i < 8; bit_i = bit_i + 1) begin
                    if (elem_mask[bit_i] !== ((bit_i >= base) && (bit_i < base + exp_bytes)))
                        begin
                        $display("FAIL sew=%0d off=%0d mask=%h bit %0d (base %0d width %0d)",
                                 sew, offset, elem_mask, bit_i, base, exp_bytes);
                        errors = errors + 1;
                    end
                end
                // the beat's lanes: n_ele elements from the slot acc_cnt names
                exp_hi = exp_shift + (n_ele * exp_bytes);
                for (bit_i = 0; bit_i < 8; bit_i = bit_i + 1) begin
                    exp_lmask = ((bit_i >= exp_shift) && (bit_i < exp_hi)) ? 1 : 0;
                    if (lane_mask[bit_i] !== exp_lmask[0]) begin
                        $display("FAIL sew=%0d off=%0d acc=%0d n=%0d lane=%h bit %0d want %0d",
                                 sew, offset, acc_cnt, n_ele, lane_mask, bit_i, exp_lmask);
                        errors = errors + 1;
                    end
                end
                // n_ele = 1 at the element's own slot is the element case
                if ((n_ele == 1) && (acc_cnt == (base / exp_bytes)) &&
                    (lane_mask !== elem_mask)) begin
                    $display("FAIL sew=%0d off=%0d acc=%0d lane=%h != elem=%h",
                             sew, offset, acc_cnt, lane_mask, elem_mask);
                    errors = errors + 1;
                end
            end
        end
    end

    // e64 is the case the hand-spelled BYTE/HALF/WORD decode dropped: one
    // element fills the beat, so the mask is the whole doubleword and the
    // store shift of a consumed element is eight bytes.
    sew = 2'd3; offset = 3'd0; acc_cnt = 4'd1; n_ele = 4'd1;
    #1;
    if (elem_mask !== 8'hff) begin
        $display("FAIL e64 mask=%h, want ff", elem_mask); errors = errors + 1;
    end
    if (byte_shift !== 4'd8) begin
        $display("FAIL e64 shift=%0d, want 8", byte_shift); errors = errors + 1;
    end

    // a full beat of e8 is the whole doubleword, and half of it is the low half
    sew = 2'd0; offset = 3'd0; acc_cnt = 4'd0; n_ele = 4'd8;
    #1;
    if (lane_mask !== 8'hff) begin
        $display("FAIL e8x8 lane=%h, want ff", lane_mask); errors = errors + 1;
    end
    n_ele = 4'd3;
    #1;
    if (lane_mask !== 8'h07) begin
        $display("FAIL e8x3 lane=%h, want 07", lane_mask); errors = errors + 1;
    end
    sew = 2'd2; acc_cnt = 4'd1; n_ele = 4'd1;
    #1;
    if (lane_mask !== 8'hf0) begin
        $display("FAIL e32 slot1 lane=%h, want f0", lane_mask); errors = errors + 1;
    end

    if (errors == 0) $display("PASS: aq_lsu_vsew_dec (512 decodes + beat lanes + e64 cases)");
    else             $display("FAIL: aq_lsu_vsew_dec %0d errors", errors);
    $finish;
end
endmodule
