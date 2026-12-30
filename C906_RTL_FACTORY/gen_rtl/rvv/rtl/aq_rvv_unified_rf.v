//======================================================================
// aq_rvv_unified_rf.v -- core-level unified FPR + VRF storage
//
// One physical owner for the scalar FPR file (f0..f31, 32x64b) and the
// vector VRF (v0..v31, VLEN bits each, banked across four 64-bit banks).
//
//   * FPR: access through the legacy scalar back-end contract
//     (3 combinational reads + vec_fprd read + 1 write with same-cycle
//     write-through); each architectural f-register is one 64-bit row
//     with per-register clock-gating retained via gated_clk_cell.
//   * VRF: four 64-bit banks, 1R1W each, using the P2u address map
//     (aq_rvv_math_rf_map).  Vector rows 8..8+8*NBEATS-1 live in the
//     banked arrays; rows 0..7 alias the FPR rows so descriptors with
//     is_fp=1 are addressable through the same vector port.
//
// The FPR and VRF storage share this module but keep independent
// architectural state.  Simultaneous scalar FPR writes and vector VRF
// writes are supported: each FPR register has its own write enable and
// vector bank writes only update the banked VRF rows for row >= 8.
// (A vector-port write targeting row < 8 is also accepted and merges
// with the scalar write, scalar taking priority on the same register.)
//======================================================================
module aq_rvv_unified_rf #(
    parameter VLEN   = 128,
    parameter NBEATS = VLEN / 64,
    parameter ROW_W  = 6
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
    // vector port (P2u absolute row map: rows 0..7 FPR, rows >=8 VRF)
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
    // FPR storage: 32 packed 64-bit rows, per-register clock gating.
    // The flattened vectors make the four combinational read ports and
    // the same-cycle write-through bypass independent of the storage.
    // -----------------------------------------------------------------
    reg  [2047:0] fpr_q;
    wire [31:0]   fpr_we;
    wire [2047:0] fpr_din_flat;
    wire [2047:0] fpr_eff_flat;

    wire [4*ROW_W-1:0] vwr_rows = vec_wr_row;
    wire [255:0]       vwr_datas = vec_wr_data;
    genvar gi;
    generate
        for (gi = 0; gi < 32; gi = gi + 1) begin : g_fpr
            localparam integer   BANK  = gi % 4;
            localparam [4:0]     REGID = gi;
            localparam [ROW_W-1:0] ROWID = gi / 4;
            wire [ROW_W-1:0] bank_wr_row = vwr_rows[BANK*ROW_W +: ROW_W];
            wire [63:0]      bank_wr_dat = vwr_datas[BANK*64 +: 64];
            wire scalar_hit = fpr_wb_vld && (fpr_wb_reg == REGID);
            wire vec_hit    = vec_we[BANK] && (bank_wr_row == ROWID);
            assign fpr_we[gi] = scalar_hit | vec_hit;
            assign fpr_din_flat[gi*64 +: 64] =
                scalar_hit ? fpr_wb_data : bank_wr_dat;
            assign fpr_eff_flat[gi*64 +: 64] =
                fpr_we[gi] ? fpr_din_flat[gi*64 +: 64]
                           : fpr_q[gi*64 +: 64];
        end
    endgenerate

    // Keep the legacy clock-gating cell in the path (the library cell is
    // transparent in this RTL, but the structural intent matches the
    // old VIDU FPR file).
    wire fpr_any_we = |fpr_we;
    wire fpr_clk;
    gated_clk_cell x_fpr_clk (
        .clk_in             (forever_cpuclk    ),
        .clk_out            (fpr_clk           ),
        .external_en        (1'b0              ),
        .global_en          (cp0_yy_clk_en     ),
        .local_en           (fpr_any_we        ),
        .module_en          (cp0_idu_icg_en    ),
        .pad_yy_icg_scan_en (pad_yy_icg_scan_en)
    );

    integer fi;
    always @(posedge fpr_clk) begin
        for (fi = 0; fi < 32; fi = fi + 1)
            if (fpr_we[fi])
                fpr_q[fi*64 +: 64] <= fpr_din_flat[fi*64 +: 64];
    end

    // Scalar reads: combinational, including same-cycle write-through.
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

    wire [63:0] rd_fpr_data0 =
        fpr_eff_flat[{rd_fpr0, 6'b0} +: 64];
    wire [63:0] rd_fpr_data1 =
        fpr_eff_flat[{rd_fpr1, 6'b0} +: 64];
    wire [63:0] rd_fpr_data2 =
        fpr_eff_flat[{rd_fpr2, 6'b0} +: 64];
    wire [63:0] rd_fpr_data3 =
        fpr_eff_flat[{rd_fpr3, 6'b0} +: 64];

    assign vec_rd_data[0*64 +: 64] = vec_rd_en[0] ?
        ((rd_row0 < ROW8) ? rd_fpr_data0 : vrf0[rd_vrow0]) : 64'd0;
    assign vec_rd_data[1*64 +: 64] = vec_rd_en[1] ?
        ((rd_row1 < ROW8) ? rd_fpr_data1 : vrf1[rd_vrow1]) : 64'd0;
    assign vec_rd_data[2*64 +: 64] = vec_rd_en[2] ?
        ((rd_row2 < ROW8) ? rd_fpr_data2 : vrf2[rd_vrow2]) : 64'd0;
    assign vec_rd_data[3*64 +: 64] = vec_rd_en[3] ?
        ((rd_row3 < ROW8) ? rd_fpr_data3 : vrf3[rd_vrow3]) : 64'd0;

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
endmodule
