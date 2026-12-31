`timescale 1ns/1ps
`include "aq_idu_cfig.h"

//------------------------------------------------------------------------------
// aq_idu_id_decd integration test
//
// Checks that the vector decode class reaches the dispatch data (EU/func/
// operand valids/register fields) and that the shared 0x07/0x27 opcode space
// is split correctly between scalar FP and vector memory.  With misa.V
// hardwired 0 every vector opcode must still raise illegal-instruction.
//------------------------------------------------------------------------------
module tb_aq_idu_id_decd;

reg             cskyee, ucme, vill, vl_zero, dbgon;
reg             misa_v;
reg  [1:0]      fs, vs, priv;
reg  [2:0]      frm;
reg  [6:0]      vstart;
reg  [31:0]     inst;
reg  [2:0]      vlmul, vsew;

wire [264:0]    decd;
wire [264:0]    decd_en;
integer         errors;

aq_idu_id_decd dut (
    .cp0_idu_cskyee(cskyee), .cp0_idu_frm(frm), .cp0_idu_fs(fs),
    .cp0_idu_ucme(ucme), .cp0_idu_vill(vill), .cp0_idu_vl_zero(vl_zero),
    .cp0_idu_vs(vs), .cp0_idu_vstart(vstart), .cp0_yy_priv_mode(priv),
    .dp_decd_inst(inst), .dp_decd_vlmul(vlmul), .dp_decd_vsew(vsew),
    .rtu_yy_xx_dbgon(dbgon), .rvv_misa_vector(misa_v),
    .decd_dp_inst_data(decd)
);

// Architectural cut-over view: the core enables RVV_MISA_V_EN=1 and then
// relies on mstatus.VS plus the RVV 1.0 legal-encoding mask.
aq_idu_id_decd #(.RVV_MISA_V_EN(1'b1)) dut_en (
    .cp0_idu_cskyee(cskyee), .cp0_idu_frm(frm), .cp0_idu_fs(fs),
    .cp0_idu_ucme(ucme), .cp0_idu_vill(vill), .cp0_idu_vl_zero(vl_zero),
    .cp0_idu_vs(vs), .cp0_idu_vstart(vstart), .cp0_yy_priv_mode(priv),
    .dp_decd_inst(inst), .dp_decd_vlmul(vlmul), .dp_decd_vsew(vsew),
    .rtu_yy_xx_dbgon(dbgon), .rvv_misa_vector(misa_v),
    .decd_dp_inst_data(decd_en)
);

`define F_EU    decd[`IDU_EU:`IDU_EU-9]
`define F_FUNC  decd[`IDU_FUNC:`IDU_FUNC-19]
`define F_ILL   decd[`IDU_ILLEGAL]
`define F_DSTV  decd[`IDU_DSTV_VLD]
`define F_DSTL  decd[`IDU_DSTV_LATE_VLD]
`define F_DSTE  decd[`IDU_DSTE_VLD]
`define F_DST0  decd[`IDU_DST0_VLD]
`define F_DSTF  decd[`IDU_DSTF_VLD]
`define F_SRCV0 decd[`IDU_SRCV0_VLD]
`define F_SRCV1 decd[`IDU_SRCV1_VLD]
`define F_SRCV2 decd[`IDU_SRCV2_VLD]
`define F_SRCVM decd[`IDU_SRCVM_VLD]
`define F_SRC0  decd[`IDU_SRC0_VLD]
`define F_SRC1  decd[`IDU_SRC1_VLD]
`define F_SRC1I decd[`IDU_SRC1_IMM_VLD]
`define F_SRCF1 decd[`IDU_SRCF1_VLD]
`define F_DSTVR decd[`IDU_DSTV_REG:`IDU_DSTV_REG-4]
`define F_SRCV0R decd[`IDU_SRCV0_REG:`IDU_SRCV0_REG-4]
`define F_SRCV1R decd[`IDU_SRCV1_REG:`IDU_SRCV1_REG-4]
`define F_SRCV2R decd[`IDU_SRCV2_REG:`IDU_SRCV2_REG-4]
`define F_SRC0R decd[`IDU_SRC0_REG:`IDU_SRC0_REG-5]
`define F_SRC1R decd[`IDU_SRC1_REG:`IDU_SRC1_REG-5]

task defaults;
    begin
        cskyee = 1'b0; frm = 3'd0; fs = 2'b11; ucme = 1'b0;
        vill = 1'b0; vl_zero = 1'b0; vs = 2'b11; vstart = 7'd0;
        misa_v = 1'b1;
        priv = 2'b11; dbgon = 1'b0; vlmul = 3'd0; vsew = 3'd2;
    end
