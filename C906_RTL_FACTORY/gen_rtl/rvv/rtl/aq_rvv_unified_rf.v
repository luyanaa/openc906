//======================================================================
// aq_rvv_unified_rf.v -- core-level unified FPR + VRF storage
//
// One physical owner for the scalar FPR file (f0..f31, 32x64b) and the
// vector VRF (v0..v31, VLEN bits each, banked across four 64-bit banks).
//
//   * FPR: access through the legacy scalar back-end contract
//     (3 combinational reads + vec_fprd read + 1 write with same-cycle
//     write-through); each architectural f-register is one 64-bit row
//     behind its own per-register gated_clk_cell (legacy
//     aq_vidu_vid_gpr_reg_fp shape: local_en = that register's scalar
//     write enable).
//   * VRF: four 64-bit banks, 1R1W each, using the P2u address map
//     (aq_rvv_math_rf_map).  Vector rows 8..8+8*NBEATS-1 live in the
//     banked arrays.
//
// Read/write-port semantics (2e34 split; the write-through merge that
// used to feed vector reads of FPR rows closed a structural combinational
// loop through the math engine's writeback path):
//
//   port                     write-through
//   -----------------------  -------------------------------------------
//   scalar FPR reads         legacy scalar-write write-through
//                            (fpr_wb only)
//   vector reads of rows <8  committed fpr_q ONLY (no bypass of any kind);
//                            illegal by contract, see assertions below
//   vector VRF reads (row>=8) bank reads, unchanged
//   vector RAW forwarding    owned by the operand collector's clocked
//                            capture bypass (aq_rvv_op_collector)
//
// Vector-port accesses of rows 0..7 (the FPR aliases) are ILLEGAL: every
// descriptor the core generates has is_fp=0 (rows >= 8), the scalar-FP
// crossing uses the dedicated fpr_wb/fpr_vec_rd ports, and vector
// scalar-destination moves write through rvv_swb -> fpr_wb.  Simulation
// assertions below fire on any vector read or write of rows < 8.  The
// hardware behavior independent of the assertions: reads return the
// committed register value, writes are dropped (they cannot corrupt
// architectural FPR state).
//
// The FPR and VRF storage share this module but keep independent
// architectural state.  Simultaneous scalar FPR writes and vector VRF
// writes are supported.
//======================================================================
module aq_rvv_unified_rf #(
    parameter VLEN   = 128,
    parameter NBEATS = VLEN / 64,
    parameter ROW_W  = 6,
    // Simulation assertions that vector-port accesses never target the
    // FPR rows.  Unit benches that deliberately probe the documented
    // illegal-access behavior instantiate with ASSERT_EN=0.
    parameter ASSERT_EN = 1
)(
    input                    forever_cpuclk,
    input                    cp0_idu_icg_en,
    input                    cp0_yy_clk_en,
    input                    pad_yy_icg_scan_en,
    // scalar FPR port set (legacy aq_vidu_vid_rf_backend contract)
    input      [4:0]         fpr_src0_reg,
    input      [4:0]         fpr_src1_reg,
    input      [4:0]         fpr_src2_reg,
    input      [4:0]         fpr_vec_rd_addr,
    output     [63:0]        fpr_src0_data,
    output     [63:0]        fpr_src1_data,
    output     [63:0]        fpr_src2_data,
    output     [63:0]        fpr_vec_rd_data,
    input                    fpr_wb_vld,
    input      [4:0]         fpr_wb_reg,
    input      [63:0]        fpr_wb_data,
    // vector port (P2u absolute row map: rows 0..7 FPR alias, rows >=8 VRF)
    input      [3:0]         vec_rd_en,
    input      [4*ROW_W-1:0] vec_rd_row,
    output     [255:0]       vec_rd_data,
    input      [3:0]         vec_we,
    input      [4*ROW_W-1:0] vec_wr_row,
    input      [255:0]       vec_wr_data
);
    localparam integer VROWS = 8 * NBEATS;
    localparam [ROW_W-1:0] ROW8 = 8;

    // -----------------------------------------------------------------
    // FPR storage: 32 rows, one per architectural register, each behind
    // its own gated clock cell (per-register clock gating, the legacy
    // aq_vidu_vid_gpr_reg_fp structure).  The only write source is the
    // scalar FPR writeback port; vector-port writes never reach this
    // storage.  No reset: architectural FP state is undefined at reset.
    // The explicit write-enable test inside the clocked block is
    // required: the RTL gated_clk_cell model is transparent, so the
    // clock fires every cycle in simulation.
    // -----------------------------------------------------------------
    wire [2047:0] fpr_q_flat;
    wire [2047:0] fpr_eff_flat;

    genvar gi;
    generate
        for (gi = 0; gi < 32; gi = gi + 1) begin : g_fpr
            localparam [4:0] REGID = gi[4:0];
            reg  [63:0] q;
            wire        clk;
            wire        we = fpr_wb_vld && (fpr_wb_reg == REGID);
            gated_clk_cell x_reg_gated_clk (
                .clk_in             (forever_cpuclk    ),
                .clk_out            (clk               ),
                .external_en        (1'b0              ),
                .global_en          (cp0_yy_clk_en     ),
                .local_en           (we                ),
                .module_en          (cp0_idu_icg_en    ),
                .pad_yy_icg_scan_en (pad_yy_icg_scan_en)
            );
            always @(posedge clk) begin
                if (we)
                    q <= fpr_wb_data;
            end
            assign fpr_q_flat[gi*64 +: 64] = q;
            // Scalar write-through: same-cycle scalar writes bypass onto
            // the scalar read ports.  Nothing else ever merges in.
            assign fpr_eff_flat[gi*64 +: 64] = we ? fpr_wb_data : q;
        end
    endgenerate

    // Scalar reads: combinational, including scalar same-cycle
    // write-through.
    assign fpr_src0_data    = fpr_eff_flat[{fpr_src0_reg, 6'b0} +: 64];
    assign fpr_src1_data    = fpr_eff_flat[{fpr_src1_reg, 6'b0} +: 64];
    assign fpr_src2_data    = fpr_eff_flat[{fpr_src2_reg, 6'b0} +: 64];
    assign fpr_vec_rd_data  = fpr_eff_flat[{fpr_vec_rd_addr, 6'b0} +: 64];

    // -----------------------------------------------------------------
    // VRF storage: four 64-bit banks, 1R1W per bank.
    // Bank row 0..VROWS-1 maps to absolute map row 8..8+VROWS-1.
    // -----------------------------------------------------------------
    reg [63:0] vrf0 [0:VROWS-1];
    reg [63:0] vrf1 [0:VROWS-1];
    reg [63:0] vrf2 [0:VROWS-1];
    reg [63:0] vrf3 [0:VROWS-1];

    wire [ROW_W-1:0] rd_row0 = vec_rd_row[0*ROW_W +: ROW_W];
    wire [ROW_W-1:0] rd_row1 = vec_rd_row[1*ROW_W +: ROW_W];
    wire [ROW_W-1:0] rd_row2 = vec_rd_row[2*ROW_W +: ROW_W];
    wire [ROW_W-1:0] rd_row3 = vec_rd_row[3*ROW_W +: ROW_W];
    wire [ROW_W-1:0] wr_row0 = vec_wr_row[0*ROW_W +: ROW_W];
    wire [ROW_W-1:0] wr_row1 = vec_wr_row[1*ROW_W +: ROW_W];
    wire [ROW_W-1:0] wr_row2 = vec_wr_row[2*ROW_W +: ROW_W];
    wire [ROW_W-1:0] wr_row3 = vec_wr_row[3*ROW_W +: ROW_W];

    wire [ROW_W-1:0] rd_vrow0 = rd_row0 - {{(ROW_W-4){1'b0}}, 4'd8};
    wire [ROW_W-1:0] rd_vrow1 = rd_row1 - {{(ROW_W-4){1'b0}}, 4'd8};
    wire [ROW_W-1:0] rd_vrow2 = rd_row2 - {{(ROW_W-4){1'b0}}, 4'd8};
    wire [ROW_W-1:0] rd_vrow3 = rd_row3 - {{(ROW_W-4){1'b0}}, 4'd8};
    wire [ROW_W-1:0] wr_vrow0 = wr_row0 - {{(ROW_W-4){1'b0}}, 4'd8};
    wire [ROW_W-1:0] wr_vrow1 = wr_row1 - {{(ROW_W-4){1'b0}}, 4'd8};
    wire [ROW_W-1:0] wr_vrow2 = wr_row2 - {{(ROW_W-4){1'b0}}, 4'd8};
    wire [ROW_W-1:0] wr_vrow3 = wr_row3 - {{(ROW_W-4){1'b0}}, 4'd8};

    wire [4:0] rd_fpr0 = {rd_row0[2:0], 2'd0};
    wire [4:0] rd_fpr1 = {rd_row1[2:0], 2'd1};
    wire [4:0] rd_fpr2 = {rd_row2[2:0], 2'd2};
    wire [4:0] rd_fpr3 = {rd_row3[2:0], 2'd3};

    // Vector-port reads of FPR-alias rows return the COMMITTED register
    // value only: no scalar write-through, no vector write merge.  RAW
    // repair for vector operands belongs to the collector's clocked
    // bypass, keeping every vector-read path free of same-cycle write
    // data.
    wire [63:0] rd_fpr_data0 = fpr_q_flat[{rd_fpr0, 6'b0} +: 64];
    wire [63:0] rd_fpr_data1 = fpr_q_flat[{rd_fpr1, 6'b0} +: 64];
    wire [63:0] rd_fpr_data2 = fpr_q_flat[{rd_fpr2, 6'b0} +: 64];
    wire [63:0] rd_fpr_data3 = fpr_q_flat[{rd_fpr3, 6'b0} +: 64];

    assign vec_rd_data[0*64 +: 64] = vec_rd_en[0] ?
        ((rd_row0 < ROW8) ? rd_fpr_data0 : vrf0[rd_vrow0]) : 64'd0;
    assign vec_rd_data[1*64 +: 64] = vec_rd_en[1] ?
        ((rd_row1 < ROW8) ? rd_fpr_data1 : vrf1[rd_vrow1]) : 64'd0;
    assign vec_rd_data[2*64 +: 64] = vec_rd_en[2] ?
        ((rd_row2 < ROW8) ? rd_fpr_data2 : vrf2[rd_vrow2]) : 64'd0;
    assign vec_rd_data[3*64 +: 64] = vec_rd_en[3] ?
        ((rd_row3 < ROW8) ? rd_fpr_data3 : vrf3[rd_vrow3]) : 64'd0;

    // VRF bank writes.  Rows < 8 are the FPR aliases: a vector write
    // targeting them is dropped here (and is illegal, see assertions).
    always @(posedge forever_cpuclk) begin
        if (vec_we[0] && (wr_row0 >= ROW8))
            vrf0[wr_vrow0] <= vec_wr_data[0*64 +: 64];
        if (vec_we[1] && (wr_row1 >= ROW8))
            vrf1[wr_vrow1] <= vec_wr_data[1*64 +: 64];
        if (vec_we[2] && (wr_row2 >= ROW8))
            vrf2[wr_vrow2] <= vec_wr_data[2*64 +: 64];
        if (vec_we[3] && (wr_row3 >= ROW8))
            vrf3[wr_vrow3] <= vec_wr_data[3*64 +: 64];
    end

    // -----------------------------------------------------------------
    // Structural assertions: no vector operand descriptor may legally
    // access the FPR rows.  Qualified by the per-bank enables because
    // disabled banks carry zero row fields in normal operation.  The
    // hardware behavior above (committed read / dropped write) does not
    // depend on these assertions.
    // -----------------------------------------------------------------
    // synopsys translate_off
`ifndef SYNTHESIS
    generate
        if (ASSERT_EN) begin : g_assert
            integer ab;
            always @(posedge forever_cpuclk) begin
                for (ab = 0; ab < 4; ab = ab + 1) begin
                    if (vec_we[ab] && (vec_wr_row[ab*ROW_W +: ROW_W] < ROW8))
                        $fatal(1, "ERROR: aq_rvv_unified_rf: vector write targets FPR row (bank %0d row %0d); descriptors must use VRF rows", ab, vec_wr_row[ab*ROW_W +: ROW_W]);
                    if (vec_rd_en[ab] && (vec_rd_row[ab*ROW_W +: ROW_W] < ROW8))
                        $fatal(1, "ERROR: aq_rvv_unified_rf: vector read targets FPR row (bank %0d row %0d); descriptors must use VRF rows", ab, vec_rd_row[ab*ROW_W +: ROW_W]);
                end
            end
        end
    endgenerate
`endif
    // synopsys translate_on
endmodule
