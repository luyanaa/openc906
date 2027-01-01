//======================================================================
// aq_rvv_op_collector.v -- P2u-2 double-buffered A/B/C operand collector
//
// One request carries three per-operand descriptors (vs2, vs1, vd-as-source)
// using the shared layout in aq_rvv_op_desc.vh.  Each descriptor maps to one
// of four 64-bit banks through the unified Math RF; the collector picks at
// most one row per bank each cycle, reads every operand sharing that row
// once, and latches the three operand values in a double buffer.
//
//  * two request slots: a ready operand can be held while the next request
//    is collected; issue order is preserved;
//  * scalar broadcast data is latched at request acceptance and held with
//    the operands (it never participates in RF reads);
//  * descriptor fields (tag, is_fp, reg, beat, use, eew/emul) are latched
//    with the request and returned unchanged with the operands;
//  * a tagged writeback descriptor matching a pending/captured operand
//    forwards the writeback data into the operand registers at the capture
//    posedge (the clocked bypass is the ONLY forwarding path); a writeback
//    with the same tag as the consumer is its own result and is never
//    forwarded onto that consumer's sources;
//  * the operand outputs are pure registered values: there is deliberately
//    NO combinational same-cycle output forwarding mux.  In the unified
//    math engine the writeback tag IS the consuming slot's own tag, so the
//    mux could never fire dynamically, yet it closed a structural
//    combinational loop wb_data -> op_a/b/c -> lane ALU -> write_data ->
//    wb_data that defeated static timing analysis (2e34);
//  * FPR/VRF descriptor bits stay separate; NaN-boxing and vector
//    tail/mask policy belong to the consumers.
//======================================================================
`ifndef RVV_OP_DESC_VH
`include "aq_rvv_op_desc.vh"
`endif
module aq_rvv_op_collector #(
    parameter VLEN   = 128,
    parameter NBEATS = VLEN / 64,
    parameter ROW_W  = 6,
    parameter TAG_W  = 4
)(
    input                    rvv_clk,
    input                    rst_b,
    input                    flush,
    // request: three descriptors + optional scalar broadcast
    input                    req_valid,
    input      [TAG_W-1:0]   req_tag,
    input      [`RVV_OP_W-1:0] req_desc_a,
    input      [`RVV_OP_W-1:0] req_desc_b,
    input      [`RVV_OP_W-1:0] req_desc_c,
    input                    req_scalar_en,
    input      [63:0]        req_scalar,
    output                   req_ready,
    // collected operands (oldest first)
    input                    op_ready,
    output                   op_valid,
    output     [TAG_W-1:0]   op_tag,
    output     [`RVV_OP_W-1:0] op_desc_a,
    output     [`RVV_OP_W-1:0] op_desc_b,
    output     [`RVV_OP_W-1:0] op_desc_c,
    output     [63:0]        op_a,
    output     [63:0]        op_b,
    output     [63:0]        op_c,
    output                   op_scalar_en,
    output     [63:0]        op_scalar,
    output                   busy,
    // one read per bank, data returned combinationally
    output     [3:0]         rf_rd_en,
    output     [4*ROW_W-1:0] rf_rd_row,
    input      [255:0]       rf_rd_data,
    // unified tagged writeback forwarding
    input                    wb_valid,
    input      [TAG_W-1:0]   wb_tag,
    input      [`RVV_OP_W-1:0] wb_desc,
    input      [63:0]        wb_data
);
    localparam DESC_W = `RVV_OP_W;

    // slot state packed by slot and operand:
    //   slot 0: operands 0..2, slot 1: operands 3..5
    reg        [1:0]   s_valid;
    reg        [5:0]   s_done;      // one bit per (slot,operand)
    reg        [6*DESC_W-1:0] s_desc; // full descriptor per (slot,operand)
    reg        [383:0] s_data;      // 64 bits per (slot,operand)
    reg        [1:0]   s_scalar_en;
    reg        [127:0] s_scalar;
    reg        [2*TAG_W-1:0] s_tag;

    // Tagged writeback match: physical RF coordinates only (the descriptor's
    // eew/emul metadata and use bit do not change the storage location), and
    // not the consumer's own result (equal tag).
    // All inputs are explicit arguments: simulators only re-evaluate a
    // continuous function assignment when its arguments change, and wb_valid
    // can change without the descriptor/tag changing.
    function automatic wb_match;
        input              wb_valid_i;
        input [TAG_W-1:0]  wb_tag_i;
        input [DESC_W-1:0] wb_desc_i;
        input [DESC_W-1:0] desc;
        input [TAG_W-1:0]  slot_tag;
        begin
            wb_match = wb_valid_i &&
                       (wb_tag_i != slot_tag) &&
                       (wb_desc_i[4:0] == desc[4:0]) &&
                       (wb_desc_i[5] == desc[5]) &&
                       (wb_desc_i[7:6] == desc[7:6]);
        end
    endfunction
    function automatic [63:0] bank_data;
        input [1:0] b;
        begin
            case (b)
                2'd0: bank_data = rf_rd_data[0*64 +: 64];
                2'd1: bank_data = rf_rd_data[1*64 +: 64];
                2'd2: bank_data = rf_rd_data[2*64 +: 64];
                default: bank_data = rf_rd_data[3*64 +: 64];
            endcase
        end
    endfunction

    // oldest occupied slot, then oldest incomplete slot for collection
    wire op_slot = s_valid[0] ? 1'b0 : 1'b1;
    wire op_has  = s_valid[0] | s_valid[1];
    wire op_done = (op_slot == 1'b0) ? (s_done[0*3 +: 3] == 3'b111) :
                                      (s_done[1*3 +: 3] == 3'b111);
    assign op_valid = op_has & op_done;
    assign busy = |s_valid;
    // PRESERVE SLOT ORDER: slot0 is older than slot1.  A new request may
    // only enter slot1; do not refill slot0 while slot1 still holds a
    // younger request (which would let the younger request be emitted
    // first).
    assign req_ready = ~s_valid[1];
    wire ins_slot = ~s_valid[0] ? 1'b0 : 1'b1;

    wire sch_en = (s_valid[0] && (s_done[0*3 +: 3] != 3'b111)) ||
                  (!s_valid[0] && s_valid[1] && (s_done[1*3 +: 3] != 3'b111));
    wire sch_slot = (s_valid[0] && (s_done[0*3 +: 3] != 3'b111)) ? 1'b0 : 1'b1;

    wire [DESC_W-1:0] sch_desc_a = s_desc[(sch_slot*3 + 0)*DESC_W +: DESC_W];
    wire [DESC_W-1:0] sch_desc_b = s_desc[(sch_slot*3 + 1)*DESC_W +: DESC_W];
    wire [DESC_W-1:0] sch_desc_c = s_desc[(sch_slot*3 + 2)*DESC_W +: DESC_W];
    wire [2:0] sch_fp = {sch_desc_c[5], sch_desc_b[5], sch_desc_a[5]};
    wire [14:0] sch_reg = {sch_desc_c[4:0], sch_desc_b[4:0], sch_desc_a[4:0]};
    wire [5:0] sch_beat = {sch_desc_c[7:6], sch_desc_b[7:6], sch_desc_a[7:6]};
    wire [TAG_W-1:0] sch_tag = s_tag[sch_slot*TAG_W +: TAG_W];

    wire [1:0] map_bank_a, map_bank_b, map_bank_c;
    wire [ROW_W-1:0] map_row_a, map_row_b, map_row_c;
    aq_rvv_math_rf_map #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W)) ma(
        .is_fp(sch_fp[0]), .reg_id(sch_reg[0*5 +: 5]), .beat(sch_beat[0*2 +: 2]),
        .bank(map_bank_a), .row(map_row_a));
    aq_rvv_math_rf_map #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W)) mb(
        .is_fp(sch_fp[1]), .reg_id(sch_reg[1*5 +: 5]), .beat(sch_beat[1*2 +: 2]),
        .bank(map_bank_b), .row(map_row_b));
    aq_rvv_math_rf_map #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W)) mc(
        .is_fp(sch_fp[2]), .reg_id(sch_reg[2*5 +: 5]), .beat(sch_beat[2*2 +: 2]),
        .bank(map_bank_c), .row(map_row_c));

    reg [2:0] cand_pend, cand_wb, choice;
    reg [5:0] cand_bank;   // 2 bits per operand
    reg [3*ROW_W-1:0] cand_row;
    reg [3:0] rd_en_i;
    reg [4*ROW_W-1:0] rd_row_i;
    integer b, i, j;

    always @(*) begin
        cand_pend = 3'b000;
        cand_wb   = 3'b000;
        choice    = 3'b000;
        rd_en_i   = 4'b0000;
        rd_row_i  = {4*ROW_W{1'b0}};
        cand_bank[0*2 +: 2] = map_bank_a;
        cand_bank[1*2 +: 2] = map_bank_b;
        cand_bank[2*2 +: 2] = map_bank_c;
        cand_row[0*ROW_W +: ROW_W] = map_row_a;
        cand_row[1*ROW_W +: ROW_W] = map_row_b;
        cand_row[2*ROW_W +: ROW_W] = map_row_c;
        for (i = 0; i < 3; i = i + 1) begin
            cand_pend[i] = sch_en && !s_done[sch_slot*3 + i];
            cand_wb[i]   = wb_match(wb_valid, wb_tag, wb_desc,
                                    s_desc[(sch_slot*3 + i)*DESC_W +: DESC_W],
                                    sch_tag);
        end
        for (b = 0; b < 4; b = b + 1) begin
            for (i = 0; i < 3; i = i + 1) begin
                if (cand_pend[i] && !cand_wb[i] && !choice[i] &&
                    (cand_bank[i*2 +: 2] == b) && !rd_en_i[b]) begin
                    rd_en_i[b] = 1'b1;
                    rd_row_i[b*ROW_W +: ROW_W] = cand_row[i*ROW_W +: ROW_W];
                    choice[i] = 1'b1;
                    for (j = i + 1; j < 3; j = j + 1)
                        if (cand_pend[j] && !cand_wb[j] && !choice[j] &&
                            (cand_bank[j*2 +: 2] == b) &&
                            (cand_row[j*ROW_W +: ROW_W] ==
                             cand_row[i*ROW_W +: ROW_W]))
                            choice[j] = 1'b1;
                end
            end
        end
    end

    assign rf_rd_en  = sch_en ? rd_en_i : 4'b0000;
    assign rf_rd_row = sch_en ? rd_row_i : {4*ROW_W{1'b0}};

    // Operand outputs for the oldest complete slot: registered values only.
    // RAW repair happens through the clocked capture loop below, never
    // through a combinational writeback mux on these outputs (see header).
    wire [TAG_W-1:0]  op_tag_w    = s_tag[op_slot*TAG_W +: TAG_W];
    assign op_desc_a = s_desc[(op_slot*3 + 0)*DESC_W +: DESC_W];
    assign op_desc_b = s_desc[(op_slot*3 + 1)*DESC_W +: DESC_W];
    assign op_desc_c = s_desc[(op_slot*3 + 2)*DESC_W +: DESC_W];
    assign op_a = s_data[(op_slot*3 + 0)*64 +: 64];
    assign op_b = s_data[(op_slot*3 + 1)*64 +: 64];
    assign op_c = s_data[(op_slot*3 + 2)*64 +: 64];
    assign op_tag = op_tag_w;
    assign op_scalar_en = s_scalar_en[op_slot];
    assign op_scalar = s_scalar[op_slot*64 +: 64];

    integer sl, k;
    always @(posedge rvv_clk) begin
        if (!rst_b || flush) begin
            s_valid <= 2'b00;
            s_done <= 6'b000000;
            s_scalar_en <= 2'b00;
        end else begin
            // writeback forwarding for every live slot, pending or captured
            for (sl = 0; sl < 2; sl = sl + 1) begin
                if (s_valid[sl]) begin
                    for (k = 0; k < 3; k = k + 1) begin
                        if (wb_match(wb_valid, wb_tag, wb_desc,
                                     s_desc[(sl*3 + k)*DESC_W +: DESC_W],
                                     s_tag[sl*TAG_W +: TAG_W])) begin
                            s_done[sl*3 + k] <= 1'b1;
                            s_data[(sl*3 + k)*64 +: 64] <= wb_data;
                        end else if (sch_en && (sl == sch_slot) &&
                                     choice[k] && !s_done[sl*3 + k]) begin
                            s_done[sl*3 + k] <= 1'b1;
                            s_data[(sl*3 + k)*64 +: 64] <= bank_data(cand_bank[k*2 +: 2]);
                        end
                    end
                end
            end
            if (op_ready && op_valid) begin
                s_valid[op_slot] <= 1'b0;
                s_done[op_slot*3 +: 3] <= 3'b000;
                s_scalar_en[op_slot] <= 1'b0;
            end
            if (req_valid && req_ready) begin
                s_valid[ins_slot] <= 1'b1;
                // An operand the operation does not consume starts out done,
                // with zero data, so the scheduler never issues a read for it.
                s_done[ins_slot*3 + 0] <= ~req_desc_a[`RVV_OP_USE_BIT];
                s_done[ins_slot*3 + 1] <= ~req_desc_b[`RVV_OP_USE_BIT];
                s_done[ins_slot*3 + 2] <= ~req_desc_c[`RVV_OP_USE_BIT];
                s_desc[(ins_slot*3 + 0)*DESC_W +: DESC_W] <= req_desc_a;
                s_desc[(ins_slot*3 + 1)*DESC_W +: DESC_W] <= req_desc_b;
                s_desc[(ins_slot*3 + 2)*DESC_W +: DESC_W] <= req_desc_c;
                s_data[ins_slot*192 +: 192] <= 192'b0;
                s_scalar_en[ins_slot] <= req_scalar_en;
                s_scalar[ins_slot*64 +: 64] <= req_scalar;
                s_tag[ins_slot*TAG_W +: TAG_W] <= req_tag;
            end
        end
    end
endmodule