endtask

task check;
    input [255:0] nm;
    input         e_ill;
    input [9:0]   e_eu;
    input [19:0]  e_func;
    begin
        #1;
        if (`F_ILL !== e_ill || `F_EU !== e_eu || `F_FUNC !== e_func) begin
            $display("FAIL %0s: ill=%b/%b eu=%h/%h func=%h/%h",
                     nm, `F_ILL, e_ill, `F_EU, e_eu, `F_FUNC, e_func);
            errors = errors + 1;
        end
    end
endtask

initial begin
    errors = 0;
    defaults();

    // scalar integer stays on the ALU path
    inst = 32'h00110093;  // addi x1,x2,1
    check("addi", 0, `EU_ALU, `FUNC_ADD);

    // scalar FP load must not be claimed by the vector memory decoder
    inst = 32'h00012087;  // flw f1,0(x2)
    check("flw", 0, `EU_FLSU, `FUNC_FLW);

    // Compressed FP loads share the decoded FPR destination with the FLSU
    // writeback.  Raw inst[11:7] holds rs1'/immediate bits (0x239c -> 7), not
    // rd' (7 -> f15); leaving 7 there strands WBT entry 7 forever.
    inst = 32'h239c;  // c.fld fa5, ... (rd'=7 -> f15)
    check("c.fld", 0, `EU_FLSU, `FUNC_C_FLD);
    #1;
    if (`F_DSTF !== 1'b1 || `F_DSTVR !== 5'd15) begin
        $display("FAIL c.fld fields: dstf=%b dstv=%0d", `F_DSTF, `F_DSTVR);
        errors = errors + 1;
    end

    inst = 32'h2702;  // c.fldsp f14, 0(sp)
    #1;
    if (`F_DSTF !== 1'b1 || `F_DSTVR !== 5'd14) begin
        $display("FAIL c.fldsp fields: dstf=%b dstv=%0d", `F_DSTF, `F_DSTVR);
        errors = errors + 1;
    end

    // scalar store
    inst = 32'h00112023;  // sw x1,0(x2)
    check("sw", 0, `EU_LSU, `FUNC_SW);

    // vadd.vv: vector data must be present even while misa.V traps it
    inst = 32'h022180d7;
    check("vadd.vv trap", 1, `EU_VALU, {3'b000,6'h00,1'b1,5'd3,5'b0});
    #1;
    if ({`F_DSTV,`F_SRCV0,`F_SRCV1,`F_SRCV2,`F_SRCVM} !== 5'b11100 ||
        `F_DSTVR !== 5'd1 || `F_SRCV0R !== 5'd2 || `F_SRCV1R !== 5'd3) begin
        $display("FAIL vadd.vv fields: dv=%b s0=%b s1=%b s2=%b sm=%b dst=%0d s0r=%0d s1r=%0d",
                 `F_DSTV,`F_SRCV0,`F_SRCV1,`F_SRCV2,`F_SRCVM,
                 `F_DSTVR,`F_SRCV0R,`F_SRCV1R);
        errors = errors + 1;
    end

    // masked vadd.vv reads vd (merge) and v0
    inst = 32'h022180d7 & ~(32'h1 << 25);
    #1;
    if (`F_SRCV2 !== 1'b1 || `F_SRCVM !== 1'b1) begin
        $display("FAIL vadd.vv masked: s2=%b sm=%b", `F_SRCV2, `F_SRCVM);
        errors = errors + 1;
    end

    // vle32.v: vector load, base in src1, destination in dstv
    inst = 32'h02056087;
    // The func field for a vector access is the LSU's 0.7.1 encoding with FVLS
    // set (aq_lsu_dc.v:1436 reads that bit to decide it is a vector access at
    // all), not our micro-op word.  e32 unit-stride load is FUNC_VLWU.
    check("vle32.v trap", 1, `EU_VLSU, `FUNC_VLWU);
    #1;
    if ({`F_DSTV,`F_SRC1,`F_SRCV0} !== 3'b110 || `F_DSTVR !== 5'd1 ||
        `F_SRC1R !== 6'd10) begin
        $display("FAIL vle32 fields: dv=%b s1=%b s0=%b dst=%0d rs1=%0d",
                 `F_DSTV,`F_SRC1,`F_SRCV0,`F_DSTVR,`F_SRC1R);
        errors = errors + 1;
    end

    // vse8.v: store data is vs3 at inst[11:7].  The func width is the
    // instruction's own EEW (M2), so FUNC_VSB pins the byte width whatever
    // vtype the case runs at; vtype stays e8 here so the encoding is the
    // simplest legal one.
    inst = 32'h020500a7;
    vsew = 3'd0;
    check("vse8.v trap", 1, `EU_VLSU, `FUNC_VSB);
    #1;
    if (`F_DSTV !== 1'b0 || `F_SRCV1 !== 1'b1 || `F_SRCV1R !== 5'd1) begin
        $display("FAIL vse8 fields: dv=%b s1=%b s1r=%0d", `F_DSTV,`F_SRCV1,`F_SRCV1R);
        errors = errors + 1;
    end

    // vsetvli: EU=CP0, FUNC_VSETVLI, scalar destination and rs1 source
    inst = 32'h0c007057;
    check("vsetvli trap", 1, `EU_CP0, `FUNC_VSETVLI);
    #1;
    if (`F_DST0 !== 1'b1 || `F_SRC1 !== 1'b1 || `F_SRC1I !== 1'b0) begin
        $display("FAIL vsetvli operands: d0=%b s1=%b si=%b", `F_DST0,`F_SRC1,`F_SRC1I);
        errors = errors + 1;
    end

    // vsetivli: uimm5 is the AVL source
    inst = 32'hcd03f057;  // vsetivli x0, 7, e32,m1
    check("vsetivli trap", 1, `EU_CP0, `FUNC_VSETVLI);
    #1;
    if (`F_DST0 !== 1'b1 || `F_SRC1I !== 1'b1 || `F_SRC1 !== 1'b0 ||
        decd[`IDU_SRC1_IMM:`IDU_SRC1_IMM-63] !== 64'd7) begin
        $display("FAIL vsetivli operands: d0=%b si=%b s1=%b imm=%0d",
                 `F_DST0,`F_SRC1I,`F_SRC1,
                 decd[`IDU_SRC1_IMM:`IDU_SRC1_IMM-63]);
        errors = errors + 1;
    end

    // OPIVI immediate extension: gather offset is unsigned, arithmetic is signed
    inst = 32'h00000000 | (6'h0c << 26) | (1'b1 << 25) | (5'd2 << 20) |
           (5'd31 << 15) | (3'b011 << 12) | (5'd4 << 7) | 7'b1010111;
    #1;
    if (decd[`IDU_SRC1_IMM:`IDU_SRC1_IMM-63] !== 64'h0000_0000_0000_001f) begin
        $display("FAIL vrgather.vi uimm: %h", decd[`IDU_SRC1_IMM:`IDU_SRC1_IMM-63]);
        errors = errors + 1;
    end
    inst = (6'h00 << 26) | (1'b1 << 25) | (5'd2 << 20) |
           (5'd31 << 15) | (3'b011 << 12) | (5'd4 << 7) | 7'b1010111;
    #1;
    if (decd[`IDU_SRC1_IMM:`IDU_SRC1_IMM-63] !== 64'hffff_ffff_ffff_ffff) begin
        $display("FAIL vadd.vi simm: %h", decd[`IDU_SRC1_IMM:`IDU_SRC1_IMM-63]);
        errors = errors + 1;
    end

    // With RVV_MISA_V_EN=1 (the core instantiation), a legal RVV 1.0 op
    // reaches dispatch when mstatus.VS != Off and still traps when VS=Off.
    inst = 32'h022180d7;  // vadd.vv v1,v2,v3
    vs = 2'b11; vill = 1'b0; #1;
    if (decd_en[`IDU_ILLEGAL] !== 1'b0) begin
        $display("FAIL enabled vadd.vv: ill=%b", decd_en[`IDU_ILLEGAL]);
        errors = errors + 1;
    end
    vs = 2'b00; #1;
    if (decd_en[`IDU_ILLEGAL] !== 1'b1) begin
        $display("FAIL VS=Off vadd.vv: ill=%b", decd_en[`IDU_ILLEGAL]);
        errors = errors + 1;
    end
    vs = 2'b11;
    // With the runtime capability switch off, V is not advertised and the
    // decoder traps vector opcodes even when mstatus.VS is written.
    misa_v = 1'b0; #1;
    if (decd_en[`IDU_ILLEGAL] !== 1'b1) begin
        $display("FAIL misa.V=0 vadd.vv: ill=%b", decd_en[`IDU_ILLEGAL]);
        errors = errors + 1;
    end
    misa_v = 1'b1;

    if (errors == 0) $display("PASS: aq_idu_id_decd vector dispatch");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

endmodule
