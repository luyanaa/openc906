`timescale 1ns/1ps
//======================================================================
// tb_aq_rvv_inc_seg -- differential test against aq_rvv_adder64
//
// The incrementer has to reproduce exactly what the 64-bit adder did when
// it was asked to add 0 or 1 per element: that is the property the lane
// depends on, and the adder is an independent implementation of it.
//
// Coverage per SEW:
//   * every all-ones element, which is the only pattern where the carry
//     run is the full element width;
//   * every single-element increment position with the neighbours quiet,
//     which catches a carry or a start mask leaking across a boundary;
//   * exhaustive element-0 values at e8 (256 encodings x inc 0/1);
//   * random vectors.
//======================================================================
module tb_aq_rvv_inc_seg;
    reg  [2:0]  sew;
    reg  [63:0] a;
    reg  [7:0]  inc;
    wire [63:0] sum;

    // independent reference: the adder the incrementer replaced
    reg  [63:0] ref_b;
    wire [63:0] ref_sum;
    wire [7:0]  ref_cout, ref_slice;

    integer errors, n, e, i, s;

    aq_rvv_inc_seg dut(.sew(sew), .a(a), .inc(inc), .sum(sum));

    aq_rvv_adder64 uref(
        .a(a), .b(ref_b), .sew(sew), .sub(1'b0), .seed(8'b0),
        .sum(ref_sum), .elem_cout(ref_cout), .slice_cout(ref_slice));

    function [3:0] ecount;
        input [2:0] s;
        begin
            case (s)
            3'd0:    ecount = 4'd8;
            3'd1:    ecount = 4'd4;
            3'd2:    ecount = 4'd2;
            default: ecount = 4'd1;
            endcase
        end
    endfunction

    function integer ewidth;
        input [2:0] s;
        begin
            case (s)
            3'd0:    ewidth = 8;
            3'd1:    ewidth = 16;
            3'd2:    ewidth = 32;
            default: ewidth = 64;
            endcase
        end
    endfunction

    task check;
        input [255:0] nm;
        begin
            #1;
            if (sum !== ref_sum) begin
                $display("FAIL %0s sew=%0d a=%h inc=%b got %h exp %h",
                         nm, sew, a, inc, sum, ref_sum);
                errors = errors + 1;
            end
        end
    endtask

    // Build the reference operand: one at the LSB of each incremented element.
    task build_ref;
        begin
            ref_b = 64'b0;
            for (e = 0; e < 8; e = e + 1)
                if (e < ecount(sew) && inc[e])
                    ref_b = ref_b | (64'b1 << (e * ewidth(sew)));
        end
    endtask

    initial begin
        errors = 0;

        for (s = 0; s < 4; s = s + 1) begin
            sew = s[2:0];

            // 1. every element all ones: the full-width carry run
            a = 64'hFFFF_FFFF_FFFF_FFFF;
            for (i = 0; i < 4; i = i + 1) begin
                inc = 8'h00 | (i == 0 ? 8'h00 :
                               i == 1 ? 8'hff :
                               i == 2 ? 8'h55 : 8'haa);
                build_ref; check("all ones");
            end

            // 2. one increment at a time, neighbours quiet, both a zero
            //    element (carry run of 1) and a non-zero element
            for (e = 0; e < ecount(sew); e = e + 1) begin
                a   = 64'b0;
                inc = 8'b0;
                inc[e] = 1'b1;
                build_ref; check("zero element");
                a = 64'h0123_4567_89ab_cdef;
                build_ref; check("mixed element");
                a = 64'h0000_0000_0000_00ff << (e * ewidth(sew));
                build_ref; check("trailing ones element");
            end

            // 3. all elements incremented at once
            a   = 64'h7fff_7fff_7fff_7fff;
            inc = 8'hff;
            build_ref; check("all inc");

            // 4. random
            for (n = 0; n < 4000; n = n + 1) begin
                a   = {$random, $random};
                inc = $random;
                build_ref; check("random");
            end
        end

        // 5. exhaustive element 0 at e8, increment on and off
        sew = 3'd0;
        for (i = 0; i < 256; i = i + 1) begin
            a = {56'b0, i[7:0]};
            inc = 8'b0;  build_ref; check("e8 exhaustive inc=0");
            inc = 8'b1;  build_ref; check("e8 exhaustive inc=1");
        end

        if (errors == 0) $display("PASS: aq_rvv_inc_seg (item 6)");
        else             $display("FAIL: %0d checks failed", errors);
        $finish;
    end
endmodule
