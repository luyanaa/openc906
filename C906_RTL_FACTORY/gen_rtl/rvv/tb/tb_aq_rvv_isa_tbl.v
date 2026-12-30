//======================================================================
// tb_aq_rvv_isa_tbl.v -- properties of the generated decode table
//
// The table is generated (rvv/isa/rvv_int_isa.tbl -> rvv_int_isa.enc ->
// aq_rvv_isa_tbl.v) with the encodings read out of an assembler, so this test
// does not re-derive any encoding.  It tests the properties that must hold of
// any correct table, which is what makes it keep working as the table grows:
//
//   1. every listed encoding resolves to its listed operation
//   2. the vm / vs2 / vs1 predicates the table declares actually gate, and
//      their absence does not
//   3. nothing outside the table resolves -- a sweep of all 8 funct3 codes x
//      64 funct6, plus the selector sweep of the vzext/vsext space
//   4. the vector and scalar forms of a multiply never disagree
//   5. every operation the table can produce is one the engine defines, so a
//      typo cannot invent opcode 87 and have the engine treat it as garbage
//======================================================================
`timescale 1ns/1ps
`include "aq_rvv_cfig.h"

module tb_aq_rvv_isa_tbl;

    integer errors = 0;
    integer i, kk, form, f6, vs2sel, vs1sel;
    integer nsup, nrej;

    reg  [2:0]  xf;
    reg  [5:0]  xf6;
    reg  [4:0]  xvs2, xvs1;
    reg         xvm;
    wire [8:0]  sel;

    reg  [8:0]  gidx;          // must span the row count, not 64
    wire [23:0] gold;
    reg  [23:0] gr [0:`AQ_RVV_ISA_N-1];

    reg  [1:0]  g_vmreq;       // 0=any, 1=req vm=1, 2=req vm=0
    reg  [4:0]  g_pred;
    reg  [7:0]  g_op;
    reg         g_vm;
    integer     idx;
    reg         is_sel;
    reg         seen_vs2_zero;

    aq_rvv_isa_tbl u_tbl (
        .form (xf), .funct6 (xf6), .vm (xvm), .vs2 (xvs2), .vs1 (xvs1),
        .sel (sel)
    );

    aq_rvv_isa_golden u_gold (.i (gidx), .g (gold));

    // First golden row for (form, funct6), or -1.  Extension rows share
    // (form,funct6) and differ by the vs1 selector stored in the predicate.
    function integer aq_find_first;
        input [2:0] f;
        input [5:0] n;
        integer q;
        begin
            aq_find_first = -1;
            for (q = 0; q < `AQ_RVV_ISA_N; q = q + 1)
                if (gr[q][23:21] == f && gr[q][20:15] == n && aq_find_first < 0)
                    aq_find_first = q;
        end
    endfunction

    // Does any golden row claim this (form,funct6)?
    function integer aq_any;
        input [2:0] f;
        input [5:0] n;
        integer q;
        begin
            aq_any = 0;
            for (q = 0; q < `AQ_RVV_ISA_N; q = q + 1)
                if (gr[q][23:21] == f && gr[q][20:15] == n) aq_any = 1;
        end
    endfunction

    // vm value to drive for a golden row: vm=0 rows use 0, everything else 1.
    function aq_vm_for;
        input [1:0] code;
        begin
            aq_vm_for = (code == 2'd2) ? 1'b0 : 1'b1;
        end
    endfunction

    // True when another row of the same (form,funct6) with a different vm
    // predicate maps to the same operation.  vmadc.vvm and vmadc.vv share
    // one uop, so the toggled-vm probe legitimately resolves to the same op
    // through the other row.
    function aq_other_vm_same_op;
        input [2:0] f;
        input [5:0] n;
        input [1:0] cur;
        input [7:0] o;
        integer q;
        reg other;
        begin
            aq_other_vm_same_op = 1'b0;
            for (q = 0; q < `AQ_RVV_ISA_N; q = q + 1) begin
                other = (gr[q][14:13] != cur) &&
                        (gr[q][14:13] == 2'd0 || gr[q][14:13] != cur);
                if (gr[q][23:21] == f && gr[q][20:15] == n &&
                    gr[q][7:0] == o && (gr[q][14:13] != cur))
                    aq_other_vm_same_op = 1'b1;
            end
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

    // Operations whose encoding is selected by a vs1 selector rather than
    // a vs2==0 predicate: vzext/vsext, the Zvbb unary space, the whole-
    // register copies, and the scalar-destination vmv.x.s/vfmv.f.s forms.
    // The golden predicate field carries the selector for every such row.
    function op_is_sel;
        input [7:0] o;
        begin
            op_is_sel =
                (o == `RVV_ALU_VZEXT) || (o == `RVV_ALU_VSEXT) ||
                (o == `RVV_ALU_VBREV8) || (o == `RVV_ALU_VREV8) ||
                (o == `RVV_ALU_VBREV) || (o == `RVV_ALU_VCLZ) ||
                (o == `RVV_ALU_VCTZ) || (o == `RVV_ALU_VCPOPV) ||
                (o == `RVV_ALU_VMV1R) || (o == `RVV_ALU_VMV2R) ||
                (o == `RVV_ALU_VMV4R) || (o == `RVV_ALU_VMV8R) ||
                (o == `RVV_ALU_VMVXS) || (o == `RVV_FPU_VFMVFS) ||
                (o == `RVV_ALU_VCPOPM) || (o == `RVV_ALU_VFIRSTM) ||
                (o == `RVV_ALU_VMSBF) || (o == `RVV_ALU_VMSIF) ||
                (o == `RVV_ALU_VMSOF) || (o == `RVV_ALU_VIOTA) ||
                (o == `RVV_ALU_VID) ||
                (o == `RVV_FPU_SQRT) || (o == `RVV_FPU_REC7) ||
                (o == `RVV_FPU_RSQRT7) || (o == `RVV_FPU_CLASS) ||
                (o >= `RVV_FPU_VFCVTXUFV &&
                 o <= `RVV_FPU_VFNCVTRTZXFW);
        end
    endfunction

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

    task lookup;
        input [2:0] f;
        input [5:0] n;
        input       v;
        input [4:0] s2;
        input [4:0] s1;
        begin
            xf = f; xf6 = n; xvm = v; xvs2 = s2; xvs1 = s1;
            #1;
        end
    endtask

    initial begin
        load_golden;
        xf = 3'b000; xf6 = 6'd0; xvm = 1'b1; xvs2 = 5'd0; xvs1 = 5'd0;
        #1;
        $display("tb_aq_rvv_isa_tbl: %0d listed encodings", `AQ_RVV_ISA_N);

        //--- 1/5: every listed encoding resolves, and to a defined operation
        nsup = 0;
        for (i = 0; i < `AQ_RVV_ISA_N; i = i + 1) begin
            g_vmreq = gr[i][14:13];
            g_pred  = gr[i][12:8];
            g_op    = gr[i][7:0];
            g_vm    = aq_vm_for(g_vmreq);
            is_sel  = op_is_sel(g_op);

            if (is_sel) begin
                // A selector row constrains vs1 and leaves vs2 unconstrained.
                lookup(gr[i][23:21], gr[i][20:15], 1'b1, 5'd2, g_pred);
                if (sel !== {1'b1, g_op}) begin
                    $display("FAIL entry %0d: form=%03b funct6=%02h selector vs1=%0d -> %02h, expected 1,%0d",
                             i, gr[i][23:21], gr[i][20:15], g_pred, sel, g_op);
                    errors = errors + 1;
                end
                // The selector must gate: an unallocated selector resolves to 0.
                lookup(gr[i][23:21], gr[i][20:15], 1'b1, 5'd2, 5'd31);
                if (sel !== 9'd0) begin
                    $display("FAIL entry %0d: form=%03b funct6=%02h resolves for vs1=31",
                             i, gr[i][23:21], gr[i][20:15]);
                    errors = errors + 1;
                end
            end else begin
                // vs2 predicate: 0 means vs2==0 is required, 2 means any vs2.
                lookup(gr[i][23:21], gr[i][20:15], g_vm,
                       (g_pred == 5'd0) ? 5'd0 : 5'd2, 5'd3);
                if (sel !== {1'b1, g_op}) begin
                    $display("FAIL entry %0d: form=%03b funct6=%02h vm=%b vs2=%0d -> %02h, expected 1,%0d",
                             i, gr[i][23:21], gr[i][20:15], g_vm, g_pred, sel, g_op);
                    errors = errors + 1;
                end

                if (g_vmreq == 2'd1) begin
                    lookup(gr[i][23:21], gr[i][20:15], 1'b0,
                           (g_pred == 5'd0) ? 5'd0 : 5'd2, 5'd3);
                    // Another row of the same space may own vm=0 (vmerge on
                    // 0x17); what must not happen is this row still winning.
                    if (sel === {1'b1, g_op} &&
                        !aq_other_vm_same_op(gr[i][23:21], gr[i][20:15],
                                             g_vmreq, g_op)) begin
                        $display("FAIL entry %0d: form=%03b funct6=%02h declares vm=1 but resolves with vm=0",
                                 i, gr[i][23:21], gr[i][20:15]);
                        errors = errors + 1;
                    end
                end else if (g_vmreq == 2'd2) begin
                    lookup(gr[i][23:21], gr[i][20:15], 1'b1,
                           (g_pred == 5'd0) ? 5'd0 : 5'd2, 5'd3);
                    if (sel === {1'b1, g_op} &&
                        !aq_other_vm_same_op(gr[i][23:21], gr[i][20:15],
                                             g_vmreq, g_op)) begin
                        $display("FAIL entry %0d: form=%03b funct6=%02h declares vm=0 but resolves with vm=1",
                                 i, gr[i][23:21], gr[i][20:15]);
                        errors = errors + 1;
                    end
                end else begin
                    lookup(gr[i][23:21], gr[i][20:15], 1'b0,
                           (g_pred == 5'd0) ? 5'd0 : 5'd2, 5'd3);
                    if (sel !== {1'b1, g_op}) begin
                        $display("FAIL entry %0d: form=%03b funct6=%02h vm=any does not resolve with vm=0",
                                 i, gr[i][23:21], gr[i][20:15]);
                        errors = errors + 1;
                    end
                end
                if (g_pred == 5'd0) begin
                    lookup(gr[i][23:21], gr[i][20:15], g_vm, 5'd5, 5'd3);
                    if (sel !== 9'd0) begin
                        $display("FAIL entry %0d: form=%03b funct6=%02h declares vs2==0 but resolves for vs2=5",
                                 i, gr[i][23:21], gr[i][20:15]);
                        errors = errors + 1;
                    end
                end else begin
                    lookup(gr[i][23:21], gr[i][20:15], g_vm, 5'd0, 5'd3);
                    if (sel !== {1'b1, g_op}) begin
                        $display("FAIL entry %0d: form=%03b funct6=%02h does not resolve for vs2=0",
                                 i, gr[i][23:21], gr[i][20:15]);
                        errors = errors + 1;
                    end
                    lookup(gr[i][23:21], gr[i][20:15], g_vm, 5'd31, 5'd3);
                    if (sel !== {1'b1, g_op}) begin
                        $display("FAIL entry %0d: form=%03b funct6=%02h does not resolve for vs2=31",
                                 i, gr[i][23:21], gr[i][20:15]);
                        errors = errors + 1;
                    end
                end
            end

            // The same statement aq_rvv_math_engine makes about which codes it
            // can run: legacy ALU through BSRL, RSUB on its own, the mask
            // compares, saturating and fixed-point groups, A3 mixed-width
            // ALU codes 64..79, and the integer/widening MDU blocks.
            if (!((g_op < 8'd20) || (g_op == `RVV_ALU_RSUB) ||
                  (g_op >= `RVV_ALU_SEQ && g_op <= `RVV_ALU_SGTU) ||
                  (g_op >= `RVV_ALU_SADDU && g_op <= `RVV_ALU_SSUB) ||
                  (g_op >= `RVV_ALU_SSRL && g_op <= `RVV_ALU_VASUB) ||
                  (g_op >= `RVV_MDU_MUL && g_op <= `RVV_MDU_REM) ||
                  (g_op >= `RVV_ALU_WADDU && g_op <= `RVV_ALU_VNCLIP) ||
                  (g_op >= `RVV_MDU_WMULU && g_op <= `RVV_MDU_WMACCSU) ||
                  (g_op >= `RVV_FPU_MUL && g_op <= `RVV_FPU_WNMSAC) ||
                  (g_op >= `RVV_FPU_ADD && g_op <= `RVV_FPU_RSUB) ||
                  (g_op >= `RVV_FPU_VFMV && g_op <= `RVV_FPU_VFMERGE) ||
                  (g_op >= `RVV_ALU_VMAND && g_op <= `RVV_ALU_VMXNOR) ||
                  (g_op >= `RVV_ALU_ANDN && g_op <= `RVV_ALU_VCTZ) ||
                  (g_op >= `RVV_ALU_VCPOPV && g_op <= `RVV_ALU_VFIRSTM) ||
                  (g_op >= `RVV_ALU_VRGATHER && g_op <= `RVV_ALU_VCOMPRESS) ||
                  (g_op >= `RVV_ALU_VREDSUM && g_op <= `RVV_ALU_VID) ||
                  (g_op >= `RVV_FPU_REDUSUM && g_op <= `RVV_FPU_CLASS) ||
                  (g_op >= `RVV_FPU_SGNJ &&
                   g_op <= `RVV_FPU_VFNCVTRTZXFW) ||
                  (g_op >= `RVV_FPU_VFWADD &&
                   g_op <= `RVV_FPU_VFWSUBW))) begin
                $display("FAIL entry %0d: funct6=%02h yields op %0d, outside the ALU, MDU, FPU and masklog ranges",
                         i, gr[i][20:15], g_op);
                errors = errors + 1;
            end
        end

        //--- 3: full sweep of all form x funct6; nothing outside the table
        //      may resolve, and every listed space resolves at its predicate.
        nrej = 0;
        for (form = 0; form < 8; form = form + 1) begin
            for (f6 = 0; f6 < 64; f6 = f6 + 1) begin
                if (!aq_any(f3_of(form), f6[5:0])) begin
                    for (vs2sel = 0; vs2sel < 3; vs2sel = vs2sel + 1) begin
                        for (vs1sel = 0; vs1sel < 8; vs1sel = vs1sel + 1) begin
                            lookup(f3_of(form), f6[5:0], 1'b1,
                                   vs2sel == 0 ? 5'd0 : (vs2sel == 1 ? 5'd31 : 5'd2),
                                   5'd0 + vs1sel[4:0]);
                            if (sel !== 9'd0) begin
                                $display("FAIL reserved encoding executes: form=%03b funct6=%02h vs2=%0d vs1=%0d -> op %0d",
                                         f3_of(form), f6[5:0], xvs2, xvs1, sel[7:0]);
                                errors = errors + 1;
                            end
                            nrej = nrej + 1;
                        end
                    end
                end else begin
                    idx = aq_find_first(f3_of(form), f6[5:0]);
                    is_sel = op_is_sel(gr[idx][7:0]);
                    if (is_sel) begin
                        // Selector space: every listed selector resolves to
                        // some operation, and unallocated selector 31 rejects.
                        lookup(f3_of(form), f6[5:0], 1'b1, 5'd2, gr[idx][12:8]);
                        if (sel[8] !== 1'b1) begin
                            $display("FAIL selector rejects: form=%03b funct6=%02h vs1=%0d",
                                     f3_of(form), f6[5:0], gr[idx][12:8]);
                            errors = errors + 1;
                        end else nsup = nsup + 1;
                        lookup(f3_of(form), f6[5:0], 1'b1, 5'd2, 5'd31);
                        if (sel !== 9'd0) begin
                            $display("FAIL unallocated selector executes: form=%03b funct6=%02h -> %0d",
                                     f3_of(form), f6[5:0], sel[7:0]);
                            errors = errors + 1;
                        end else nrej = nrej + 1;
                    end else begin
                        lookup(f3_of(form), f6[5:0], aq_vm_for(gr[idx][14:13]),
                               gr[idx][12:8] == 5'd0 ? 5'd0 : 5'd2, 5'd3);
                        if (sel !== {1'b1, gr[idx][7:0]}) begin
                            $display("FAIL listed encoding does not execute: form=%03b funct6=%02h",
                                     f3_of(form), f6[5:0]);
                            errors = errors + 1;
                        end else begin
                            nsup = nsup + 1;
                        end
                    end
                end
            end
        end

        //--- 4: OPMVV and OPMVX must agree wherever both are listed
        for (f6 = 0; f6 < 64; f6 = f6 + 1) begin
            if (aq_any(3'b010, f6[5:0]) && aq_any(3'b110, f6[5:0]) &&
                f6 != 6'h10) begin
                idx = aq_find_first(3'b010, f6[5:0]);
                if (gr[idx][7:0] != `RVV_ALU_VZEXT &&
                    gr[idx][7:0] != `RVV_ALU_VSEXT) begin
                    lookup(3'b010, f6[5:0], 1'b1, 5'd2, 5'd3);
                    g_op = 8'd0; g_op = sel[7:0];
                    lookup(3'b110, f6[5:0], 1'b1, 5'd2, 5'd3);
                    if (sel[8] !== 1'b1 || sel[7:0] !== g_op) begin
                        $display("FAIL funct6=%02h maps to %02h for OPMVV and %02h/%b for OPMVX",
                                 f6, g_op, sel[7:0], sel[8]);
                        errors = errors + 1;
                    end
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
