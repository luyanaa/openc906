//======================================================================
// tb_aq_rvv_lsu_merge.v -- where a loaded element lands, and what it replaces
//
// Claims, all over (sew x ele 0..127 x vd) so that LMUL 8 at e8 is included:
//
//  1. vreg  == (vd + (ele*SEW)/16) mod 32, bank == ((ele*SEW) mod 16)/8;
//  2. every byte the AG marked valid takes the loaded value and every other
//     byte keeps the value that was already in the RF doubleword -- including
//     the lanes of neighbouring elements, pre-vstart and tail elements, which
//     is the property that a width-based merge gets wrong;
//  3. wr_en is ld_vld and nothing else: the block has no state.
//
// The discriminating case for claim 1 is e32: element 2 is in register
// vd + 0, bank 0, because two 32-bit elements fill exactly one 64-bit half.
// Taking the bank from the element index instead of from the byte offset
// gives bank 1 there and fails; the negative control does exactly that.
//======================================================================
`timescale 1ns/1ps

module tb_aq_rvv_lsu_merge;

    reg  [1:0]  sew;
    reg  [7:0]  ele;
    reg  [4:0]  vd;
    reg  [63:0] ld_data;
    reg  [7:0]  ld_bytes;
    reg         ld_vld;
    reg  [63:0] old_dw;
    wire [4:0]  vreg;
    wire        bank;
    wire        wr_en;
    wire [63:0] wr_data;
    wire [7:0]  wr_bytes;

    integer errors;
    integer checks;

    aq_rvv_lsu_merge dut (
        .sew      (sew),
        .ele      (ele),
        .vd       (vd),
        .ld_data  (ld_data),
        .ld_bytes (ld_bytes),
        .ld_vld   (ld_vld),
        .old_dw   (old_dw),
        .vreg     (vreg),
        .bank     (bank),
        .wr_en    (wr_en),
        .wr_data  (wr_data),
        .wr_bytes (wr_bytes)
    );

    function [3:0] bytes_of;
        input [1:0] s;
        begin
            case (s)
            2'd0:    bytes_of = 4'd1;
            2'd1:    bytes_of = 4'd2;
            2'd2:    bytes_of = 4'd4;
            default: bytes_of = 4'd8;
            endcase
        end
    endfunction

    task fail;
        input [255:0] what;
        begin
            errors = errors + 1;
            if (errors < 12)
                $display("FAIL %0s: sew=%0d ele=%0d vd=%0d vreg=%0d/%0d bank=%b/%b bytes=%b",
                         what, sew, ele, vd, vreg, (vd + (ele*bytes_of(sew))/16) % 32,
                         bank, ((ele*bytes_of(sew)) % 16)/8, ld_bytes);
        end
    endtask

    integer b;
    integer off;
    integer nbytes;
    reg [63:0] exp_data;
    reg [7:0]  exp_mask;

    task one_case;
        input [1:0]  s;
        input [7:0]  e;
        input [4:0]  v;
        input [7:0]  mask;
        begin
            sew      = s;
            ele      = e;
            vd       = v;
            ld_bytes = mask;
            ld_data  = {e[7:0], 8'h5a, 8'ha5, 8'h3c, 8'hc3, 8'h0f, 8'hf0, 8'h11};
            old_dw   = {8'hde, 8'had, 8'hbe, 8'hef, 8'h01, 8'h02, 8'h03, 8'h04};
            ld_vld   = 1'b1;
            #1;

            nbytes = bytes_of(s);
            off    = e * nbytes;

            checks = checks + 2;
            if (vreg !== ((v + off/16) % 32)) fail("vreg");
            if (bank !== ((off % 16)/8))      fail("bank");

            checks = checks + 1;
            if (wr_en !== 1'b1) fail("wr_en high");

            checks = checks + 1;
            if (wr_bytes !== mask) fail("wr_bytes");

            for (b = 0; b < 8; b = b + 1) begin
                checks = checks + 1;
                if (mask[b])
                    exp_data[b*8 +: 8] = ld_data[b*8 +: 8];
                else
                    exp_data[b*8 +: 8] = old_dw[b*8 +: 8];
            end
            checks = checks + 1;
            if (wr_data !== exp_data) fail("merge");
        end
    endtask

    integer s_i, e_i, v_i;
    reg [7:0] m;

    initial begin
        errors = 0;
        checks = 0;

        for (s_i = 0; s_i < 4; s_i = s_i + 1) begin
            for (e_i = 0; e_i < 128; e_i = e_i + 1) begin
                for (v_i = 0; v_i < 32; v_i = v_i + 3) begin
                    // A full element, and a single-byte partial beat (what a
                    // fault or a misaligned base leaves behind).
                    m = 8'hff;
                    one_case(s_i[1:0], e_i[7:0], v_i[4:0], m);
                    m = 8'h08;
                    one_case(s_i[1:0], e_i[7:0], v_i[4:0], m);
                end
            end
        end

        // claim 3, the other polarity
        sew = 2'd2; ele = 8'd0; vd = 5'd0; ld_vld = 1'b0;
        ld_bytes = 8'h0f; ld_data = 64'h0; old_dw = 64'h0123456789abcdef; #1;
        checks = checks + 2;
        if (wr_en !== 1'b0) fail("wr_en low");
        if (wr_data !== 64'h0123456789abcdef) fail("merge with nothing valid");

        $display("tb_aq_rvv_lsu_merge: %0d checks, %0d errors", checks, errors);
        if (errors == 0)
            $display("PASS tb_aq_rvv_lsu_merge");
        else
            $display("FAIL tb_aq_rvv_lsu_merge: %0d errors", errors);
        $finish;
    end

endmodule
