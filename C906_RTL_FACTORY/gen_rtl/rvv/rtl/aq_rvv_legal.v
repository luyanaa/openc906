//======================================================================
// aq_rvv_legal.v -- GENERATED FILE, DO NOT EDIT
//
// Source:    rvv/isa/rvv_vec_legal.enc
// Generator: rvv/isa/gen_rvv_legal.py
//
// Encoding legality for the OP-V arithmetic space, read out of a RISC-V
// disassembler.  aq_rvv_decd's encoding table is hand-written; this module
// is the reference its unit test compares against.
//
// The vs1 field is a selector in some spaces and data in others, decided
// per vm by how many distinct instructions the sweep found.
//
// Check for drift:  python3 rvv/isa/gen_rvv_legal.py --check
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

`ifndef AQ_RVV_LEGAL_N
`define AQ_RVV_LEGAL_N 540        // legal (form, funct6, vm) keys
`endif

module aq_rvv_legal (
    input      [2:0]  form,
    input      [5:0]  funct6,
    input             vm,
    input      [4:0]  vs1,
    output reg        legal
);
    always @(*) begin
        legal = 1'b0;
        case (form)
        3'b000: begin                       // OPIVV
            case (funct6)
            6'h00: legal = (!vm) || (vm);
            6'h01: legal = (!vm) || (vm);
            6'h02: legal = (!vm) || (vm);
            6'h04: legal = (!vm) || (vm);
            6'h05: legal = (!vm) || (vm);
            6'h06: legal = (!vm) || (vm);
            6'h07: legal = (!vm) || (vm);
            6'h09: legal = (!vm) || (vm);
            6'h0a: legal = (!vm) || (vm);
            6'h0b: legal = (!vm) || (vm);
            6'h0c: legal = (!vm) || (vm);
            6'h0e: legal = (!vm) || (vm);
            6'h10: legal = (!vm);
            6'h11: legal = (!vm) || (vm);
            6'h12: legal = (!vm);
            6'h13: legal = (!vm) || (vm);
            6'h14: legal = (!vm) || (vm);
            6'h15: legal = (!vm) || (vm);
            6'h17: legal = (!vm) || (vm);
            6'h18: legal = (!vm) || (vm);
            6'h19: legal = (!vm) || (vm);
            6'h1a: legal = (!vm) || (vm);
            6'h1b: legal = (!vm) || (vm);
            6'h1c: legal = (!vm) || (vm);
            6'h1d: legal = (!vm) || (vm);
            6'h20: legal = (!vm) || (vm);
            6'h21: legal = (!vm) || (vm);
            6'h22: legal = (!vm) || (vm);
            6'h23: legal = (!vm) || (vm);
            6'h25: legal = (!vm) || (vm);
            6'h27: legal = (!vm) || (vm);
            6'h28: legal = (!vm) || (vm);
            6'h29: legal = (!vm) || (vm);
            6'h2a: legal = (!vm) || (vm);
            6'h2b: legal = (!vm) || (vm);
            6'h2c: legal = (!vm) || (vm);
            6'h2d: legal = (!vm) || (vm);
            6'h2e: legal = (!vm) || (vm);
            6'h2f: legal = (!vm) || (vm);
            6'h30: legal = (!vm) || (vm);
            6'h31: legal = (!vm) || (vm);
            6'h35: legal = (!vm) || (vm);
            default: ;
            endcase
        end
        3'b001: begin                       // OPFVV
            case (funct6)
            6'h00: legal = (!vm) || (vm);
            6'h01: legal = (!vm) || (vm);
            6'h02: legal = (!vm) || (vm);
            6'h03: legal = (!vm) || (vm);
            6'h04: legal = (!vm) || (vm);
            6'h05: legal = (!vm) || (vm);
            6'h06: legal = (!vm) || (vm);
            6'h07: legal = (!vm) || (vm);
            6'h08: legal = (!vm) || (vm);
            6'h09: legal = (!vm) || (vm);
            6'h0a: legal = (!vm) || (vm);
            6'h10: legal = (vm && (vs1 == 5'd0));
            6'h12: legal = (!vm && (vs1 == 5'd0 || vs1 == 5'd1 || vs1 == 5'd2 || vs1 == 5'd3 || vs1 == 5'd6 || vs1 == 5'd7 || vs1 == 5'd8 || vs1 == 5'd9 || vs1 == 5'd10 || vs1 == 5'd11 || vs1 == 5'd12 || vs1 == 5'd14 || vs1 == 5'd15 || vs1 == 5'd16 || vs1 == 5'd17 || vs1 == 5'd18 || vs1 == 5'd19 || vs1 == 5'd20 || vs1 == 5'd21 || vs1 == 5'd22 || vs1 == 5'd23)) || (vm && (vs1 == 5'd0 || vs1 == 5'd1 || vs1 == 5'd2 || vs1 == 5'd3 || vs1 == 5'd6 || vs1 == 5'd7 || vs1 == 5'd8 || vs1 == 5'd9 || vs1 == 5'd10 || vs1 == 5'd11 || vs1 == 5'd12 || vs1 == 5'd14 || vs1 == 5'd15 || vs1 == 5'd16 || vs1 == 5'd17 || vs1 == 5'd18 || vs1 == 5'd19 || vs1 == 5'd20 || vs1 == 5'd21 || vs1 == 5'd22 || vs1 == 5'd23));
            6'h13: legal = (!vm && (vs1 == 5'd0 || vs1 == 5'd4 || vs1 == 5'd5 || vs1 == 5'd16)) || (vm && (vs1 == 5'd0 || vs1 == 5'd4 || vs1 == 5'd5 || vs1 == 5'd16));
            6'h18: legal = (!vm) || (vm);
            6'h19: legal = (!vm) || (vm);
            6'h1b: legal = (!vm) || (vm);
            6'h1c: legal = (!vm) || (vm);
            6'h20: legal = (!vm) || (vm);
            6'h24: legal = (!vm) || (vm);
            6'h28: legal = (!vm) || (vm);
            6'h29: legal = (!vm) || (vm);
            6'h2a: legal = (!vm) || (vm);
            6'h2b: legal = (!vm) || (vm);
            6'h2c: legal = (!vm) || (vm);
            6'h2d: legal = (!vm) || (vm);
            6'h2e: legal = (!vm) || (vm);
            6'h2f: legal = (!vm) || (vm);
            6'h30: legal = (!vm) || (vm);
            6'h31: legal = (!vm) || (vm);
            6'h32: legal = (!vm) || (vm);
            6'h33: legal = (!vm) || (vm);
            6'h34: legal = (!vm) || (vm);
            6'h36: legal = (!vm) || (vm);
            6'h38: legal = (!vm) || (vm);
            6'h3c: legal = (!vm) || (vm);
            6'h3d: legal = (!vm) || (vm);
            6'h3e: legal = (!vm) || (vm);
            6'h3f: legal = (!vm) || (vm);
            default: ;
            endcase
        end
        3'b010: begin                       // OPMVV
            case (funct6)
            6'h00: legal = (!vm) || (vm);
            6'h01: legal = (!vm) || (vm);
            6'h02: legal = (!vm) || (vm);
            6'h03: legal = (!vm) || (vm);
            6'h04: legal = (!vm) || (vm);
            6'h05: legal = (!vm) || (vm);
            6'h06: legal = (!vm) || (vm);
            6'h07: legal = (!vm) || (vm);
            6'h08: legal = (!vm) || (vm);
            6'h09: legal = (!vm) || (vm);
            6'h0a: legal = (!vm) || (vm);
            6'h0b: legal = (!vm) || (vm);
            6'h10: legal = (!vm && (vs1 == 5'd16 || vs1 == 5'd17)) || (vm && (vs1 == 5'd0 || vs1 == 5'd16 || vs1 == 5'd17));
            6'h12: legal = (!vm && (vs1 == 5'd2 || vs1 == 5'd3 || vs1 == 5'd4 || vs1 == 5'd5 || vs1 == 5'd6 || vs1 == 5'd7 || vs1 == 5'd8 || vs1 == 5'd9 || vs1 == 5'd10 || vs1 == 5'd12 || vs1 == 5'd13 || vs1 == 5'd14)) || (vm && (vs1 == 5'd2 || vs1 == 5'd3 || vs1 == 5'd4 || vs1 == 5'd5 || vs1 == 5'd6 || vs1 == 5'd7 || vs1 == 5'd8 || vs1 == 5'd9 || vs1 == 5'd10 || vs1 == 5'd12 || vs1 == 5'd13 || vs1 == 5'd14));
            6'h14: legal = (!vm && (vs1 == 5'd1 || vs1 == 5'd2 || vs1 == 5'd3 || vs1 == 5'd16 || vs1 == 5'd17)) || (vm && (vs1 == 5'd1 || vs1 == 5'd2 || vs1 == 5'd3 || vs1 == 5'd16 || vs1 == 5'd17));
            6'h17: legal = (vm);
            6'h18: legal = (vm);
            6'h19: legal = (vm);
            6'h1a: legal = (vm);
            6'h1b: legal = (vm);
            6'h1c: legal = (vm);
            6'h1d: legal = (vm);
            6'h1e: legal = (vm);
            6'h1f: legal = (vm);
            6'h20: legal = (!vm) || (vm);
            6'h21: legal = (!vm) || (vm);
            6'h22: legal = (!vm) || (vm);
            6'h23: legal = (!vm) || (vm);
            6'h24: legal = (!vm) || (vm);
            6'h25: legal = (!vm) || (vm);
            6'h26: legal = (!vm) || (vm);
            6'h27: legal = (!vm) || (vm);
            6'h29: legal = (!vm) || (vm);
            6'h2b: legal = (!vm) || (vm);
            6'h2d: legal = (!vm) || (vm);
            6'h2f: legal = (!vm) || (vm);
            6'h30: legal = (!vm) || (vm);
            6'h31: legal = (!vm) || (vm);
            6'h32: legal = (!vm) || (vm);
            6'h33: legal = (!vm) || (vm);
            6'h34: legal = (!vm) || (vm);
            6'h35: legal = (!vm) || (vm);
            6'h36: legal = (!vm) || (vm);
            6'h37: legal = (!vm) || (vm);
            6'h38: legal = (!vm) || (vm);
            6'h3a: legal = (!vm) || (vm);
            6'h3b: legal = (!vm) || (vm);
            6'h3c: legal = (!vm) || (vm);
            6'h3d: legal = (!vm) || (vm);
            6'h3f: legal = (!vm) || (vm);
            default: ;
            endcase
        end
        3'b011: begin                       // OPIVI
            case (funct6)
            6'h00: legal = (!vm) || (vm);
            6'h03: legal = (!vm) || (vm);
            6'h09: legal = (!vm) || (vm);
            6'h0a: legal = (!vm) || (vm);
            6'h0b: legal = (!vm) || (vm);
            6'h0c: legal = (!vm) || (vm);
            6'h0e: legal = (!vm) || (vm);
            6'h0f: legal = (!vm) || (vm);
            6'h10: legal = (!vm);
            6'h11: legal = (!vm) || (vm);
            6'h14: legal = (!vm) || (vm);
            6'h15: legal = (!vm) || (vm);
            6'h17: legal = (!vm) || (vm);
            6'h18: legal = (!vm) || (vm);
            6'h19: legal = (!vm) || (vm);
            6'h1c: legal = (!vm) || (vm);
            6'h1d: legal = (!vm) || (vm);
            6'h1e: legal = (!vm) || (vm);
            6'h1f: legal = (!vm) || (vm);
            6'h20: legal = (!vm) || (vm);
            6'h21: legal = (!vm) || (vm);
            6'h25: legal = (!vm) || (vm);
            6'h27: legal = (vm && (vs1 == 5'd0 || vs1 == 5'd1 || vs1 == 5'd3 || vs1 == 5'd7));
            6'h28: legal = (!vm) || (vm);
            6'h29: legal = (!vm) || (vm);
            6'h2a: legal = (!vm) || (vm);
            6'h2b: legal = (!vm) || (vm);
            6'h2c: legal = (!vm) || (vm);
            6'h2d: legal = (!vm) || (vm);
            6'h2e: legal = (!vm) || (vm);
            6'h2f: legal = (!vm) || (vm);
            6'h35: legal = (!vm) || (vm);
            default: ;
            endcase
        end
        3'b100: begin                       // OPIVX
            case (funct6)
            6'h00: legal = (!vm) || (vm);
            6'h01: legal = (!vm) || (vm);
            6'h02: legal = (!vm) || (vm);
            6'h03: legal = (!vm) || (vm);
            6'h04: legal = (!vm) || (vm);
            6'h05: legal = (!vm) || (vm);
            6'h06: legal = (!vm) || (vm);
            6'h07: legal = (!vm) || (vm);
            6'h09: legal = (!vm) || (vm);
            6'h0a: legal = (!vm) || (vm);
            6'h0b: legal = (!vm) || (vm);
            6'h0c: legal = (!vm) || (vm);
            6'h0e: legal = (!vm) || (vm);
            6'h0f: legal = (!vm) || (vm);
            6'h10: legal = (!vm);
            6'h11: legal = (!vm) || (vm);
            6'h12: legal = (!vm);
            6'h13: legal = (!vm) || (vm);
            6'h14: legal = (!vm) || (vm);
            6'h15: legal = (!vm) || (vm);
            6'h17: legal = (!vm) || (vm);
            6'h18: legal = (!vm) || (vm);
            6'h19: legal = (!vm) || (vm);
            6'h1a: legal = (!vm) || (vm);
            6'h1b: legal = (!vm) || (vm);
            6'h1c: legal = (!vm) || (vm);
            6'h1d: legal = (!vm) || (vm);
            6'h1e: legal = (!vm) || (vm);
            6'h1f: legal = (!vm) || (vm);
            6'h20: legal = (!vm) || (vm);
            6'h21: legal = (!vm) || (vm);
            6'h22: legal = (!vm) || (vm);
            6'h23: legal = (!vm) || (vm);
            6'h25: legal = (!vm) || (vm);
            6'h27: legal = (!vm) || (vm);
            6'h28: legal = (!vm) || (vm);
            6'h29: legal = (!vm) || (vm);
            6'h2a: legal = (!vm) || (vm);
            6'h2b: legal = (!vm) || (vm);
            6'h2c: legal = (!vm) || (vm);
            6'h2d: legal = (!vm) || (vm);
            6'h2e: legal = (!vm) || (vm);
            6'h2f: legal = (!vm) || (vm);
            6'h35: legal = (!vm) || (vm);
            default: ;
            endcase
        end
        3'b101: begin                       // OPFVF
            case (funct6)
            6'h00: legal = (!vm) || (vm);
            6'h02: legal = (!vm) || (vm);
            6'h04: legal = (!vm) || (vm);
            6'h06: legal = (!vm) || (vm);
            6'h08: legal = (!vm) || (vm);
            6'h09: legal = (!vm) || (vm);
            6'h0a: legal = (!vm) || (vm);
            6'h0e: legal = (!vm) || (vm);
            6'h0f: legal = (!vm) || (vm);
            6'h10: legal = (vm);
            6'h17: legal = (!vm) || (vm);
            6'h18: legal = (!vm) || (vm);
            6'h19: legal = (!vm) || (vm);
            6'h1b: legal = (!vm) || (vm);
            6'h1c: legal = (!vm) || (vm);
            6'h1d: legal = (!vm) || (vm);
            6'h1f: legal = (!vm) || (vm);
            6'h20: legal = (!vm) || (vm);
            6'h21: legal = (!vm) || (vm);
            6'h24: legal = (!vm) || (vm);
            6'h27: legal = (!vm) || (vm);
            6'h28: legal = (!vm) || (vm);
            6'h29: legal = (!vm) || (vm);
            6'h2a: legal = (!vm) || (vm);
            6'h2b: legal = (!vm) || (vm);
            6'h2c: legal = (!vm) || (vm);
            6'h2d: legal = (!vm) || (vm);
            6'h2e: legal = (!vm) || (vm);
            6'h2f: legal = (!vm) || (vm);
            6'h30: legal = (!vm) || (vm);
            6'h32: legal = (!vm) || (vm);
            6'h34: legal = (!vm) || (vm);
            6'h36: legal = (!vm) || (vm);
            6'h38: legal = (!vm) || (vm);
            6'h3c: legal = (!vm) || (vm);
            6'h3d: legal = (!vm) || (vm);
            6'h3e: legal = (!vm) || (vm);
            6'h3f: legal = (!vm) || (vm);
            default: ;
            endcase
        end
        3'b110: begin                       // OPMVX
            case (funct6)
            6'h08: legal = (!vm) || (vm);
            6'h09: legal = (!vm) || (vm);
            6'h0a: legal = (!vm) || (vm);
            6'h0b: legal = (!vm) || (vm);
            6'h0e: legal = (!vm) || (vm);
            6'h0f: legal = (!vm) || (vm);
            6'h10: legal = (vm);
            6'h20: legal = (!vm) || (vm);
            6'h21: legal = (!vm) || (vm);
            6'h22: legal = (!vm) || (vm);
            6'h23: legal = (!vm) || (vm);
            6'h24: legal = (!vm) || (vm);
            6'h25: legal = (!vm) || (vm);
            6'h26: legal = (!vm) || (vm);
            6'h27: legal = (!vm) || (vm);
            6'h29: legal = (!vm) || (vm);
            6'h2b: legal = (!vm) || (vm);
            6'h2d: legal = (!vm) || (vm);
            6'h2f: legal = (!vm) || (vm);
            6'h30: legal = (!vm) || (vm);
            6'h31: legal = (!vm) || (vm);
            6'h32: legal = (!vm) || (vm);
            6'h33: legal = (!vm) || (vm);
            6'h34: legal = (!vm) || (vm);
            6'h35: legal = (!vm) || (vm);
            6'h36: legal = (!vm) || (vm);
            6'h37: legal = (!vm) || (vm);
            6'h38: legal = (!vm) || (vm);
            6'h3a: legal = (!vm) || (vm);
            6'h3b: legal = (!vm) || (vm);
            6'h3c: legal = (!vm) || (vm);
            6'h3d: legal = (!vm) || (vm);
            6'h3e: legal = (!vm) || (vm);
            6'h3f: legal = (!vm) || (vm);
            default: ;
            endcase
        end
        default: ;
        endcase
    end
endmodule
