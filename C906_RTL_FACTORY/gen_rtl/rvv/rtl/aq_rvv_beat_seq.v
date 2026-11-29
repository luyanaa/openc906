//======================================================================
// aq_rvv_beat_seq.v -- RVV 1.0 beat/element sequencer (64-bit baseline)
//
// One architectural vector instruction is expanded into DLEN=64 beats.
// The sequencer owns the per-beat:
//   - absolute beat / element base
//   - register + bank for vd / vs2 / vs1 (same-width operands)
//   - body mask   : [vstart, vl) clipped to this beat
//   - v0 mask     : the v0 bits for this beat
//   - active mask : body & (vm ? all-ones : v0)
//   - compare-mask destination bank/shift
//
// Tail and masked-off policies are implemented as "undisturbed" (no
// write).  RVV 1.0 vta=1/vma=1 are allowed to leave the old contents,
// so this is architecturally legal and avoids the agnostic write path in
// the first cut.
//
// Same-width operands only: P2 widening/narrowing will add per-operand
// EMUL/EEW address generators; the beat/body/mask core stays.
//
// LANES=1 only: the mask window is one 64-bit v0 bank (E<=8 never
// crosses a bank boundary).  The future LANES=2 sequencer will read a
// 128-bit mask window.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_beat_seq #(
    parameter VLEN       = `RVV_VLEN,
    parameter DLEN       = `RVV_DLEN,
    parameter VREG_W     = `RVV_VREG_W,
    parameter BANK_SEL_W = `RVV_BANK_SEL_W
)(
    input                       rvv_clk,
    input                       cpurst_b,
    input                       flush,
    input                       start,
    input                       beat_ack,

    input  [7:0]                vl,
    input  [6:0]                vstart,
    input  [2:0]                vsew,
    input  [2:0]                vlmul,
    input                       vm,
    input  [VREG_W-1:0]         vd,
    input  [VREG_W-1:0]         vs2,
    input  [VREG_W-1:0]         vs1,

    // dedicated v0 mask read (one 64-bit bank)
    input  [DLEN-1:0]           v0_rdata,
    output reg [BANK_SEL_W-1:0] v0_rbank,

    output                      start_ready,
    output                      busy,
    output                      done,
    output                      beat_vld,
    output [7:0]                beat_idx,
    output [7:0]                elem_base,
    output [7:0]                body_mask,
    output [7:0]                v0_mask,
    output [7:0]                active_mask,

    output [VREG_W-1:0]         vd_reg,
    output [VREG_W-1:0]         vs2_reg,
    output [VREG_W-1:0]         vs1_reg,
    output [BANK_SEL_W-1:0]     vd_bank,
    output [BANK_SEL_W-1:0]     vs2_bank,
    output [BANK_SEL_W-1:0]     vs1_bank,

    output [VREG_W-1:0]         mask_dst_reg,
    output [BANK_SEL_W-1:0]     mask_dst_bank,
    output [5:0]                mask_dst_shift,
    output                      last_beat
);
    localparam BEATS_PER_REG = VLEN / DLEN;   // 2 for the 64-bit build
    localparam EMAX          = DLEN / 8;      // 8 elements per beat at e8

    reg        busy_r;
    reg        done_r;
    reg [7:0]  beat_r;
    reg [7:0]  total_r;

    reg [7:0]  vl_r;
    reg [6:0]  vstart_r;
    reg [2:0]  vsew_r;
    reg [2:0]  vlmul_r;
    reg        vm_r;
    reg [VREG_W-1:0] vd_r, vs2_r, vs1_r;

    integer    i;
    integer    ecount;
    reg [7:0]  first_beat;
    reg [7:0]  total_beats;
    reg [7:0]  elem_base_c;
    reg [7:0]  body_c;
    reg [7:0]  v0m_c;
    reg [7:0]  mask_ec;
    reg [5:0]  v0_shift_c;
    reg [2:0]  elem_shift_c;
    reg [5:0]  reg_off_c;
    reg [1:0]  bank_c;
    reg [5:0]  vd_reg_c, vs2_reg_c, vs1_reg_c;

    assign start_ready = !busy_r;
    assign busy        = busy_r;
    assign done        = done_r;
    assign beat_vld    = busy_r;
    assign beat_idx    = beat_r;

    // Per-beat element arithmetic (combinational from the registered beat)
    always @(*) begin
        elem_shift_c = 3'd3 - vsew_r;       // 0..3
        ecount       = 1 << elem_shift_c;
        elem_base_c  = beat_r << elem_shift_c;
        v0_shift_c   = elem_base_c[5:0];
        v0_rbank     = {1'b0, elem_base_c[6]};

        // body = [vstart, vl) inside this beat
        body_c = 8'b0;
        for (i = 0; i < EMAX; i = i + 1) begin
            if ((i < ecount) &&
                ((elem_base_c + i) >= {1'b0, vstart_r}) &&
                ((elem_base_c + i) < vl_r))
                body_c[i] = 1'b1;
        end

        // v0 bits for this beat (E<=8 fits in one 64-bit bank)
        case (vsew_r)
        3'd0: mask_ec = 8'hFF;
        3'd1: mask_ec = 8'h0F;
        3'd2: mask_ec = 8'h03;
        default: mask_ec = 8'h01;
        endcase
        v0m_c = (v0_rdata[63:0] >> v0_shift_c) & mask_ec;

        // register/bank mapping: one register is BEATS_PER_REG beats.
        // Fractional LMUL (vlmul[2]) occupies part of one register -> bank 0.
        reg_off_c = vlmul_r[2] ? 6'd0 : {1'b0, beat_r[4:1]};
        bank_c    = vlmul_r[2] ? 2'd0 : {1'b0, beat_r[0]};

        vd_reg_c  = {1'b0, vd_r}  + reg_off_c;
        vs2_reg_c = {1'b0, vs2_r} + reg_off_c;
        vs1_reg_c = {1'b0, vs1_r} + reg_off_c;
    end

    assign elem_base     = elem_base_c;
    assign body_mask     = body_c;
    assign v0_mask       = v0m_c;
    assign active_mask   = body_c & (vm_r ? 8'hFF : v0m_c);

    assign vd_reg        = vd_reg_c[VREG_W-1:0];
    assign vs2_reg       = vs2_reg_c[VREG_W-1:0];
    assign vs1_reg       = vs1_reg_c[VREG_W-1:0];
    assign vd_bank       = bank_c;
    assign vs2_bank      = bank_c;
    assign vs1_bank      = bank_c;

    assign mask_dst_reg  = vd_r;
    assign mask_dst_bank = {1'b0, elem_base_c[6]};
    assign mask_dst_shift= elem_base_c[5:0];
    assign last_beat     = busy_r && (beat_r == (total_r - 8'd1));

    // Start / beat advancement
    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            busy_r  <= 1'b0;
            done_r  <= 1'b0;
            beat_r  <= 8'd0;
            total_r <= 8'd0;
            vl_r    <= 8'd0;
            vstart_r<= 7'd0;
            vsew_r  <= 3'd0;
            vlmul_r <= 3'd0;
            vm_r    <= 1'b0;
            vd_r    <= {VREG_W{1'b0}};
            vs2_r   <= {VREG_W{1'b0}};
            vs1_r   <= {VREG_W{1'b0}};
        end
        else if (flush) begin
            busy_r <= 1'b0;
            done_r <= 1'b0;
            beat_r <= 8'd0;
        end
        else begin
            done_r <= 1'b0;

            if (!busy_r) begin
                if (start) begin
                    vl_r     <= vl;
                    vstart_r <= vstart;
                    vsew_r   <= vsew;
                    vlmul_r  <= vlmul;
                    vm_r     <= vm;
                    vd_r     <= vd;
                    vs2_r    <= vs2;
                    vs1_r    <= vs1;

                    first_beat  = {1'b0, vstart} >> (3'd3 - vsew);
                    total_beats = (vl + (8'd1 << (3'd3 - vsew)) - 8'd1)
                                  >> (3'd3 - vsew);

                    total_r <= total_beats;
                    if ((vl == 8'd0) || (first_beat >= total_beats)) begin
                        // vl=0 or vstart>=vl: defined no-op, no beats
                        busy_r <= 1'b0;
                        done_r <= 1'b1;
                        beat_r <= 8'd0;
                    end
                    else begin
                        busy_r <= 1'b1;
                        beat_r <= first_beat;
                    end
                end
            end
            else if (beat_ack) begin
                if (beat_r == (total_r - 8'd1)) begin
                    busy_r <= 1'b0;
                    done_r <= 1'b1;
                end
                else begin
                    beat_r <= beat_r + 8'd1;
                end
            end
        end
    end

endmodule
