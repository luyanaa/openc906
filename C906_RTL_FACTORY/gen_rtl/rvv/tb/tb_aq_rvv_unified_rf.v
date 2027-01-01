`timescale 1ns/1ps
//======================================================================
// tb_aq_rvv_unified_rf.v -- A6 unified FPR/VRF storage checks
//
// Checks the scalar FPR compatibility contract (3 combinational reads,
// vec_fprd read, same-cycle scalar-write write-through, registered write,
// f0/f31), vector 4-bank read/write through the P2u map, simultaneous
// scalar FPR and vector VRF writes, the 2e34 illegal vector-port FPR-row
// behavior (committed read only, dropped write, probed on an ASSERT_EN=0
// instance), and VLEN=256 row parameterization.  The reference map is the
// P2u folded-XOR map.
//======================================================================
module tb_aq_rvv_unified_rf;
    localparam VLEN = 128, NBEATS = 2, ROW_W = 6;
    localparam VLEN2 = 256, NBEATS2 = 4;

    reg clk, cp0_idu_icg_en, cp0_yy_clk_en, pad_yy_icg_scan_en;
    reg  [4:0] fpr_s0, fpr_s1, fpr_s2, fpr_va;
    reg  [4:0] fpr_wreg;
    reg  [63:0] fpr_wdata;
    reg         fpr_wvld;
    wire [63:0] fpr_d0, fpr_d1, fpr_d2, fpr_vd;

    reg  [3:0]  vec_rd_en, vec_we;
    reg  [4*ROW_W-1:0] vec_rd_row, vec_wr_row;
    reg  [255:0] vec_wr_data;
    wire [255:0] vec_rd_data;

    // VLEN=256 instance for parameter/row-range check.
    reg  [4:0] f2_wreg; reg [63:0] f2_wdata; reg f2_wvld;
    reg  [3:0] v2_we, v2_rd_en;
    reg  [4*ROW_W-1:0] v2_wr_row, v2_rd_row;
    reg  [255:0] v2_wr_data;
    wire [255:0] v2_rd_data;
    wire [63:0] f2_d0;

    // ASSERT_EN=0 instance: probing the documented illegal vector-port
    // FPR-row behavior (committed read, dropped write) requires driving
    // stimulus the assertions correctly forbid in the default instance.
    reg  [4:0] fn_wreg; reg [63:0] fn_wdata; reg fn_wvld;
    reg  [3:0] vn_we, vn_rd_en;
    reg  [4*ROW_W-1:0] vn_wr_row, vn_rd_row;
    reg  [255:0] vn_wr_data;
    wire [255:0] vn_rd_data;
    wire [63:0] fn_d0;

    aq_rvv_unified_rf #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W)) dut (
        .forever_cpuclk(clk),
        .cp0_idu_icg_en(cp0_idu_icg_en),
        .cp0_yy_clk_en(cp0_yy_clk_en),
        .pad_yy_icg_scan_en(pad_yy_icg_scan_en),
        .fpr_src0_reg(fpr_s0), .fpr_src1_reg(fpr_s1), .fpr_src2_reg(fpr_s2),
        .fpr_vec_rd_addr(fpr_va),
        .fpr_src0_data(fpr_d0), .fpr_src1_data(fpr_d1),
        .fpr_src2_data(fpr_d2), .fpr_vec_rd_data(fpr_vd),
        .fpr_wb_vld(fpr_wvld), .fpr_wb_reg(fpr_wreg), .fpr_wb_data(fpr_wdata),
        .vec_rd_en(vec_rd_en), .vec_rd_row(vec_rd_row), .vec_rd_data(vec_rd_data),
        .vec_we(vec_we), .vec_wr_row(vec_wr_row), .vec_wr_data(vec_wr_data));

    aq_rvv_unified_rf #(.VLEN(VLEN2), .NBEATS(NBEATS2), .ROW_W(ROW_W)) dut2 (
        .forever_cpuclk(clk),
        .cp0_idu_icg_en(cp0_idu_icg_en), .cp0_yy_clk_en(cp0_yy_clk_en),
        .pad_yy_icg_scan_en(pad_yy_icg_scan_en),
        .fpr_src0_reg(f2_wreg), .fpr_src1_reg(5'd0), .fpr_src2_reg(5'd0),
        .fpr_vec_rd_addr(f2_wreg),
        .fpr_src0_data(f2_d0), .fpr_src1_data(), .fpr_src2_data(),
        .fpr_vec_rd_data(),
        .fpr_wb_vld(f2_wvld), .fpr_wb_reg(f2_wreg), .fpr_wb_data(f2_wdata),
        .vec_rd_en(v2_rd_en), .vec_rd_row(v2_rd_row), .vec_rd_data(v2_rd_data),
        .vec_we(v2_we), .vec_wr_row(v2_wr_row), .vec_wr_data(v2_wr_data));

    aq_rvv_unified_rf #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W), .ASSERT_EN(0)) dutn (
        .forever_cpuclk(clk),
        .cp0_idu_icg_en(cp0_idu_icg_en), .cp0_yy_clk_en(cp0_yy_clk_en),
        .pad_yy_icg_scan_en(pad_yy_icg_scan_en),
        .fpr_src0_reg(fn_wreg), .fpr_src1_reg(5'd0), .fpr_src2_reg(5'd0),
        .fpr_vec_rd_addr(fn_wreg),
        .fpr_src0_data(fn_d0), .fpr_src1_data(), .fpr_src2_data(),
        .fpr_vec_rd_data(),
        .fpr_wb_vld(fn_wvld), .fpr_wb_reg(fn_wreg), .fpr_wb_data(fn_wdata),
        .vec_rd_en(vn_rd_en), .vec_rd_row(vn_rd_row), .vec_rd_data(vn_rd_data),
        .vec_we(vn_we), .vec_wr_row(vn_wr_row), .vec_wr_data(vn_wr_data));

    function [1:0] fbank; input [4:0] r; input [1:0] bt;
        begin fbank = r[1:0] ^ r[3:2] ^ {1'b0, r[4]} ^ {1'b0, bt[0]}; end
    endfunction
    function [ROW_W-1:0] frow; input [4:0] r; input [1:0] bt;
        begin frow = 8 + r[4:2] * NBEATS + bt; end
    endfunction
    function [ROW_W-1:0] frow2; input [4:0] r; input [1:0] bt;
        begin frow2 = 8 + r[4:2] * NBEATS2 + bt; end
    endfunction

    integer errors, checks, i;
    reg [63:0] got;
    reg [1:0] bk;
    reg [ROW_W-1:0] rw;

    task chk_reads;
        input [63:0] e0, e1, e2, ev;
        begin
            checks = checks + 4;
            if (fpr_d0 !== e0) begin $display("FAIL d0 got=%h exp=%h", fpr_d0, e0); errors = errors + 1; end
            if (fpr_d1 !== e1) begin $display("FAIL d1 got=%h exp=%h", fpr_d1, e1); errors = errors + 1; end
            if (fpr_d2 !== e2) begin $display("FAIL d2 got=%h exp=%h", fpr_d2, e2); errors = errors + 1; end
            if (fpr_vd !== ev) begin $display("FAIL vd got=%h exp=%h", fpr_vd, ev); errors = errors + 1; end
        end
    endtask

    initial clk = 0;
    always #5 clk = ~clk;

    initial begin
        errors = 0; checks = 0;
        cp0_idu_icg_en = 1; cp0_yy_clk_en = 1; pad_yy_icg_scan_en = 0;
        fpr_s0 = 0; fpr_s1 = 0; fpr_s2 = 0; fpr_va = 0;
        fpr_wvld = 0; fpr_wreg = 0; fpr_wdata = 0;
        vec_rd_en = 0; vec_rd_row = 0; vec_we = 0; vec_wr_row = 0; vec_wr_data = 0;
        f2_wvld = 0; f2_wreg = 0; f2_wdata = 0;
        v2_we = 0; v2_rd_en = 0; v2_wr_row = 0; v2_rd_row = 0; v2_wr_data = 0;
        fn_wvld = 0; fn_wreg = 0; fn_wdata = 0;
        vn_we = 0; vn_rd_en = 0; vn_wr_row = 0; vn_rd_row = 0; vn_wr_data = 0;

        // ---- scalar FPR write-through and three simultaneous reads
        @(negedge clk);
        fpr_wvld = 1; fpr_wreg = 5'd5; fpr_wdata = 64'h1111_2222_3333_4444;
        fpr_s0 = 5'd5; fpr_s1 = 5'd5; fpr_s2 = 5'd5; fpr_va = 5'd5;
        #1;
        chk_reads(64'h1111_2222_3333_4444, 64'h1111_2222_3333_4444,
                  64'h1111_2222_3333_4444, 64'h1111_2222_3333_4444);
        @(posedge clk); #1;
        chk_reads(64'h1111_2222_3333_4444, 64'h1111_2222_3333_4444,
                  64'h1111_2222_3333_4444, 64'h1111_2222_3333_4444);

        @(negedge clk);
        fpr_wvld = 1; fpr_wreg = 5'd31; fpr_wdata = 64'hdead_beef_0000_cafe;
        fpr_s0 = 5'd0; fpr_s1 = 5'd31; fpr_s2 = 5'd5; fpr_va = 5'd17;
        #1;
        chk_reads(64'bx, 64'hdead_beef_0000_cafe, 64'h1111_2222_3333_4444, 64'bx);
        @(posedge clk); #1;
        fpr_wvld = 0;
        fpr_s0 = 5'd31; fpr_s1 = 5'd5; fpr_s2 = 5'd31; fpr_va = 5'd5;
        #1;
        chk_reads(64'hdead_beef_0000_cafe, 64'h1111_2222_3333_4444,
                  64'hdead_beef_0000_cafe, 64'h1111_2222_3333_4444);

        // ---- vector 4-bank write/read using the folded-XOR map
        // Write all four banks in one cycle at row8+0 and row8+3.
        @(negedge clk);
        vec_we = 4'b1111;
        vec_wr_row = {6'd14, 6'd8, 6'd13, 6'd9};
        vec_wr_data = {64'h3333_3333_3333_3333, 64'h2222_2222_2222_2222,
                       64'h1111_1111_1111_1111, 64'h0000_0000_0000_0000};
        @(posedge clk); #1;
        vec_we = 4'b0000;
        vec_rd_en = 4'b1111;
        vec_rd_row = {6'd14, 6'd8, 6'd13, 6'd9};
        #1;
        if (vec_rd_data !== {64'h3333_3333_3333_3333, 64'h2222_2222_2222_2222,
                             64'h1111_1111_1111_1111, 64'h0000_0000_0000_0000}) begin
            $display("FAIL vrf read got=%h", vec_rd_data); errors = errors + 1;
        end
        checks = checks + 1;
        vec_rd_en = 4'b0000;

        // ---- simultaneous scalar FPR write and vector VRF write
        @(negedge clk);
        fpr_wvld = 1; fpr_wreg = 5'd9; fpr_wdata = 64'h0123_4567_89ab_cdef;
        vec_we = 4'b0101;
        vec_wr_row = {6'd0, 6'd10, 6'd0, 6'd12};
        vec_wr_data = {64'h0, 64'haaaa_aaaa_aaaa_aaaa, 64'h0,
                       64'hbbbb_bbbb_bbbb_bbbb};
        @(posedge clk); #1;
        fpr_wvld = 0; vec_we = 0;
        fpr_s0 = 5'd9; fpr_s1 = 5'd9; fpr_s2 = 5'd9; fpr_va = 5'd9;
        vec_rd_en = 4'b0101; vec_rd_row = {6'd0, 6'd10, 6'd0, 6'd12};
        #1;
        chk_reads(64'h0123_4567_89ab_cdef, 64'h0123_4567_89ab_cdef,
                  64'h0123_4567_89ab_cdef, 64'h0123_4567_89ab_cdef);
        if (vec_rd_data[0 +: 64] !== 64'hbbbb_bbbb_bbbb_bbbb ||
            vec_rd_data[128 +: 64] !== 64'haaaa_aaaa_aaaa_aaaa) begin
            $display("FAIL simultaneous write vrf=%h", vec_rd_data); errors = errors + 1;
        end
        checks = checks + 1;
        vec_rd_en = 0;

        // ---- 2e34 illegal vector-port FPR-row behavior (ASSERT_EN=0 inst)
        // bank 2, row 1 aliases f6.  A scalar write commits f6; a vector
        // read of row 1 in the SAME cycle as a second scalar write sees the
        // COMMITTED value only (no write-through); a vector write of row 1
        // is dropped (scalar-visible value unchanged).
        @(negedge clk);
        fn_wvld = 1; fn_wreg = 5'd6; fn_wdata = 64'hc001_c001_c001_c001;
        @(posedge clk); #1;
        fn_wvld = 0;
        // same-cycle scalar write of f6 + vector read of the f6 alias row
        @(negedge clk);
        fn_wvld = 1; fn_wreg = 5'd6; fn_wdata = 64'hbad0_bad0_bad0_bad0;
        vn_rd_en = 4'b0100; vn_rd_row = {6'd0, 6'd1, 6'd0, 6'd0};
        #1;
        if (vn_rd_data[128 +: 64] !== 64'hc001_c001_c001_c001) begin
            $display("FAIL vector FPR row read must be committed only %h",
                     vn_rd_data[128 +: 64]); errors = errors + 1;
        end
        checks = checks + 1;
        @(posedge clk); #1;
        fn_wvld = 0; vn_rd_en = 0;
        // scalar write-through still applies to the scalar ports
        @(negedge clk);
        fn_wvld = 1; fn_wreg = 5'd6; fn_wdata = 64'h1234_5678_9abc_def0;
        #1;
        if (fn_d0 !== 64'h1234_5678_9abc_def0) begin
            $display("FAIL scalar write-through on neg inst %h", fn_d0); errors = errors + 1;
        end
        checks = checks + 1;
        @(posedge clk); #1;
        fn_wvld = 0;
        // vector write of the f6 alias row is dropped
        @(negedge clk);
        vn_we = 4'b0100; vn_wr_row = {6'd0, 6'd1, 6'd0, 6'd0};
        vn_wr_data = {64'h0, 64'hfeed_face_cafe_beef, 64'h0, 64'h0};
        @(posedge clk); #1;
        vn_we = 0;
        if (fn_d0 !== 64'h1234_5678_9abc_def0) begin
            $display("FAIL vector FPR row write must be dropped %h", fn_d0); errors = errors + 1;
        end
        checks = checks + 1;
        // committed scalar value is visible through the vector read port
        vn_rd_en = 4'b0100; vn_rd_row = {6'd0, 6'd1, 6'd0, 6'd0};
        #1;
        if (vn_rd_data[128 +: 64] !== 64'h1234_5678_9abc_def0) begin
            $display("FAIL vector FPR row committed read %h",
                     vn_rd_data[128 +: 64]); errors = errors + 1;
        end
        checks = checks + 1;
        vn_rd_en = 0;

        // ---- VLEN=256 instance: f5 and top VRF row 8+7*4+3 = 39
        @(negedge clk);
        f2_wvld = 1; f2_wreg = 5'd5; f2_wdata = 64'h5555_aaaa_5555_aaaa;
        v2_we = 4'b1000; v2_wr_row = {6'd39, 6'd0, 6'd0, 6'd0};
        v2_wr_data = {64'h9999_8888_7777_6666, 64'h0, 64'h0, 64'h0};
        @(posedge clk); #1;
        f2_wvld = 0; v2_we = 0;
        v2_rd_en = 4'b1000; v2_rd_row = {6'd39, 6'd0, 6'd0, 6'd0};
        #1;
        if (f2_d0 !== 64'h5555_aaaa_5555_aaaa) begin
            $display("FAIL vlen256 fpr %h", f2_d0); errors = errors + 1;
        end
        if (v2_rd_data[192 +: 64] !== 64'h9999_8888_7777_6666) begin
            $display("FAIL vlen256 vrf %h", v2_rd_data); errors = errors + 1;
        end
        checks = checks + 2;

        if (errors == 0) $display("PASS: aq_rvv_unified_rf (%0d checks)", checks);
        else $display("FAIL: aq_rvv_unified_rf (%0d errors / %0d checks)", errors, checks);
        $finish;
    end
endmodule
