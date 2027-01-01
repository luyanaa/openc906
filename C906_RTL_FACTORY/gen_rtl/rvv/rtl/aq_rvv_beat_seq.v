//======================================================================
// aq_rvv_beat_seq.v -- RVV 1.0 beat/element sequencer (64-bit baseline)
//
// One architectural vector instruction is expanded into DLEN=64 beats at
// the destination EEW.  The sequencer owns the per-beat:
//   - absolute destination beat / element base
//   - register + bank + beat-within-register for vd / vs2 / vs1, using each
//     operand's own EEW/EMUL metadata (mixed-EEW gearbox)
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
// Mixed-EEW addressing (A1): metadata is absolute ISA EEW/EMUL per role.
// A destination beat b maps to operand beat
//   oeew >= deew : b << (oeew - deew)
//   oeew <  deew : b >> (deew - oeew)
// and an operand beat addresses architectural register offset beat/2 and
// beat-within-register beat%2 (VLEN=128, DLEN=64).  Fractional EMUL
// (encoding bit 2 set) stays in register 0/bank 0/beat 0.  Same-width
// callers pass vd/vs2/vs1 eew = vsew and emul = vlmul, which reproduces the
// P2g addressing exactly.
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
    // per-role absolute EEW/EMUL metadata (ISA width / vlmul encodings)
    input  [2:0]                vd_eew,
    input  [2:0]                vd_emul,
    input  [2:0]                vs2_eew,
    input  [2:0]                vs2_emul,
    input  [2:0]                vs1_eew,
    input  [2:0]                vs1_emul,
    // mask-logical mode: whole mask register is VLEN (2) 64-bit beats,
    // bit positions [vstart, vl) independent of SEW/LMUL; no v0 mask
    input                       mask_mode,
    // carry-in mode (vadc/vsbc/vmadc/vmsbc): v0 supplies the per-element
    // carry/borrow input, not an execution mask, so every body element runs
    input                       carry_mode,
    // mask-count mode (vcpop.m/vfirst.m): mask-data beats use the raw mask
    // words of vs2 and, when vm=0, mask the active bits with v0's word.
    input                       mask_data_mode,

    // dedicated v0 mask read (one 64-bit bank)
    input  [DLEN-1:0]           v0_rdata,
    output [BANK_SEL_W-1:0]     v0_rbank,

    output                      start_ready,
    output                      busy,
    output                      done,
    output                      beat_vld,
    output [7:0]                beat_idx,
    output [7:0]                elem_base,
    output [7:0]                body_mask,
    output [7:0]                v0_mask,
    output [7:0]                active_mask,
    // mask-logical 64-bit beat masks (active bit positions in this beat)
    output [63:0]               body_mask64,
    output [63:0]               active_mask64,

    output [VREG_W-1:0]         vd_reg,
    output [VREG_W-1:0]         vs2_reg,
    output [VREG_W-1:0]         vs1_reg,
    output [BANK_SEL_W-1:0]     vd_bank,
    output [BANK_SEL_W-1:0]     vs2_bank,
    output [BANK_SEL_W-1:0]     vs1_bank,
    output [1:0]                vd_beat,
    output [1:0]                vs2_beat,
    output [1:0]                vs1_beat,

    output [VREG_W-1:0]         mask_dst_reg,
    output [BANK_SEL_W-1:0]     mask_dst_bank,
    output [5:0]                mask_dst_shift,
    output                      last_beat
);
    localparam BEATS_PER_REG = VLEN / DLEN;   // 2 for the 64-bit build
    localparam EMAX          = DLEN / 8;      // 8 elements per beat at e8

    // The legacy whole-instruction width/group inputs are kept so existing
    // instantiations do not change; the per-role metadata below is
    // authoritative (0/0 means e8/m1, not "use vsew/vlmul").
    wire unused_vsew_vlmul = &{1'b0, vsew, vlmul};

    reg        busy_r;
    reg        done_r;
    reg [7:0]  beat_r;
    reg [7:0]  total_r;

    reg [7:0]  vl_r;
    reg [6:0]  vstart_r;
    reg        vm_r;
    reg        mask_mode_r;
    reg        carry_mode_r;
    reg        mask_data_mode_r;
    reg [VREG_W-1:0] vd_r, vs2_r, vs1_r;
    reg [2:0]  vd_eew_r, vd_emul_r;
    reg [2:0]  vs2_eew_r, vs2_emul_r;
    reg [2:0]  vs1_eew_r, vs1_emul_r;

    integer    i;
    integer    ecount;
    reg [7:0]  first_beat;
    reg [7:0]  total_beats;
    reg [7:0]  elem_base_c;
    reg [7:0]  body_c;
    reg [7:0]  v0m_c;
    reg [63:0] body64_c;
    reg [63:0] active64_c;
    reg [7:0]  mask_ec;
    integer    mb;
    reg [7:0]  bit_pos;
    reg [5:0]  v0_shift_c;
    reg [2:0]  elem_shift_c;
    reg [7:0]  vs2_ob_c, vs1_ob_c;
    reg [5:0]  vd_reg_off_c, vs2_reg_off_c, vs1_reg_off_c;
    reg [1:0]  vd_bank_c, vs2_bank_c, vs1_bank_c;
    reg [1:0]  vd_beat_c, vs2_beat_c, vs1_beat_c;
    reg [5:0]  vd_reg_c, vs2_reg_c, vs1_reg_c;

    // Operand beat index for destination beat b at the operand's EEW.
    function [7:0] op_beat_of;
        input [7:0] b;
        input [2:0] oeew;
        input [2:0] deew;
        begin
            if (oeew >= deew) op_beat_of = b << (oeew - deew);
            else              op_beat_of = b >> (deew - oeew);
        end
    endfunction

    // Register offset, bank and beat-within-register from the operand beat.
    // Fractional EMUL (encoding bit 2 set) occupies part of register 0.
    function [5:0] op_reg_off;
        input [7:0] ob;
        input [2:0] emul;
        begin
            if (emul[2]) op_reg_off = 6'd0;
            else         op_reg_off = {2'b0, ob[4:1]};
        end
    endfunction
    function [1:0] op_bank_of;
        input [7:0] ob;
        input [2:0] emul;
        begin
            if (emul[2]) op_bank_of = 2'd0;
            else         op_bank_of = {1'b0, ob[0]};
        end
    endfunction
    function [1:0] op_beat_out;
        input [7:0] ob;
        input [2:0] emul;
        begin
            if (emul[2]) op_beat_out = 2'd0;
            else         op_beat_out = {1'b0, ob[0]};
        end
    endfunction

    assign start_ready = !busy_r;
    assign busy        = busy_r;
    assign done        = done_r;
    assign beat_vld    = busy_r;
    assign beat_idx    = beat_r;

    // v0 read-bank select, a continuous function of registered state only.
    // Kept outside the big combinational block on purpose: the v0 shadow
    // read (aq_rvv_v0_shadow) is combinational, so co-locating this output
    // with the v0_rdata consumption made Verilator/STA report a false
    // combinational loop through the procedural block.  The two modes
    // reproduce the previous assignments exactly: non-mask mode takes bit 6
    // of the element base, mask mode either follows beat_r[0] (mask-data
    // reads of v0) or bank 0 (mask destinations never read v0).
    wire [7:0] v0_elem_base_w = beat_r << (3'd3 - vd_eew_r);
    assign v0_rbank = mask_mode_r ? (mask_data_mode_r ? {1'b0, beat_r[0]}
                                                      : 2'd0)
                                  : {1'b0, v0_elem_base_w[6]};

    // Per-beat element arithmetic (combinational from the registered beat)
    always @(*) begin
        elem_shift_c = 3'd3 - vd_eew_r;     // 0..3
        ecount       = 1 << elem_shift_c;
        elem_base_c  = beat_r << elem_shift_c;
        v0_shift_c   = elem_base_c[5:0];
        body_c       = 8'b0;
        v0m_c        = 8'b0;
        body64_c     = 64'b0;
        active64_c   = 64'b0;
        mask_ec      = 8'b0;

        // per-operand beat/register/bank mapping
        vs2_ob_c     = op_beat_of(beat_r, vs2_eew_r, vd_eew_r);
        vs1_ob_c     = op_beat_of(beat_r, vs1_eew_r, vd_eew_r);
        vd_reg_off_c = op_reg_off(beat_r, vd_emul_r);
        vs2_reg_off_c= op_reg_off(vs2_ob_c, vs2_emul_r);
        vs1_reg_off_c= op_reg_off(vs1_ob_c, vs1_emul_r);
        vd_bank_c    = op_bank_of(beat_r, vd_emul_r);
        vs2_bank_c   = op_bank_of(vs2_ob_c, vs2_emul_r);
        vs1_bank_c   = op_bank_of(vs1_ob_c, vs1_emul_r);
        vd_beat_c    = op_beat_out(beat_r, vd_emul_r);
        vs2_beat_c   = op_beat_out(vs2_ob_c, vs2_emul_r);
        vs1_beat_c   = op_beat_out(vs1_ob_c, vs1_emul_r);
        vd_reg_c     = {1'b0, vd_r}  + vd_reg_off_c;
        vs2_reg_c    = {1'b0, vs2_r} + vs2_reg_off_c;
        vs1_reg_c    = {1'b0, vs1_r} + vs1_reg_off_c;

        if (mask_mode_r) begin
            // Whole mask register: each 64-bit beat covers bit positions
            // [64*beat, 64*beat+63], one operand register each, no SEW/LMUL
            // scaling, no v0 mask.  The destination mask word is the whole
            // beat (bank = beat[0], shift = 0).
            elem_base_c  = {1'b0, beat_r[0], 6'b0};
            vd_reg_c     = {1'b0, vd_r};
            vs2_reg_c    = {1'b0, vs2_r};
            vs1_reg_c    = {1'b0, vs1_r};
            vd_bank_c    = {1'b0, beat_r[0]};
            vs2_bank_c   = {1'b0, beat_r[0]};
            vs1_bank_c   = {1'b0, beat_r[0]};
            vd_beat_c    = {1'b0, beat_r[0]};
            vs2_beat_c   = {1'b0, beat_r[0]};
            vs1_beat_c   = {1'b0, beat_r[0]};
            for (mb = 0; mb < 64; mb = mb + 1) begin
                bit_pos = {1'b0, beat_r[0], mb[5:0]};
                if ((bit_pos >= {1'b0, vstart_r}) && (bit_pos < vl_r))
                    body64_c[mb] = 1'b1;
            end
            if (mask_data_mode_r) begin
                active64_c = body64_c &
                             (vm_r ? 64'hffff_ffff_ffff_ffff : v0_rdata[63:0]);
            end else begin
                active64_c = vm_r ? body64_c : 64'b0;
            end
        end else begin
            // body = [vstart, vl) inside this beat
            for (i = 0; i < EMAX; i = i + 1) begin
                if ((i < ecount) &&
                    ((elem_base_c + i) >= {1'b0, vstart_r}) &&
                    ((elem_base_c + i) < vl_r))
                    body_c[i] = 1'b1;
            end

            // v0 bits for this beat (E<=8 fits in one 64-bit bank)
            case (vd_eew_r)
            3'd0: mask_ec = 8'hFF;
            3'd1: mask_ec = 8'h0F;
            3'd2: mask_ec = 8'h03;
            default: mask_ec = 8'h01;
            endcase
            v0m_c = (v0_rdata[63:0] >> v0_shift_c) & mask_ec;
        end
    end

    assign elem_base     = elem_base_c;
    assign body_mask     = body_c;
    assign v0_mask       = v0m_c;
    assign active_mask   = carry_mode_r ? body_c
                                        : (body_c & (vm_r ? 8'hFF : v0m_c));
    assign body_mask64   = body64_c;
    assign active_mask64 = active64_c;

    assign vd_reg        = vd_reg_c[VREG_W-1:0];
    assign vs2_reg       = vs2_reg_c[VREG_W-1:0];
    assign vs1_reg       = vs1_reg_c[VREG_W-1:0];
    assign vd_bank       = vd_bank_c;
    assign vs2_bank      = vs2_bank_c;
    assign vs1_bank      = vs1_bank_c;
    assign vd_beat       = vd_beat_c;
    assign vs2_beat      = vs2_beat_c;
    assign vs1_beat      = vs1_beat_c;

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
            vm_r    <= 1'b0;
            mask_mode_r <= 1'b0;
            carry_mode_r <= 1'b0;
            mask_data_mode_r <= 1'b0;
            vd_r    <= {VREG_W{1'b0}};
            vs2_r   <= {VREG_W{1'b0}};
            vs1_r   <= {VREG_W{1'b0}};
            vd_eew_r  <= 3'd0; vd_emul_r  <= 3'd0;
            vs2_eew_r <= 3'd0; vs2_emul_r <= 3'd0;
            vs1_eew_r <= 3'd0; vs1_emul_r <= 3'd0;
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
                    vm_r     <= vm;
                    mask_mode_r <= mask_mode;
                    carry_mode_r <= carry_mode;
                    mask_data_mode_r <= mask_data_mode;
                    vd_r     <= vd;
                    vs2_r    <= vs2;
                    vs1_r    <= vs1;
                    vd_eew_r  <= vd_eew;  vd_emul_r  <= vd_emul;
                    vs2_eew_r <= vs2_eew; vs2_emul_r <= vs2_emul;
                    vs1_eew_r <= vs1_eew; vs1_emul_r <= vs1_emul;

                    if (mask_mode) begin
                        first_beat  = {7'b0, vstart[6]};
                        total_beats = (vl >> 6) +
                                      ((|vl[5:0]) ? 8'd1 : 8'd0);
                    end else begin
                        first_beat  = {1'b0, vstart} >> (3'd3 - vd_eew);
                        total_beats = (vl + (8'd1 << (3'd3 - vd_eew)) - 8'd1)
                                      >> (3'd3 - vd_eew);
                    end

                    total_r <= total_beats;
                    if ((vl == 8'd0) || (first_beat >= total_beats) ||
                        (mask_mode && ({1'b0, vstart} >= vl))) begin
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
