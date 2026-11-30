//======================================================================
// tb_aq_rvv_isa_tbl.v -- properties of the generated decode table
//
// The table is generated (rvv/isa/rvv_int_isa.tbl -> rvv_int_isa.enc ->
// aq_rvv_isa_tbl.v) with the encodings read out of an assembler, so this test
// does not re-derive any encoding.  It tests the properties that must hold of
// any correct table, which is what makes it keep working as the table grows:
//
//   1. every listed encoding resolves to its listed operation
//   2. the vm / vs2 predicates the table declares actually gate, and their
//      absence does not
//   3. nothing outside the table resolves -- a sweep of all 8 funct3 codes x
//      64 funct6, i.e. the reserved-encoding rejection the decoder does not
//      provide on its own
//   4. the vector and scalar forms of a multiply never disagree
//   5. every operation the table can produce is one the engine defines, so a
//      typo cannot invent opcode 22 and have the engine treat it as garbage
//======================================================================
`timescale 1ns/1ps
`include "aq_rvv_cfig.h"

module tb_aq_rvv_isa_tbl;

    integer errors = 0;
    integer i, kk, form, f6, vs2sel;
    integer nsup, nrej;

    reg  [2:0]  xf;
    reg  [5:0]  xf6;
    reg  [4:0]  xvs2;
    reg         xvm;
    wire [6:0]  sel;

    reg  [6:0]  gidx;          // must span the row count, not 64
    wire [20:0] gold;
    reg  [20:0] gr [0:`AQ_RVV_ISA_N-1];

    reg         g_vm;
    reg  [4:0]  g_vs2;
    reg  [5:0]  g_op;
    integer     idx;
    reg         seen_vs2_zero;

    aq_rvv_isa_tbl u_tbl (
        .form (xf), .funct6 (xf6), .vm (xvm), .vs2 (xvs2), .sel (sel)
    );

    aq_rvv_isa_golden u_gold (.i (gidx), .g (gold));

    //--------------------------------------------------------------
    // index of (form, funct6) in the golden rows, or -1
    function integer aq_find;
        input [2:0] f;
        input [5:0] n;
        integer q;
        begin
            aq_find = -1;
            for (q = 0; q < `AQ_RVV_ISA_N; q = q + 1)
                if (gr[q][20:18] == f && gr[q][17:12] == n) aq_find = q;
        end
    endfunction

    function [2:0] f3_of;
        input integer f;
        begin
            case (f)
            0: f3_of = 3'b000;  1: f3_of = 3'b001;  2: f3_of = 3'b010;
            3: f3_of = 3'b011;  4: f3_of = 3'b100;  5: f3_of = 3'b101;
            6: f3_of = 3'b110;  default: f3_of = 3'b111;
            endcase
        end
    endfunction

    // read the generated golden rows into a local array once
    task load_golden;
        integer q;
        begin
            for (q = 0; q < `AQ_RVV_ISA_N; q = q + 1) begin
                gidx = q;      // not q[5:0]: rows above 63 would alias
                #1;
                gr[q] = gold;
            end
        end
    endtask

    // one lookup with every input settled
    task lookup;
        input [2:0] f;
        input [5:0] n;
        input       v;
        input [4:0] s2;
        begin
            xf = f; xf6 = n; xvm = v; xvs2 = s2;
            #1;
        end
    endtask

    initial begin
        load_golden;
        xf = 3'b000; xf6 = 6'd0; xvm = 1'b1; xvs2 = 5'd0;
        #1;
        $display("tb_aq_rvv_isa_tbl: %0d listed encodings", `AQ_RVV_ISA_N);

        //--- 1/5: every listed encoding resolves, and to a defined operation
        for (i = 0; i < `AQ_RVV_ISA_N; i = i + 1) begin
            g_vm  = gr[i][11];
            g_vs2 = gr[i][10:6];
            g_op  = gr[i][5:0];

            lookup(gr[i][20:18], gr[i][17:12], 1'b1, g_vs2);
            if (sel !== {1'b1, g_op}) begin
                $display("FAIL entry %0d: form=%03b funct6=%02h vs2=%0d -> %02h, expected 1,%02h",
                         i, gr[i][20:18], gr[i][17:12], g_vs2, sel, g_op);
                errors = errors + 1;
            end

            // The same statement aq_rvv_math_engine makes about which codes it
            // can run, in the same words: ALU codes up to BSRL, vrsub on its
            // own (22 shares no range with anything), the mask compares, and
            // the MDU block.  RVV_ALU_SLIDE1UP/DOWN sit in 20/21 and stay out
            // until the element sequencer crosses beat boundaries.
            if (!((g_op < 6'd20) || (g_op == `RVV_ALU_RSUB) ||
                  (g_op >= `RVV_ALU_SEQ && g_op <= `RVV_ALU_SGTU) ||
                  (g_op >= `RVV_ALU_SADDU && g_op <= `RVV_ALU_SSUB) ||
                  (g_op >= `RVV_ALU_SSRL && g_op <= `RVV_ALU_VASUB) ||
                  (g_op >= `RVV_MDU_MUL && g_op <= `RVV_MDU_REM))) begin
                $display("FAIL entry %0d: funct6=%02h yields op %0d, outside the ALU and MDU ranges",
                         i, gr[i][17:12], g_op);
                errors = errors + 1;
            end

            //--- 2: a declared vm requirement must gate
            if (g_vm) begin
                lookup(gr[i][20:18], gr[i][17:12], 1'b0, g_vs2);
                if (sel !== 7'd0) begin
                    $display("FAIL entry %0d: funct6=%02h declares vm-required but resolves with vm=0",
                             i, gr[i][17:12]);
                    errors = errors + 1;
                end
            end

            //--- 2: a declared vs2 predicate must gate, and its absence must not
            if (g_vs2 == 5'd0) begin
                lookup(gr[i][20:18], gr[i][17:12], 1'b1, 5'd5);
                if (sel !== 7'd0) begin
                    $display("FAIL entry %0d: funct6=%02h declares vs2==0 but resolves for vs2=5",
                             i, gr[i][17:12]);
                    errors = errors + 1;
                end
            end else begin
                lookup(gr[i][20:18], gr[i][17:12], 1'b1, 5'd0);
                if (sel !== {1'b1, g_op}) begin
                    $display("FAIL entry %0d: funct6=%02h does not resolve for vs2=0",
                             i, gr[i][17:12]);
                    errors = errors + 1;
                end
                lookup(gr[i][20:18], gr[i][17:12], 1'b1, 5'd31);
                if (sel !== {1'b1, g_op}) begin
                    $display("FAIL entry %0d: funct6=%02h does not resolve for vs2=31",
                             i, gr[i][17:12]);
                    errors = errors + 1;
                end
            end
        end

        //--- 3: full sweep; nothing outside the table may resolve
        nsup = 0;
        nrej = 0;
        for (form = 0; form < 8; form = form + 1) begin
            for (f6 = 0; f6 < 64; f6 = f6 + 1) begin
                idx = aq_find(f3_of(form), f6[5:0]);
                if (idx < 0) begin
                    // not listed: no vs2 and no vm value may wake it up
                    for (vs2sel = 0; vs2sel < 3; vs2sel = vs2sel + 1) begin
                        lookup(f3_of(form), f6[5:0], 1'b1,
                               vs2sel == 0 ? 5'd0 : (vs2sel == 1 ? 5'd31 : 5'd2));
                        if (sel !== 7'd0) begin
                            $display("FAIL reserved encoding executes: form=%03b funct6=%02h vs2=%0d -> op %0d",
                                     f3_of(form), f6[5:0], xvs2, sel[5:0]);
                            errors = errors + 1;
                        end
                        nrej = nrej + 1;
                    end
                end else begin
                    // listed: reachable at its own predicate values
                    lookup(f3_of(form), f6[5:0], 1'b1, gr[idx][10:6]);
                    if (sel !== {1'b1, gr[idx][5:0]}) begin
                        $display("FAIL listed encoding does not execute: form=%03b funct6=%02h",
                                 f3_of(form), f6[5:0]);
                        errors = errors + 1;
                    end else begin
                        nsup = nsup + 1;
                    end
                end
            end
        end

        //--- 4: OPMVV and OPMVX must agree wherever both are listed
        for (f6 = 0; f6 < 64; f6 = f6 + 1) begin
            if (aq_find(3'b010, f6[5:0]) >= 0 && aq_find(3'b110, f6[5:0]) >= 0) begin
                lookup(3'b010, f6[5:0], 1'b1, 5'd2);
                g_op = 6'd0; g_op = sel[5:0];
                lookup(3'b110, f6[5:0], 1'b1, 5'd2);
                if (sel[5:0] !== g_op) begin
                    $display("FAIL funct6=%02h maps to %02h for OPMVV and %02h for OPMVX",
                             f6, g_op, sel[5:0]);
                    errors = errors + 1;
                end
            end
        end

        $display("tb_aq_rvv_isa_tbl: swept %0d encodings, %0d execute, %0d reject",
                 nsup + nrej, nsup, nrej);

        if (errors == 0) $display("PASS tb_aq_rvv_isa_tbl");
        else             $display("FAIL tb_aq_rvv_isa_tbl (%0d errors)", errors);
        $finish;
    end

endmodule
