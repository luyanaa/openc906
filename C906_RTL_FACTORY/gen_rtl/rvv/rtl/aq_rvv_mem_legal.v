//======================================================================
// aq_rvv_mem_legal.v -- GENERATED FILE, DO NOT EDIT
//
// Source:    rvv/isa/rvv_mem_legal.enc
// Generator: rvv/isa/gen_rvv_mem.py
//
// Legal vector load/store encodings, read out of a RISC-V disassembler.
// tb_aq_rvv_mem_legal compares aq_rvv_decd's memory legality against this.
//
// Check for drift:  python3 rvv/isa/gen_rvv_mem.py --check
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

`ifndef AQ_RVV_MEM_LEGAL_N
`define AQ_RVV_MEM_LEGAL_N 139
`endif

module aq_rvv_mem_legal (
    input      [0:0]  store,
    input      [1:0]  mop,
    input      [4:0]  lumop,
    input      [2:0]  width,
    input      [2:0]  nf,
    input             mew,
    input             vm,
    output reg        legal
);
    // width 000/101/110/111 are the vector widths; 010/011 belong to the
    // scalar FP loads and 001/100 are unallocated there too
    reg [7:0] nf_m;
    reg [1:0] mew_m, vm_m;
    always @(*) begin
        legal = 1'b0;
        nf_m  = 8'h00;
        mew_m = 2'b00;
        vm_m  = 2'b00;
        case ({store, mop, lumop, width})
        13'b0_00_00000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_00_00000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_00_00000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_00_00000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_00_01000_000: begin nf_m = 8'h8b; mew_m = 2'b01; vm_m = 2'b10; end
        13'b0_00_01000_101: begin nf_m = 8'h8b; mew_m = 2'b01; vm_m = 2'b10; end
        13'b0_00_01000_110: begin nf_m = 8'h8b; mew_m = 2'b01; vm_m = 2'b10; end
        13'b0_00_01000_111: begin nf_m = 8'h8b; mew_m = 2'b01; vm_m = 2'b10; end
        13'b0_00_01011_000: begin nf_m = 8'h01; mew_m = 2'b01; vm_m = 2'b10; end
        13'b0_00_10000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_00_10000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_00_10000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_00_10000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_00000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_00000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_00000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_00000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_00001_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_00001_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_00001_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_00001_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_01000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_01000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_01000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_01000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_01011_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_01011_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_01011_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_01011_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_10000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_10000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_10000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_01_10000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_00000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_00000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_00000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_00000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_00001_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_00001_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_00001_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_00001_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_01000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_01000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_01000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_01000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_01011_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_01011_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_01011_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_01011_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_10000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_10000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_10000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_10_10000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_00000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_00000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_00000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_00000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_00001_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_00001_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_00001_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_00001_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_01000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_01000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_01000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_01000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_01011_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_01011_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_01011_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_01011_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_10000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_10000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_10000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b0_11_10000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_00_00000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_00_00000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_00_00000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_00_00000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_00_01000_000: begin nf_m = 8'h8b; mew_m = 2'b01; vm_m = 2'b10; end
        13'b1_00_01011_000: begin nf_m = 8'h01; mew_m = 2'b01; vm_m = 2'b10; end
        13'b1_01_00000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_00000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_00000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_00000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_00001_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_00001_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_00001_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_00001_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_01000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_01000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_01000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_01000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_01011_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_01011_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_01011_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_01011_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_10000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_10000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_10000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_01_10000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_00000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_00000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_00000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_00000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_00001_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_00001_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_00001_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_00001_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_01000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_01000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_01000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_01000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_01011_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_01011_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_01011_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_01011_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_10000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_10000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_10000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_10_10000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_00000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_00000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_00000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_00000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_00001_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_00001_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_00001_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_00001_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_01000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_01000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_01000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_01000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_01011_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_01011_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_01011_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_01011_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_10000_000: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_10000_101: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_10000_110: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        13'b1_11_10000_111: begin nf_m = 8'hff; mew_m = 2'b01; vm_m = 2'b11; end
        default: ;
        endcase
        legal = nf_m[nf] && mew_m[mew] && vm_m[vm];
    end
endmodule
