//======================================================================
// tb_aq_rvv_lsu_func.v -- the mapping is checked against the tree's encoder
//
// The point of this bench is that it does not restate the encoding.  It
// includes aq_idu_cfig.h and compares the DUT's 20-bit func against the
// FUNC_VL*/FUNC_VS* macros the 0.7.1 IDU itself used, so if someone edits the
// LSU's idea of a vector access the test either follows it or fails.
//
// Cases: every (sew x {unit, strided, indexed} x {load, store}) plus the
// fault-only-first loads.  On top of the equality checks, three invariants
// that the LSU depends on directly:
//
//   FVLS set and FFLS clear (aq_lsu_dc.v:1436-1442 reads those two bits to
//   decide that this is a vector access at all);
//   exactly one direction bit -- a func with both set would make a load write
//   memory;
//   the width field is the SEW, so the element's byte enables come out right.
//
// Negative controls (outside this file): holding `signed` at 1 selects the
// 0.7.1 signed forms and breaks the equality for B/H/W; swapping the strided
// and indexed mop codes breaks exactly those two families and leaves
// unit-stride passing.
//======================================================================
`timescale 1ns/1ps
`include "aq_idu_cfig.h"

module tb_aq_rvv_lsu_func;

    reg  [1:0]  sew;
    reg  [1:0]  mop;
    reg         store;
    reg         ff;
    wire [19:0] func;

    integer errors;
    integer checks;

    aq_rvv_lsu_func dut (
        .sew   (sew),
        .mop   (mop),
        .store (store),
        .ff    (ff),
        .func  (func)
    );

    task fail;
        input [255:0] what;
        input [19:0]  exp;
        begin
            errors = errors + 1;
            if (errors < 12)
                $display("FAIL %0s: sew=%0d mop=%0d st=%b ff=%b func=%h exp=%h",
                         what, sew, mop, store, ff, func, exp);
        end
    endtask

    task one;
        input [1:0]   s;
        input [1:0]   m;
        input         st;
        input         f;
        input [19:0]  exp;
        begin
            sew = s; mop = m; store = st; ff = f;
            #1;
            checks = checks + 1;
            if (func !== exp) fail("func", exp);

            checks = checks + 3;
            if (func[11] !== 1'b1) fail("FVLS", exp);
            if (func[10] !== 1'b0) fail("FFLS", exp);
            if (func[0]  !== st)   fail("direction", exp);

            checks = checks + 1;
            if (func[3:2] !== s) fail("width", exp);
        end
    endtask

    initial begin
        errors = 0;
        checks = 0;

        // unit-stride
        one(2'd0, 2'b00, 1'b0, 1'b0, `FUNC_VLBU);
        one(2'd1, 2'b00, 1'b0, 1'b0, `FUNC_VLHU);
        one(2'd2, 2'b00, 1'b0, 1'b0, `FUNC_VLWU);
        one(2'd3, 2'b00, 1'b0, 1'b0, `FUNC_VLE);
        one(2'd0, 2'b00, 1'b1, 1'b0, `FUNC_VSB);
        one(2'd1, 2'b00, 1'b1, 1'b0, `FUNC_VSH);
        one(2'd2, 2'b00, 1'b1, 1'b0, `FUNC_VSW);
        one(2'd3, 2'b00, 1'b1, 1'b0, `FUNC_VSE);

        // strided
        one(2'd0, 2'b01, 1'b0, 1'b0, `FUNC_VLSBU);
        one(2'd1, 2'b01, 1'b0, 1'b0, `FUNC_VLSHU);
        one(2'd2, 2'b01, 1'b0, 1'b0, `FUNC_VLSWU);
        one(2'd3, 2'b01, 1'b0, 1'b0, `FUNC_VLSE);
        one(2'd0, 2'b01, 1'b1, 1'b0, `FUNC_VSSB);
        one(2'd1, 2'b01, 1'b1, 1'b0, `FUNC_VSSH);
        one(2'd2, 2'b01, 1'b1, 1'b0, `FUNC_VSSW);
        one(2'd3, 2'b01, 1'b1, 1'b0, `FUNC_VSSE);

        // indexed
        one(2'd0, 2'b10, 1'b0, 1'b0, `FUNC_VLXBU);
        one(2'd1, 2'b10, 1'b0, 1'b0, `FUNC_VLXHU);
        one(2'd2, 2'b10, 1'b0, 1'b0, `FUNC_VLXWU);
        one(2'd3, 2'b10, 1'b0, 1'b0, `FUNC_VLXE);
        one(2'd0, 2'b10, 1'b1, 1'b0, `FUNC_VSXB);
        one(2'd1, 2'b10, 1'b1, 1'b0, `FUNC_VSXH);
        one(2'd2, 2'b10, 1'b1, 1'b0, `FUNC_VXSW);
        one(2'd3, 2'b10, 1'b1, 1'b0, `FUNC_VXSE);

        // fault-only-first, which only exists for loads
        one(2'd0, 2'b00, 1'b0, 1'b1, `FUNC_VLBUFF);
        one(2'd1, 2'b00, 1'b0, 1'b1, `FUNC_VLHUFF);
        one(2'd2, 2'b00, 1'b0, 1'b1, `FUNC_VLWUFF);
        one(2'd3, 2'b00, 1'b0, 1'b1, `FUNC_VLEFF);

        // whole-register and mask forms have no 0.7.1 code; they take the
        // unit-stride one rather than inventing a code the dc cannot decode
        one(2'd2, 2'b11, 1'b0, 1'b0, `FUNC_VLWU);
        one(2'd2, 2'b11, 1'b1, 1'b0, `FUNC_VSW);
        // ... and a store may never claim fault-only-first
        one(2'd2, 2'b11, 1'b1, 1'b1, `FUNC_VSW);

        $display("tb_aq_rvv_lsu_func: %0d checks, %0d errors", checks, errors);
        if (errors == 0)
            $display("PASS tb_aq_rvv_lsu_func");
        else
            $display("FAIL tb_aq_rvv_lsu_func: %0d errors", errors);
        $finish;
    end

endmodule
