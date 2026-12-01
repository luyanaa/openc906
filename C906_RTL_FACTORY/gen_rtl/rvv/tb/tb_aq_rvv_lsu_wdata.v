//======================================================================
// tb_aq_rvv_lsu_wdata.v -- properties of the store-data mapping
//
// The claims being pinned are:
//
//  1. every byte lane of lsu_wdata holds a byte of the element, so the LSU
//     may rotate the doubleword by lsu_data_shift and still land real data
//     under the element's byte enables;
//  2. lsu_data_shift == (ele * element_bytes) mod 8, for every element index
//     the vector can reach (VLEN 128, e8, so 0..15) and every SEW;
//  3. elem_mask is exactly the element's lanes after that shift, and its
//     popcount is the element size in bytes;
//  4. ele_vld / src2_reg / src2_depd reach the LSU unchanged -- the block has
//     no state and must not invent a wait.
//
// Negative control (outside the test, as usual here): make the DUT present one
// copy of the element and zeros elsewhere -- what a first cut that forgets the
// LSU rotates the doubleword looks like -- and claims 1 and 3 fail for every
// SEW below e64 at a non-zero shift, while e64 still passes.  The count is in
// the commit message, not in this file, because the file must describe the
// contract and not the bug.
//======================================================================
`timescale 1ns/1ps

module tb_aq_rvv_lsu_wdata;

    reg  [1:0]  sew;
    reg  [7:0]  ele;
    reg  [63:0] ele_data;
    reg         ele_vld;
    reg  [4:0]  src2_reg;
    reg         src2_depd;
    wire        lsu_data_vld;
    wire [63:0] lsu_wdata;
    wire [3:0]  lsu_data_shift;
    wire [4:0]  lsu_src2_reg;
    wire        lsu_src2_depd;
    wire [7:0]  elem_mask;

    integer errors;
    integer checks;

    aq_rvv_lsu_wdata dut (
        .sew            (sew           ),
        .ele            (ele           ),
        .ele_data       (ele_data      ),
        .ele_vld        (ele_vld       ),
        .src2_reg       (src2_reg      ),
        .src2_depd      (src2_depd     ),
        .lsu_data_vld   (lsu_data_vld  ),
        .lsu_wdata      (lsu_wdata     ),
        .lsu_data_shift (lsu_data_shift),
        .lsu_src2_reg   (lsu_src2_reg  ),
        .lsu_src2_depd  (lsu_src2_depd ),
        .elem_mask      (elem_mask     )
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

    // Rotate the doubleword left by `n` bytes, which is what the LSU does
    // when it merges the element shift with the address shift.
    function [63:0] rot64;
        input [63:0] d;
        input integer n;
        integer i;
        begin
            for (i = 0; i < 8; i = i + 1)
                rot64[i*8 +: 8] = d[((i + n) % 8)*8 +: 8];
        end
    endfunction

    function integer popcount8;
        input [7:0] v;
        integer i;
        begin
            popcount8 = 0;
            for (i = 0; i < 8; i = i + 1)
                if (v[i]) popcount8 = popcount8 + 1;
        end
    endfunction

    task fail;
        input [255:0] what;
        begin
            errors = errors + 1;
            if (errors < 12)
                $display("FAIL %0s: sew=%0d ele=%0d shift=%0d mask=%b wdata=%h",
                         what, sew, ele, lsu_data_shift, elem_mask, lsu_wdata);
        end
    endtask

    integer b, k, nbytes, exp_shift;
    reg [63:0] exp_data;
    reg [7:0]  exp_mask;
    reg [63:0] rotated;

    task one_case;
        input [1:0]   s;
        input [7:0]   e;
        input [63:0]  d;
        begin
            sew      = s;
            ele      = e;
            ele_data = d;
            #1;
            nbytes    = bytes_of(s);
            exp_shift = (e * nbytes) % 8;
            checks    = checks + 1;

            if (lsu_data_shift !== exp_shift[3:0])
                fail("data_shift");

            // claim 1: every lane is a byte of the element
            for (b = 0; b < 8; b = b + 1) begin
                checks = checks + 1;
                if (lsu_wdata[b*8 +: 8] !== d[((b % nbytes))*8 +: 8])
                    fail("lane content");
            end

            // claim 1 again, as the LSU will use it: rotate, then read the
            // element's own bytes
            rotated = rot64(lsu_wdata, exp_shift);
            for (k = 0; k < nbytes; k = k + 1) begin
                checks = checks + 1;
                if (rotated[k*8 +: 8] !== d[k*8 +: 8])
                    fail("rotate lands the element");
            end

            // claim 3: the byte enables keep exactly this element
            exp_mask = 8'hff >> (8 - nbytes);
            exp_mask = (exp_mask << exp_shift) | (exp_mask >> (8 - exp_shift));
            checks = checks + 1;
            if (elem_mask !== exp_mask)
                fail("elem_mask");
            checks = checks + 1;
            if (popcount8(elem_mask) !== nbytes)
                fail("elem_mask popcount");
        end
    endtask

    integer s_i, e_i;
    reg [63:0] pat;

    initial begin
        errors = 0;
        checks = 0;
        // A distinct byte pattern per element index, so a lane that comes
        // from the wrong element cannot match by accident.
        for (s_i = 0; s_i < 4; s_i = s_i + 1) begin
            for (e_i = 0; e_i < 16; e_i = e_i + 1) begin
                pat = {e_i[7:0],      8'h11 ^ e_i[7:0],
                       8'h22 ^ e_i[7:0], 8'h33 ^ e_i[7:0],
                       8'h44 ^ e_i[7:0], 8'h55 ^ e_i[7:0],
                       8'h66 ^ e_i[7:0], 8'h77 ^ e_i[7:0]};
                one_case(s_i[1:0], e_i[7:0], pat);
            end
        end

        // claim 4: pure pass-through, both polarities
        sew = 2'd2; ele = 8'd3; ele_data = 64'h0123_4567_89ab_cdef;
        ele_vld = 1'b1; src2_reg = 5'd17; src2_depd = 1'b0; #1;
        checks = checks + 3;
        if (lsu_data_vld  !== 1'b1) fail("data_vld high");
        if (lsu_src2_reg  !== 5'd17) fail("src2_reg");
        if (lsu_src2_depd !== 1'b0) fail("src2_depd low");

        ele_vld = 1'b0; src2_reg = 5'd31; src2_depd = 1'b1; #1;
        checks = checks + 3;
        if (lsu_data_vld  !== 1'b0) fail("data_vld low");
        if (lsu_src2_reg  !== 5'd31) fail("src2_reg held");
        if (lsu_src2_depd !== 1'b1) fail("src2_depd high");

        $display("tb_aq_rvv_lsu_wdata: %0d checks, %0d errors", checks, errors);
        if (errors == 0)
            $display("PASS tb_aq_rvv_lsu_wdata");
        else
            $display("FAIL tb_aq_rvv_lsu_wdata: %0d errors", errors);
        $finish;
    end

endmodule
