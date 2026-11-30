//======================================================================
// aq_rvv_mem_sem.v -- GENERATED FILE, DO NOT EDIT
//
// Source:    rvv/isa/rvv_mem_legal.enc
// Generator: rvv/isa/gen_rvv_mem_sem.py
//
// Operand families for the vector load/store space: given an encoding
// that is legal at all, which register groups does it touch and how
// wide is each one.  aq_rvv_decd derives those widths from its own
// hand-written table; tb_aq_rvv_mem_sem compares the two.  Family
// codes are documented in gen_rvv_mem_sem.py.
//
// Keys are (store, mop, lumop, width, nf, vm).  lumop is folded to
// zero when mop != 0: those bits are the vs2 register number there,
// not an operation selector.
//
// Check for drift:  python3 rvv/isa/gen_rvv_mem_sem.py --check
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

`ifndef AQ_RVV_MEM_SEM_N
`define AQ_RVV_MEM_SEM_N 598        // legal (store, mop, lumop, width, nf, vm) keys
`endif

module aq_rvv_mem_sem (
    input             store,
    input      [1:0]  mop,
    input      [4:0]  lumop,
    input      [2:0]  width,
    input      [2:0]  nf,
    input             vm,
    output reg [3:0]  family,   // 0 UNIT 1 FF 2 STRIDED 3 INDEXED 4 WHOLE 5 MASKMEM
    output reg        known     // an entry exists for this key
);
    always @(*) begin
        family = 4'd6;
        known  = 1'b0;
        case (mop)
        2'b00: begin
            case (lumop)
            5'd0: begin
                // UNIT
                case ({store, vm, nf, width})
                8'h00, 8'h05, 8'h06, 8'h07, 8'h08, 8'h0d, 8'h0e, 8'h0f,
                8'h10, 8'h15, 8'h16, 8'h17, 8'h18, 8'h1d, 8'h1e, 8'h1f,
                8'h20, 8'h25, 8'h26, 8'h27, 8'h28, 8'h2d, 8'h2e, 8'h2f,
                8'h30, 8'h35, 8'h36, 8'h37, 8'h38, 8'h3d, 8'h3e, 8'h3f,
                8'h40, 8'h45, 8'h46, 8'h47, 8'h48, 8'h4d, 8'h4e, 8'h4f,
                8'h50, 8'h55, 8'h56, 8'h57, 8'h58, 8'h5d, 8'h5e, 8'h5f,
                8'h60, 8'h65, 8'h66, 8'h67, 8'h68, 8'h6d, 8'h6e, 8'h6f,
                8'h70, 8'h75, 8'h76, 8'h77, 8'h78, 8'h7d, 8'h7e, 8'h7f,
                8'h80, 8'h85, 8'h86, 8'h87, 8'h88, 8'h8d, 8'h8e, 8'h8f,
                8'h90, 8'h95, 8'h96, 8'h97, 8'h98, 8'h9d, 8'h9e, 8'h9f,
                8'ha0, 8'ha5, 8'ha6, 8'ha7, 8'ha8, 8'had, 8'hae, 8'haf,
                8'hb0, 8'hb5, 8'hb6, 8'hb7, 8'hb8, 8'hbd, 8'hbe, 8'hbf,
                8'hc0, 8'hc5, 8'hc6, 8'hc7, 8'hc8, 8'hcd, 8'hce, 8'hcf,
                8'hd0, 8'hd5, 8'hd6, 8'hd7, 8'hd8, 8'hdd, 8'hde, 8'hdf,
                8'he0, 8'he5, 8'he6, 8'he7, 8'he8, 8'hed, 8'hee, 8'hef,
                8'hf0, 8'hf5, 8'hf6, 8'hf7, 8'hf8, 8'hfd, 8'hfe, 8'hff: begin family = 4'd0; known = 1'b1; end
                default: ;
                endcase
            end
            5'd8: begin
                // WHOLE
                case ({store, vm, nf, width})
                8'h40, 8'h45, 8'h46, 8'h47, 8'h48, 8'h4d, 8'h4e, 8'h4f,
                8'h58, 8'h5d, 8'h5e, 8'h5f, 8'h78, 8'h7d, 8'h7e, 8'h7f,
                8'hc0, 8'hc8, 8'hd8, 8'hf8: begin family = 4'd4; known = 1'b1; end
                default: ;
                endcase
            end
            5'd11: begin
                // MASKMEM
                case ({store, vm, nf, width})
                8'h40, 8'hc0: begin family = 4'd5; known = 1'b1; end
                default: ;
                endcase
            end
            5'd16: begin
                // FF
                case ({store, vm, nf, width})
                8'h00, 8'h05, 8'h06, 8'h07, 8'h08, 8'h0d, 8'h0e, 8'h0f,
                8'h10, 8'h15, 8'h16, 8'h17, 8'h18, 8'h1d, 8'h1e, 8'h1f,
                8'h20, 8'h25, 8'h26, 8'h27, 8'h28, 8'h2d, 8'h2e, 8'h2f,
                8'h30, 8'h35, 8'h36, 8'h37, 8'h38, 8'h3d, 8'h3e, 8'h3f,
                8'h40, 8'h45, 8'h46, 8'h47, 8'h48, 8'h4d, 8'h4e, 8'h4f,
                8'h50, 8'h55, 8'h56, 8'h57, 8'h58, 8'h5d, 8'h5e, 8'h5f,
                8'h60, 8'h65, 8'h66, 8'h67, 8'h68, 8'h6d, 8'h6e, 8'h6f,
                8'h70, 8'h75, 8'h76, 8'h77, 8'h78, 8'h7d, 8'h7e, 8'h7f: begin family = 4'd1; known = 1'b1; end
                default: ;
                endcase
            end
            default: ;
            endcase
        end
        2'b01: begin
            case (lumop)
            5'd0: begin
                // INDEXED
                case ({store, vm, nf, width})
                8'h00, 8'h05, 8'h06, 8'h07, 8'h08, 8'h0d, 8'h0e, 8'h0f,
                8'h10, 8'h15, 8'h16, 8'h17, 8'h18, 8'h1d, 8'h1e, 8'h1f,
                8'h20, 8'h25, 8'h26, 8'h27, 8'h28, 8'h2d, 8'h2e, 8'h2f,
                8'h30, 8'h35, 8'h36, 8'h37, 8'h38, 8'h3d, 8'h3e, 8'h3f,
                8'h40, 8'h45, 8'h46, 8'h47, 8'h48, 8'h4d, 8'h4e, 8'h4f,
                8'h50, 8'h55, 8'h56, 8'h57, 8'h58, 8'h5d, 8'h5e, 8'h5f,
                8'h60, 8'h65, 8'h66, 8'h67, 8'h68, 8'h6d, 8'h6e, 8'h6f,
                8'h70, 8'h75, 8'h76, 8'h77, 8'h78, 8'h7d, 8'h7e, 8'h7f,
                8'h80, 8'h85, 8'h86, 8'h87, 8'h88, 8'h8d, 8'h8e, 8'h8f,
                8'h90, 8'h95, 8'h96, 8'h97, 8'h98, 8'h9d, 8'h9e, 8'h9f,
                8'ha0, 8'ha5, 8'ha6, 8'ha7, 8'ha8, 8'had, 8'hae, 8'haf,
                8'hb0, 8'hb5, 8'hb6, 8'hb7, 8'hb8, 8'hbd, 8'hbe, 8'hbf,
                8'hc0, 8'hc5, 8'hc6, 8'hc7, 8'hc8, 8'hcd, 8'hce, 8'hcf,
                8'hd0, 8'hd5, 8'hd6, 8'hd7, 8'hd8, 8'hdd, 8'hde, 8'hdf,
                8'he0, 8'he5, 8'he6, 8'he7, 8'he8, 8'hed, 8'hee, 8'hef,
                8'hf0, 8'hf5, 8'hf6, 8'hf7, 8'hf8, 8'hfd, 8'hfe, 8'hff: begin family = 4'd3; known = 1'b1; end
                default: ;
                endcase
            end
            default: ;
            endcase
        end
        2'b10: begin
            case (lumop)
            5'd0: begin
                // STRIDED
                case ({store, vm, nf, width})
                8'h00, 8'h05, 8'h06, 8'h07, 8'h08, 8'h0d, 8'h0e, 8'h0f,
                8'h10, 8'h15, 8'h16, 8'h17, 8'h18, 8'h1d, 8'h1e, 8'h1f,
                8'h20, 8'h25, 8'h26, 8'h27, 8'h28, 8'h2d, 8'h2e, 8'h2f,
                8'h30, 8'h35, 8'h36, 8'h37, 8'h38, 8'h3d, 8'h3e, 8'h3f,
                8'h40, 8'h45, 8'h46, 8'h47, 8'h48, 8'h4d, 8'h4e, 8'h4f,
                8'h50, 8'h55, 8'h56, 8'h57, 8'h58, 8'h5d, 8'h5e, 8'h5f,
                8'h60, 8'h65, 8'h66, 8'h67, 8'h68, 8'h6d, 8'h6e, 8'h6f,
                8'h70, 8'h75, 8'h76, 8'h77, 8'h78, 8'h7d, 8'h7e, 8'h7f,
                8'h80, 8'h85, 8'h86, 8'h87, 8'h88, 8'h8d, 8'h8e, 8'h8f,
                8'h90, 8'h95, 8'h96, 8'h97, 8'h98, 8'h9d, 8'h9e, 8'h9f,
                8'ha0, 8'ha5, 8'ha6, 8'ha7, 8'ha8, 8'had, 8'hae, 8'haf,
                8'hb0, 8'hb5, 8'hb6, 8'hb7, 8'hb8, 8'hbd, 8'hbe, 8'hbf,
                8'hc0, 8'hc5, 8'hc6, 8'hc7, 8'hc8, 8'hcd, 8'hce, 8'hcf,
                8'hd0, 8'hd5, 8'hd6, 8'hd7, 8'hd8, 8'hdd, 8'hde, 8'hdf,
                8'he0, 8'he5, 8'he6, 8'he7, 8'he8, 8'hed, 8'hee, 8'hef,
                8'hf0, 8'hf5, 8'hf6, 8'hf7, 8'hf8, 8'hfd, 8'hfe, 8'hff: begin family = 4'd2; known = 1'b1; end
                default: ;
                endcase
            end
            default: ;
            endcase
        end
        2'b11: begin
            case (lumop)
            5'd0: begin
                // INDEXED
                case ({store, vm, nf, width})
                8'h00, 8'h05, 8'h06, 8'h07, 8'h08, 8'h0d, 8'h0e, 8'h0f,
                8'h10, 8'h15, 8'h16, 8'h17, 8'h18, 8'h1d, 8'h1e, 8'h1f,
                8'h20, 8'h25, 8'h26, 8'h27, 8'h28, 8'h2d, 8'h2e, 8'h2f,
                8'h30, 8'h35, 8'h36, 8'h37, 8'h38, 8'h3d, 8'h3e, 8'h3f,
                8'h40, 8'h45, 8'h46, 8'h47, 8'h48, 8'h4d, 8'h4e, 8'h4f,
                8'h50, 8'h55, 8'h56, 8'h57, 8'h58, 8'h5d, 8'h5e, 8'h5f,
                8'h60, 8'h65, 8'h66, 8'h67, 8'h68, 8'h6d, 8'h6e, 8'h6f,
                8'h70, 8'h75, 8'h76, 8'h77, 8'h78, 8'h7d, 8'h7e, 8'h7f,
                8'h80, 8'h85, 8'h86, 8'h87, 8'h88, 8'h8d, 8'h8e, 8'h8f,
                8'h90, 8'h95, 8'h96, 8'h97, 8'h98, 8'h9d, 8'h9e, 8'h9f,
                8'ha0, 8'ha5, 8'ha6, 8'ha7, 8'ha8, 8'had, 8'hae, 8'haf,
                8'hb0, 8'hb5, 8'hb6, 8'hb7, 8'hb8, 8'hbd, 8'hbe, 8'hbf,
                8'hc0, 8'hc5, 8'hc6, 8'hc7, 8'hc8, 8'hcd, 8'hce, 8'hcf,
                8'hd0, 8'hd5, 8'hd6, 8'hd7, 8'hd8, 8'hdd, 8'hde, 8'hdf,
                8'he0, 8'he5, 8'he6, 8'he7, 8'he8, 8'hed, 8'hee, 8'hef,
                8'hf0, 8'hf5, 8'hf6, 8'hf7, 8'hf8, 8'hfd, 8'hfe, 8'hff: begin family = 4'd3; known = 1'b1; end
                default: ;
                endcase
            end
            default: ;
            endcase
        end
        default: ;
        endcase
    end
endmodule
