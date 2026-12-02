//======================================================================
// aq_lsu_vsew_dec.v -- element size decode for the LSU vector path
//
// The LSU carries the vector SEW as the two-bit field the dispatch payload
// has always had (`DIS_INT_VSEW`, filled from cp0_idu_vsew[1:0]).  For the
// four architecturally legal widths that encoding is injective -- 00 = 8,
// 01 = 16, 10 = 32, 11 = 64 bits -- so nothing has to be widened to name
// e64.  What has to exist is a decoder: the vector path in aq_lsu_ag has
// its whole size side hardwired (vsplit_access_size = 4'b0) and the two
// places that do decode sew by hand spell out BYTE/HALF/WORD only, which
// silently turns e64 into a zero-byte shift and an unaligned address.
//
// Everything here is a pure function of sew and the byte offset, so the
// whole space is exhaustively testable -- 4 SEWs x 8 offsets -- which is
// what tb_aq_lsu_vsew_dec does.
//======================================================================
module aq_lsu_vsew_dec(
    input  [1:0] sew,        // 0=e8, 1=e16, 2=e32, 3=e64
    input  [2:0] offset,     // byte offset of the access inside a doubleword
    input  [3:0] acc_cnt,    // element index already consumed in this beat
    input  [3:0] n_ele,      // elements this access carries (1 .. per_beat)
    output [3:0] elem_bytes, // 1, 2, 4, 8
    output [2:0] elem_l2,    // 0..3 = log2(elem_bytes)
    output [3:0] per_beat,   // elements in one 64-bit beat: 8, 4, 2, 1
    output [3:0] align_mask, // low bits of the address the element ignores
    output [7:0] elem_mask,  // byte-valid mask of one element at `offset`
    output [7:0] lane_mask,  // byte-valid mask of the n_ele elements at acc_cnt
    output [3:0] byte_shift  // `acc_cnt` elements expressed in bytes
);
    reg [3:0] bytes_r;
    reg [2:0] l2_r;
    reg [3:0] per_r;
    reg [3:0] amask_r;
    reg [7:0] emask_r;
    reg [3:0] shift_r;
    reg [7:0] emask_all;
    reg [7:0] lmask_r;
    integer   i;
    // 32-bit locals for the lane window: the loop index is an integer, so
    // anything compared against it has to be the same width, or every
    // comparison counts as a WIDTHEXPAND and the lint baseline moves.
    integer   n_i, b_i, sh_i, hi_i;

    always @(*) begin
        case (sew)
        2'd0: begin bytes_r = 4'd1; l2_r = 3'd0; per_r = 4'd8; amask_r = 4'd0; end
        2'd1: begin bytes_r = 4'd2; l2_r = 3'd1; per_r = 4'd4; amask_r = 4'd1; end
        2'd2: begin bytes_r = 4'd4; l2_r = 3'd2; per_r = 4'd2; amask_r = 4'd3; end
        default: begin
               bytes_r = 4'd8; l2_r = 3'd3; per_r = 4'd1; amask_r = 4'd7; end
        endcase

        // Byte-valid mask of one element, placed at the offset it starts on.
        // The offset the element actually starts at is the access offset with
        // its low log2(elem_bytes) bits cleared.
        emask_all = 8'hff;
        emask_r   = 8'h00;
        for (i = 0; i < 8; i = i + 1)
            if (i < bytes_r)
                emask_r = emask_r | (8'h01 << (({5'b0, offset} & ~{4'b0, amask_r})
                                              + {5'b0, i[2:0]}));

        // Elements are laid out from the element start, so a store offset is
        // the consumed element count scaled by the element size.
        shift_r = acc_cnt << ((sew == 2'd0) ? 3'd0 :
                              (sew == 2'd1) ? 3'd1 :
                              (sew == 2'd2) ? 3'd2 : 3'd3);

        // One access may carry several elements: the AG addresses a whole
        // doubleword beat and says which of its lanes this beat's elements
        // occupy.  `shift_r` is the first lane, n_ele * elem_bytes the width.
        // n_ele = 1 gives back elem_mask, so the element case is a special case
        // of this and not a second definition of it.
        n_i  = {28'b0, n_ele};
        b_i  = {28'b0, bytes_r};
        sh_i = {28'b0, shift_r};
        hi_i = sh_i + n_i * b_i;
        lmask_r = 8'h00;
        for (i = 0; i < 8; i = i + 1)
            if ((i >= sh_i) && (i < hi_i))
                lmask_r = lmask_r | (8'h01 << i);
    end

    assign elem_bytes = bytes_r;
    assign elem_l2    = l2_r;
    assign per_beat   = per_r;
    assign align_mask = amask_r;
    assign elem_mask  = emask_r;
    assign lane_mask  = lmask_r;
    assign byte_shift = shift_r;
endmodule
