//======================================================================
// tb_aq_rvv_lsu_func.v -- the mapping is checked against the tree's encoder
//
// Two independent ties, because the first version of this bench had only one
// and it was not enough: it compared against the FUNC_VL*/FUNC_VS* macros but
// took its *case labels* from an assumption about the RVV mop field, so module
// and bench agreed on a swapped mapping and both were wrong.
//
//   1. the 20-bit func equals the macro the 0.7.1 IDU itself used, included
//      here from aq_idu_cfig.h -- not a restatement;
//   2. which family a (mop, lumop) pair belongs to is taken from the in-tree
//      oracle table (rvv/isa/gen_rvv_mem_sem.py:23-28): mop=00 UNIT,
//      mop=10 STRIDED, mop=01/11 INDEXED, lumop=01000 WHOLE,
//      lumop=01011 MASKMEM.  So a strided access must reach the S family and an
//      indexed access the X family, and swapping the two codes fails.
//
// Plus the invariants the LSU depends on directly: FVLS set, FFLS clear,
// exactly one direction bit, and the width field equal to the instruction EEW.
//
// Negative controls (outside this file): `signed` held at 1 fails the B/H/W
// equalities; exchanging the strided and indexed codes fails those two
// families while unit-stride keeps passing.
//======================================================================
`timescale 1ns/1ps
`include "aq_idu_cfig.h"

module tb_aq_rvv_lsu_func;

    reg  [1:0]  eew;
    reg  [1:0]  mop;
    reg  [4:0]  lumop;
    reg         store;
    reg         ff;
    wire [19:0] func;

    integer errors;
    integer checks;

    aq_rvv_lsu_func dut (
        .eew   (eew),
        .mop   (mop),
        .lumop (lumop),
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
                $display("FAIL %0s: eew=%0d mop=%0d lumop=%0d st=%b ff=%b func=%h exp=%h",
                         what, eew, mop, lumop, store, ff, func, exp);
        end
    endtask

    task one;
        input [1:0]   s;
        input [1:0]   m;
        input [4:0]   lu;
        input         st;
        input         f;
        input [19:0]  exp;
        begin
            eew = s; mop = m; lumop = lu; store = st; ff = f;
            #1;
            checks = checks + 1;
            if (func !== exp) fail("func", exp);

            checks = checks + 4;
            if (func[11] !== 1'b1) fail("FVLS", exp);
            if (func[10] !== 1'b0) fail("FFLS", exp);
            if (func[0]  !== st)   fail("direction", exp);
            if (func[3:2] !== s)   fail("width", exp);
        end
    endtask

    localparam [4:0] LU_UNIT  = 5'b00000;
    localparam [4:0] LU_WHOLE = 5'b01000;
    localparam [4:0] LU_MASK  = 5'b01011;
    localparam [4:0] LU_FF    = 5'b10000;

    initial begin
        errors = 0;
        checks = 0;

        // mop = 00 unit-stride
        one(2'd0, 2'b00, LU_UNIT, 1'b0, 1'b0, `FUNC_VLBU);
        one(2'd1, 2'b00, LU_UNIT, 1'b0, 1'b0, `FUNC_VLHU);
        one(2'd2, 2'b00, LU_UNIT, 1'b0, 1'b0, `FUNC_VLWU);
        one(2'd3, 2'b00, LU_UNIT, 1'b0, 1'b0, `FUNC_VLE);
        one(2'd0, 2'b00, LU_UNIT, 1'b1, 1'b0, `FUNC_VSB);
        one(2'd1, 2'b00, LU_UNIT, 1'b1, 1'b0, `FUNC_VSH);
        one(2'd2, 2'b00, LU_UNIT, 1'b1, 1'b0, `FUNC_VSW);
        one(2'd3, 2'b00, LU_UNIT, 1'b1, 1'b0, `FUNC_VSE);

        // mop = 10 strided -> the LSU's S family
        one(2'd0, 2'b10, LU_UNIT, 1'b0, 1'b0, `FUNC_VLSBU);
        one(2'd1, 2'b10, LU_UNIT, 1'b0, 1'b0, `FUNC_VLSHU);
        one(2'd2, 2'b10, LU_UNIT, 1'b0, 1'b0, `FUNC_VLSWU);
        one(2'd3, 2'b10, LU_UNIT, 1'b0, 1'b0, `FUNC_VLSE);
        one(2'd0, 2'b10, LU_UNIT, 1'b1, 1'b0, `FUNC_VSSB);
        one(2'd1, 2'b10, LU_UNIT, 1'b1, 1'b0, `FUNC_VSSH);
        one(2'd2, 2'b10, LU_UNIT, 1'b1, 1'b0, `FUNC_VSSW);
        one(2'd3, 2'b10, LU_UNIT, 1'b1, 1'b0, `FUNC_VSSE);

        // mop = 01 indexed-unordered and 11 indexed-ordered -> the X family
        one(2'd0, 2'b01, LU_UNIT, 1'b0, 1'b0, `FUNC_VLXBU);
        one(2'd1, 2'b01, LU_UNIT, 1'b0, 1'b0, `FUNC_VLXHU);
        one(2'd2, 2'b01, LU_UNIT, 1'b0, 1'b0, `FUNC_VLXWU);
        one(2'd3, 2'b01, LU_UNIT, 1'b0, 1'b0, `FUNC_VLXE);
        one(2'd0, 2'b11, LU_UNIT, 1'b0, 1'b0, `FUNC_VLXBU);
        one(2'd3, 2'b11, LU_UNIT, 1'b0, 1'b0, `FUNC_VLXE);
        one(2'd0, 2'b01, LU_UNIT, 1'b1, 1'b0, `FUNC_VSXB);
        one(2'd1, 2'b01, LU_UNIT, 1'b1, 1'b0, `FUNC_VSXH);
        one(2'd2, 2'b11, LU_UNIT, 1'b1, 1'b0, `FUNC_VXSW);
        one(2'd3, 2'b11, LU_UNIT, 1'b1, 1'b0, `FUNC_VXSE);

        // fault-only-first is mop = 00 with lumop = 10000, loads only
        one(2'd0, 2'b00, LU_FF, 1'b0, 1'b1, `FUNC_VLBUFF);
        one(2'd1, 2'b00, LU_FF, 1'b0, 1'b1, `FUNC_VLHUFF);
        one(2'd2, 2'b00, LU_FF, 1'b0, 1'b1, `FUNC_VLWUFF);
        one(2'd3, 2'b00, LU_FF, 1'b0, 1'b1, `FUNC_VLEFF);
        // ... and a store may never claim it, even if ff is set by mistake
        one(2'd2, 2'b00, LU_FF, 1'b1, 1'b1, `FUNC_VSW);

        // whole-register and mask forms: one register, one address
        one(2'd2, 2'b00, LU_WHOLE, 1'b0, 1'b0, `FUNC_VLWU);
        one(2'd2, 2'b00, LU_WHOLE, 1'b1, 1'b0, `FUNC_VSW);
        one(2'd2, 2'b00, LU_MASK,  1'b0, 1'b0, `FUNC_VLWU);
        one(2'd2, 2'b00, LU_MASK,  1'b1, 1'b0, `FUNC_VSW);

        $display("tb_aq_rvv_lsu_func: %0d checks, %0d errors", checks, errors);
        if (errors == 0)
            $display("PASS tb_aq_rvv_lsu_func");
        else
            $display("FAIL tb_aq_rvv_lsu_func: %0d errors", errors);
        $finish;
    end

endmodule
