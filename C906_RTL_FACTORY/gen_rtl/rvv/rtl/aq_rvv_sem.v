//======================================================================
// aq_rvv_sem.v -- GENERATED FILE, DO NOT EDIT
//
// Source:    rvv/isa/rvv_vec_sem.enc
// Generator: rvv/isa/gen_rvv_sem.py
//
// Operand semantics for the OP-V arithmetic space: which family an
// encoding belongs to, and the extension factor where that varies with
// the selector.  aq_rvv_decd derives operand widths from its own
// hand-written table; this is the reference its unit test compares it
// against.  Family codes are documented in gen_rvv_sem.py and in
// tb_aq_rvv_sem.v, which is the only consumer.
//
// Check for drift:  python3 rvv/isa/gen_rvv_sem.py --check
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

`ifndef AQ_RVV_SEM_N
`define AQ_RVV_SEM_N 16990        // legal (form, funct6, vm, vs1) keys
`endif

module aq_rvv_sem (
    input      [2:0]  form,
    input      [5:0]  funct6,
    input             vm,
    input      [4:0]  vs1,
    output reg [3:0]  family,   // 0 SAME 1 CMP 2 WIDEN 3 NARROW 4 EXT 5 VMV 6 UNMODELED 7 WIDEN_W
    output reg [2:0]  ext_f,    // log2(SEW/EEW) for EXT, else 0
    output reg        known     // an entry exists for this key
);
    always @(*) begin
        family = 4'd6;
        ext_f  = 3'd0;
        known  = 1'b0;
        case (form)
        3'b000: begin                       // OPIVV
            case (funct6)
            6'h00: begin family = 4'd0; known = 1'b1; end
            6'h01: begin family = 4'd6; known = 1'b1; end
            6'h02: begin family = 4'd0; known = 1'b1; end
            6'h04: begin family = 4'd0; known = 1'b1; end
            6'h05: begin family = 4'd0; known = 1'b1; end
            6'h06: begin family = 4'd0; known = 1'b1; end
            6'h07: begin family = 4'd0; known = 1'b1; end
            6'h09: begin family = 4'd0; known = 1'b1; end
            6'h0a: begin family = 4'd0; known = 1'b1; end
            6'h0b: begin family = 4'd0; known = 1'b1; end
            6'h0c: begin family = 4'd6; known = 1'b1; end
            6'h0e: begin family = 4'd6; known = 1'b1; end
            6'h10: begin family = 4'd6; known = 1'b1; end
            6'h11: begin family = 4'd1; known = 1'b1; end
            6'h12: begin family = 4'd6; known = 1'b1; end
            6'h13: begin family = 4'd1; known = 1'b1; end
            6'h14: begin family = 4'd0; known = 1'b1; end
            6'h15: begin family = 4'd0; known = 1'b1; end
            6'h17: begin
                case (vs1)
                    5'd0, 5'd1, 5'd2, 5'd3, 5'd4, 5'd5, 5'd6, 5'd7, 5'd8, 5'd9, 5'd10, 5'd11, 5'd12, 5'd13, 5'd14, 5'd15, 5'd16, 5'd17, 5'd18, 5'd19, 5'd20, 5'd21, 5'd22, 5'd23, 5'd24, 5'd25, 5'd26, 5'd27, 5'd28, 5'd29, 5'd30, 5'd31: begin family = 4'd6; ext_f = 3'd0; known = 1'b1; end
                    default: begin family = 4'd6; ext_f = 3'd0; known = 1'b0; end
                endcase
            end
            6'h18: begin family = 4'd1; known = 1'b1; end
            6'h19: begin family = 4'd1; known = 1'b1; end
            6'h1a: begin family = 4'd1; known = 1'b1; end
            6'h1b: begin family = 4'd1; known = 1'b1; end
            6'h1c: begin family = 4'd1; known = 1'b1; end
            6'h1d: begin family = 4'd1; known = 1'b1; end
            6'h20: begin family = 4'd6; known = 1'b1; end
            6'h21: begin family = 4'd6; known = 1'b1; end
            6'h22: begin family = 4'd6; known = 1'b1; end
            6'h23: begin family = 4'd6; known = 1'b1; end
            6'h25: begin family = 4'd0; known = 1'b1; end
            6'h27: begin family = 4'd6; known = 1'b1; end
            6'h28: begin family = 4'd0; known = 1'b1; end
            6'h29: begin family = 4'd0; known = 1'b1; end
            6'h2a: begin family = 4'd6; known = 1'b1; end
            6'h2b: begin family = 4'd6; known = 1'b1; end
            6'h2c: begin family = 4'd3; known = 1'b1; end
            6'h2d: begin family = 4'd3; known = 1'b1; end
            6'h2e: begin family = 4'd3; known = 1'b1; end
            6'h2f: begin family = 4'd3; known = 1'b1; end
            6'h30: begin family = 4'd6; known = 1'b1; end
            6'h31: begin family = 4'd6; known = 1'b1; end
            6'h35: begin family = 4'd2; known = 1'b1; end
            default: ;
            endcase
        end
        3'b001: begin                       // OPFVV
            case (funct6)
            6'h00: begin family = 4'd6; known = 1'b1; end
            6'h01: begin family = 4'd6; known = 1'b1; end
            6'h02: begin family = 4'd6; known = 1'b1; end
            6'h03: begin family = 4'd6; known = 1'b1; end
            6'h04: begin family = 4'd6; known = 1'b1; end
            6'h05: begin family = 4'd6; known = 1'b1; end
            6'h06: begin family = 4'd6; known = 1'b1; end
            6'h07: begin family = 4'd6; known = 1'b1; end
            6'h08: begin family = 4'd6; known = 1'b1; end
            6'h09: begin family = 4'd6; known = 1'b1; end
            6'h0a: begin family = 4'd6; known = 1'b1; end
            6'h10: begin family = 4'd6; known = 1'b1; end
            6'h12: begin family = 4'd6; known = 1'b1; end
            6'h13: begin family = 4'd6; known = 1'b1; end
            6'h18: begin family = 4'd6; known = 1'b1; end
            6'h19: begin family = 4'd6; known = 1'b1; end
            6'h1b: begin family = 4'd6; known = 1'b1; end
            6'h1c: begin family = 4'd6; known = 1'b1; end
            6'h20: begin family = 4'd6; known = 1'b1; end
            6'h24: begin family = 4'd6; known = 1'b1; end
            6'h28: begin family = 4'd6; known = 1'b1; end
            6'h29: begin family = 4'd6; known = 1'b1; end
            6'h2a: begin family = 4'd6; known = 1'b1; end
            6'h2b: begin family = 4'd6; known = 1'b1; end
            6'h2c: begin family = 4'd6; known = 1'b1; end
            6'h2d: begin family = 4'd6; known = 1'b1; end
            6'h2e: begin family = 4'd6; known = 1'b1; end
            6'h2f: begin family = 4'd6; known = 1'b1; end
            6'h30: begin family = 4'd6; known = 1'b1; end
            6'h31: begin family = 4'd6; known = 1'b1; end
            6'h32: begin family = 4'd6; known = 1'b1; end
            6'h33: begin family = 4'd6; known = 1'b1; end
            6'h34: begin family = 4'd6; known = 1'b1; end
            6'h36: begin family = 4'd6; known = 1'b1; end
            6'h38: begin family = 4'd6; known = 1'b1; end
            6'h3c: begin family = 4'd6; known = 1'b1; end
            6'h3d: begin family = 4'd6; known = 1'b1; end
            6'h3e: begin family = 4'd6; known = 1'b1; end
            6'h3f: begin family = 4'd6; known = 1'b1; end
            default: ;
            endcase
        end
        3'b010: begin                       // OPMVV
            case (funct6)
            6'h00: begin family = 4'd6; known = 1'b1; end
            6'h01: begin family = 4'd6; known = 1'b1; end
            6'h02: begin family = 4'd6; known = 1'b1; end
            6'h03: begin family = 4'd6; known = 1'b1; end
            6'h04: begin family = 4'd6; known = 1'b1; end
            6'h05: begin family = 4'd6; known = 1'b1; end
            6'h06: begin family = 4'd6; known = 1'b1; end
            6'h07: begin family = 4'd6; known = 1'b1; end
            6'h08: begin family = 4'd6; known = 1'b1; end
            6'h09: begin family = 4'd6; known = 1'b1; end
            6'h0a: begin family = 4'd6; known = 1'b1; end
            6'h0b: begin family = 4'd6; known = 1'b1; end
            6'h10: begin family = 4'd6; known = 1'b1; end
            6'h12: begin
                case (vs1)
                    5'd6, 5'd7: begin family = 4'd4; ext_f = 3'd1; known = 1'b1; end
                    5'd4, 5'd5: begin family = 4'd4; ext_f = 3'd2; known = 1'b1; end
                    5'd2, 5'd3: begin family = 4'd4; ext_f = 3'd3; known = 1'b1; end
                    5'd8, 5'd9, 5'd10, 5'd12, 5'd13, 5'd14: begin family = 4'd6; ext_f = 3'd0; known = 1'b1; end
                    default: begin family = 4'd6; ext_f = 3'd0; known = 1'b0; end
                endcase
            end
            6'h14: begin family = 4'd6; known = 1'b1; end
            6'h17: begin family = 4'd6; known = 1'b1; end
            6'h18: begin family = 4'd6; known = 1'b1; end
            6'h19: begin family = 4'd6; known = 1'b1; end
            6'h1a: begin family = 4'd6; known = 1'b1; end
            6'h1b: begin family = 4'd6; known = 1'b1; end
            6'h1c: begin family = 4'd6; known = 1'b1; end
            6'h1d: begin family = 4'd6; known = 1'b1; end
            6'h1e: begin family = 4'd6; known = 1'b1; end
            6'h1f: begin family = 4'd6; known = 1'b1; end
            6'h20: begin family = 4'd6; known = 1'b1; end
            6'h21: begin family = 4'd6; known = 1'b1; end
            6'h22: begin family = 4'd6; known = 1'b1; end
            6'h23: begin family = 4'd6; known = 1'b1; end
            6'h24: begin family = 4'd6; known = 1'b1; end
            6'h25: begin family = 4'd6; known = 1'b1; end
            6'h26: begin family = 4'd6; known = 1'b1; end
            6'h27: begin family = 4'd6; known = 1'b1; end
            6'h29: begin family = 4'd6; known = 1'b1; end
            6'h2b: begin family = 4'd6; known = 1'b1; end
            6'h2d: begin family = 4'd6; known = 1'b1; end
            6'h2f: begin family = 4'd6; known = 1'b1; end
            6'h30: begin family = 4'd2; known = 1'b1; end
            6'h31: begin family = 4'd2; known = 1'b1; end
            6'h32: begin family = 4'd2; known = 1'b1; end
            6'h33: begin family = 4'd2; known = 1'b1; end
            6'h34: begin family = 4'd7; known = 1'b1; end
            6'h35: begin family = 4'd7; known = 1'b1; end
            6'h36: begin family = 4'd7; known = 1'b1; end
            6'h37: begin family = 4'd7; known = 1'b1; end
            6'h38: begin family = 4'd2; known = 1'b1; end
            6'h3a: begin family = 4'd2; known = 1'b1; end
            6'h3b: begin family = 4'd2; known = 1'b1; end
            6'h3c: begin family = 4'd2; known = 1'b1; end
            6'h3d: begin family = 4'd2; known = 1'b1; end
            6'h3f: begin family = 4'd2; known = 1'b1; end
            default: ;
            endcase
        end
        3'b011: begin                       // OPIVI
            case (funct6)
            6'h00: begin family = 4'd0; known = 1'b1; end
            6'h03: begin family = 4'd0; known = 1'b1; end
            6'h09: begin family = 4'd0; known = 1'b1; end
            6'h0a: begin family = 4'd0; known = 1'b1; end
            6'h0b: begin family = 4'd0; known = 1'b1; end
            6'h0c: begin family = 4'd6; known = 1'b1; end
            6'h0e: begin family = 4'd6; known = 1'b1; end
            6'h0f: begin family = 4'd6; known = 1'b1; end
            6'h10: begin family = 4'd6; known = 1'b1; end
            6'h11: begin family = 4'd1; known = 1'b1; end
            6'h14: begin family = 4'd0; known = 1'b1; end
            6'h15: begin family = 4'd0; known = 1'b1; end
            6'h17: begin
                case (vs1)
                    5'd0, 5'd1, 5'd2, 5'd3, 5'd4, 5'd5, 5'd6, 5'd7, 5'd8, 5'd9, 5'd10, 5'd11, 5'd12, 5'd13, 5'd14, 5'd15, 5'd16, 5'd17, 5'd18, 5'd19, 5'd20, 5'd21, 5'd22, 5'd23, 5'd24, 5'd25, 5'd26, 5'd27, 5'd28, 5'd29, 5'd30, 5'd31: begin family = 4'd6; ext_f = 3'd0; known = 1'b1; end
                    default: begin family = 4'd6; ext_f = 3'd0; known = 1'b0; end
                endcase
            end
            6'h18: begin family = 4'd1; known = 1'b1; end
            6'h19: begin family = 4'd1; known = 1'b1; end
            6'h1c: begin family = 4'd1; known = 1'b1; end
            6'h1d: begin family = 4'd1; known = 1'b1; end
            6'h1e: begin family = 4'd1; known = 1'b1; end
            6'h1f: begin family = 4'd1; known = 1'b1; end
            6'h20: begin family = 4'd6; known = 1'b1; end
            6'h21: begin family = 4'd6; known = 1'b1; end
            6'h25: begin family = 4'd0; known = 1'b1; end
            6'h27: begin family = 4'd6; known = 1'b1; end
            6'h28: begin family = 4'd0; known = 1'b1; end
            6'h29: begin family = 4'd0; known = 1'b1; end
            6'h2a: begin family = 4'd6; known = 1'b1; end
            6'h2b: begin family = 4'd6; known = 1'b1; end
            6'h2c: begin family = 4'd3; known = 1'b1; end
            6'h2d: begin family = 4'd3; known = 1'b1; end
            6'h2e: begin family = 4'd3; known = 1'b1; end
            6'h2f: begin family = 4'd3; known = 1'b1; end
            6'h35: begin family = 4'd2; known = 1'b1; end
            default: ;
            endcase
        end
        3'b100: begin                       // OPIVX
            case (funct6)
            6'h00: begin family = 4'd0; known = 1'b1; end
            6'h01: begin family = 4'd6; known = 1'b1; end
            6'h02: begin family = 4'd0; known = 1'b1; end
            6'h03: begin family = 4'd0; known = 1'b1; end
            6'h04: begin family = 4'd0; known = 1'b1; end
            6'h05: begin family = 4'd0; known = 1'b1; end
            6'h06: begin family = 4'd0; known = 1'b1; end
            6'h07: begin family = 4'd0; known = 1'b1; end
            6'h09: begin family = 4'd0; known = 1'b1; end
            6'h0a: begin family = 4'd0; known = 1'b1; end
            6'h0b: begin family = 4'd0; known = 1'b1; end
            6'h0c: begin family = 4'd6; known = 1'b1; end
            6'h0e: begin family = 4'd6; known = 1'b1; end
            6'h0f: begin family = 4'd6; known = 1'b1; end
            6'h10: begin family = 4'd6; known = 1'b1; end
            6'h11: begin family = 4'd1; known = 1'b1; end
            6'h12: begin family = 4'd6; known = 1'b1; end
            6'h13: begin family = 4'd1; known = 1'b1; end
            6'h14: begin family = 4'd0; known = 1'b1; end
            6'h15: begin family = 4'd0; known = 1'b1; end
            6'h17: begin
                case (vs1)
                    5'd0, 5'd1, 5'd2, 5'd3, 5'd4, 5'd5, 5'd6, 5'd7, 5'd8, 5'd9, 5'd10, 5'd11, 5'd12, 5'd13, 5'd14, 5'd15, 5'd16, 5'd17, 5'd18, 5'd19, 5'd20, 5'd21, 5'd22, 5'd23, 5'd24, 5'd25, 5'd26, 5'd27, 5'd28, 5'd29, 5'd30, 5'd31: begin family = 4'd6; ext_f = 3'd0; known = 1'b1; end
                    default: begin family = 4'd6; ext_f = 3'd0; known = 1'b0; end
                endcase
            end
            6'h18: begin family = 4'd1; known = 1'b1; end
            6'h19: begin family = 4'd1; known = 1'b1; end
            6'h1a: begin family = 4'd1; known = 1'b1; end
            6'h1b: begin family = 4'd1; known = 1'b1; end
            6'h1c: begin family = 4'd1; known = 1'b1; end
            6'h1d: begin family = 4'd1; known = 1'b1; end
            6'h1e: begin family = 4'd1; known = 1'b1; end
            6'h1f: begin family = 4'd1; known = 1'b1; end
            6'h20: begin family = 4'd6; known = 1'b1; end
            6'h21: begin family = 4'd6; known = 1'b1; end
            6'h22: begin family = 4'd6; known = 1'b1; end
            6'h23: begin family = 4'd6; known = 1'b1; end
            6'h25: begin family = 4'd0; known = 1'b1; end
            6'h27: begin family = 4'd6; known = 1'b1; end
            6'h28: begin family = 4'd0; known = 1'b1; end
            6'h29: begin family = 4'd0; known = 1'b1; end
            6'h2a: begin family = 4'd6; known = 1'b1; end
            6'h2b: begin family = 4'd6; known = 1'b1; end
            6'h2c: begin
                case (vs1)
                    5'd1, 5'd2, 5'd3, 5'd4, 5'd5, 5'd6, 5'd7, 5'd8, 5'd9, 5'd10, 5'd11, 5'd12, 5'd13, 5'd14, 5'd15, 5'd16, 5'd17, 5'd18, 5'd19, 5'd20, 5'd21, 5'd22, 5'd23, 5'd24, 5'd25, 5'd26, 5'd27, 5'd28, 5'd29, 5'd30, 5'd31: begin family = 4'd3; ext_f = 3'd0; known = 1'b1; end
                    5'd0: begin family = 4'd6; ext_f = 3'd0; known = 1'b1; end
                    default: begin family = 4'd6; ext_f = 3'd0; known = 1'b0; end
                endcase
            end
            6'h2d: begin family = 4'd3; known = 1'b1; end
            6'h2e: begin family = 4'd3; known = 1'b1; end
            6'h2f: begin family = 4'd3; known = 1'b1; end
            6'h35: begin family = 4'd2; known = 1'b1; end
            default: ;
            endcase
        end
        3'b101: begin                       // OPFVF
            case (funct6)
            6'h00: begin family = 4'd6; known = 1'b1; end
            6'h02: begin family = 4'd6; known = 1'b1; end
            6'h04: begin family = 4'd6; known = 1'b1; end
            6'h06: begin family = 4'd6; known = 1'b1; end
            6'h08: begin family = 4'd6; known = 1'b1; end
            6'h09: begin family = 4'd6; known = 1'b1; end
            6'h0a: begin family = 4'd6; known = 1'b1; end
            6'h0e: begin family = 4'd6; known = 1'b1; end
            6'h0f: begin family = 4'd6; known = 1'b1; end
            6'h10: begin family = 4'd6; known = 1'b1; end
            6'h17: begin family = 4'd6; known = 1'b1; end
            6'h18: begin family = 4'd6; known = 1'b1; end
            6'h19: begin family = 4'd6; known = 1'b1; end
            6'h1b: begin family = 4'd6; known = 1'b1; end
            6'h1c: begin family = 4'd6; known = 1'b1; end
            6'h1d: begin family = 4'd6; known = 1'b1; end
            6'h1f: begin family = 4'd6; known = 1'b1; end
            6'h20: begin family = 4'd6; known = 1'b1; end
            6'h21: begin family = 4'd6; known = 1'b1; end
            6'h24: begin family = 4'd6; known = 1'b1; end
            6'h27: begin family = 4'd6; known = 1'b1; end
            6'h28: begin family = 4'd6; known = 1'b1; end
            6'h29: begin family = 4'd6; known = 1'b1; end
            6'h2a: begin family = 4'd6; known = 1'b1; end
            6'h2b: begin family = 4'd6; known = 1'b1; end
            6'h2c: begin family = 4'd6; known = 1'b1; end
            6'h2d: begin family = 4'd6; known = 1'b1; end
            6'h2e: begin family = 4'd6; known = 1'b1; end
            6'h2f: begin family = 4'd6; known = 1'b1; end
            6'h30: begin family = 4'd6; known = 1'b1; end
            6'h32: begin family = 4'd6; known = 1'b1; end
            6'h34: begin family = 4'd6; known = 1'b1; end
            6'h36: begin family = 4'd6; known = 1'b1; end
            6'h38: begin family = 4'd6; known = 1'b1; end
            6'h3c: begin family = 4'd6; known = 1'b1; end
            6'h3d: begin family = 4'd6; known = 1'b1; end
            6'h3e: begin family = 4'd6; known = 1'b1; end
            6'h3f: begin family = 4'd6; known = 1'b1; end
            default: ;
            endcase
        end
        3'b110: begin                       // OPMVX
            case (funct6)
            6'h08: begin family = 4'd6; known = 1'b1; end
            6'h09: begin family = 4'd6; known = 1'b1; end
            6'h0a: begin family = 4'd6; known = 1'b1; end
            6'h0b: begin family = 4'd6; known = 1'b1; end
            6'h0e: begin family = 4'd6; known = 1'b1; end
            6'h0f: begin family = 4'd6; known = 1'b1; end
            6'h10: begin family = 4'd6; known = 1'b1; end
            6'h20: begin family = 4'd6; known = 1'b1; end
            6'h21: begin family = 4'd6; known = 1'b1; end
            6'h22: begin family = 4'd6; known = 1'b1; end
            6'h23: begin family = 4'd6; known = 1'b1; end
            6'h24: begin family = 4'd6; known = 1'b1; end
            6'h25: begin family = 4'd6; known = 1'b1; end
            6'h26: begin family = 4'd6; known = 1'b1; end
            6'h27: begin family = 4'd6; known = 1'b1; end
            6'h29: begin family = 4'd6; known = 1'b1; end
            6'h2b: begin family = 4'd6; known = 1'b1; end
            6'h2d: begin family = 4'd6; known = 1'b1; end
            6'h2f: begin family = 4'd6; known = 1'b1; end
            6'h30: begin
                case (vs1)
                    5'd1, 5'd2, 5'd3, 5'd4, 5'd5, 5'd6, 5'd7, 5'd8, 5'd9, 5'd10, 5'd11, 5'd12, 5'd13, 5'd14, 5'd15, 5'd16, 5'd17, 5'd18, 5'd19, 5'd20, 5'd21, 5'd22, 5'd23, 5'd24, 5'd25, 5'd26, 5'd27, 5'd28, 5'd29, 5'd30, 5'd31: begin family = 4'd2; ext_f = 3'd0; known = 1'b1; end
                    5'd0: begin family = 4'd6; ext_f = 3'd0; known = 1'b1; end
                    default: begin family = 4'd6; ext_f = 3'd0; known = 1'b0; end
                endcase
            end
            6'h31: begin
                case (vs1)
                    5'd1, 5'd2, 5'd3, 5'd4, 5'd5, 5'd6, 5'd7, 5'd8, 5'd9, 5'd10, 5'd11, 5'd12, 5'd13, 5'd14, 5'd15, 5'd16, 5'd17, 5'd18, 5'd19, 5'd20, 5'd21, 5'd22, 5'd23, 5'd24, 5'd25, 5'd26, 5'd27, 5'd28, 5'd29, 5'd30, 5'd31: begin family = 4'd2; ext_f = 3'd0; known = 1'b1; end
                    5'd0: begin family = 4'd6; ext_f = 3'd0; known = 1'b1; end
                    default: begin family = 4'd6; ext_f = 3'd0; known = 1'b0; end
                endcase
            end
            6'h32: begin family = 4'd2; known = 1'b1; end
            6'h33: begin family = 4'd2; known = 1'b1; end
            6'h34: begin family = 4'd7; known = 1'b1; end
            6'h35: begin family = 4'd7; known = 1'b1; end
            6'h36: begin family = 4'd7; known = 1'b1; end
            6'h37: begin family = 4'd7; known = 1'b1; end
            6'h38: begin family = 4'd2; known = 1'b1; end
            6'h3a: begin family = 4'd2; known = 1'b1; end
            6'h3b: begin family = 4'd2; known = 1'b1; end
            6'h3c: begin family = 4'd2; known = 1'b1; end
            6'h3d: begin family = 4'd2; known = 1'b1; end
            6'h3e: begin family = 4'd6; known = 1'b1; end
            6'h3f: begin family = 4'd2; known = 1'b1; end
            default: ;
            endcase
        end
        default: ;
        endcase
    end
endmodule
