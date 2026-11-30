//======================================================================
// aq_rvv_uop_map.v -- P2g-3b IDU vector decode -> engine uop mapping
//
// Maps executable RVV 1.0 forms onto the integer ALU and shared MDU.
// ALU forms remain OPIVV; multiply/divide/MAC support OPMVV and OPMVX.
// Widening, fixed-point multiply, reductions and FP still trap here.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif
module aq_rvv_uop_map (
    input      [2:0] form,
    input      [5:0] funct6,
    input            vm,
    input      [4:0] vs2,
    input      [4:0] vs1,
    input      [4:0] vd,
    input      [2:0] vsew,
    input      [2:0] vlmul,
    input      [7:0] vl,
    input      [6:0] vstart,
    output reg       supported,
    output reg [5:0] uop_op,
    output     [2:0] uop_sew,
    output     [2:0] uop_vlmul,
    output     [7:0] uop_vl,
    output     [6:0] uop_vstart,
    output           uop_vm,
    output     [4:0] uop_vd,
    output     [4:0] uop_vs2,
    output     [4:0] uop_vs1,
    output           uop_scalar_en
);
    localparam [2:0] F_OPIVV = 3'b000,
                     F_OPIVX = 3'b100,
                     F_OPIVI = 3'b011,
                     F_OPMVV = 3'b010,
                     F_OPMVX = 3'b110,
                     F_OPFVV = 3'b001,
                     F_OPFVF = 3'b101;
    localparam [4:0] A_ADD=5'd0, A_SUB=5'd1, A_AND=5'd2, A_OR=5'd3,
                     A_XOR=5'd4, A_SLL=5'd5, A_SRL=5'd6, A_SRA=5'd7,
                     A_SLT=5'd8, A_SLTU=5'd9, A_MIN=5'd10, A_MAX=5'd11,
                     A_MINU=5'd12, A_MAXU=5'd13, A_MV=5'd15,
                     A_ROL=5'd16, A_ROR=5'd17;

    always @(*) begin
        supported = 1'b0;
        uop_op = 6'd0;
        if (form == F_OPIVV) begin
            case (funct6)
            6'h00: begin supported=1'b1; uop_op=A_ADD;  end
            6'h02: begin supported=1'b1; uop_op=A_SUB;  end
            6'h04: begin supported=1'b1; uop_op=A_MINU; end
            6'h05: begin supported=1'b1; uop_op=A_MIN;  end
            6'h06: begin supported=1'b1; uop_op=A_MAXU; end
            6'h07: begin supported=1'b1; uop_op=A_MAX;  end
            6'h09: begin supported=1'b1; uop_op=A_AND;  end
            6'h0a: begin supported=1'b1; uop_op=A_OR;   end
            6'h0b: begin supported=1'b1; uop_op=A_XOR;  end
            6'h14: begin supported=1'b1; uop_op=A_ROR;  end
            6'h15: begin supported=1'b1; uop_op=A_ROL;  end
            6'h17: if (vm && (vs2 == 5'd0)) begin supported=1'b1; uop_op=A_MV; end
            // 0x18 = vmseq and 0x19 = vmsne are mask-producing equality
            // compares and are not implemented; they must trap rather
            // than run as a less-than.  vmsltu/vmslt are 0x1a/0x1b.
            6'h1a: begin supported=1'b1; uop_op=A_SLTU; end
            6'h1b: begin supported=1'b1; uop_op=A_SLT;  end
            6'h25: begin supported=1'b1; uop_op=A_SLL;  end
            6'h28: begin supported=1'b1; uop_op=A_SRL;  end
            6'h29: begin supported=1'b1; uop_op=A_SRA;  end
            default: ;
            endcase
        end
        else if (form == F_OPMVV || form == F_OPMVX) begin
            supported = 1'b1;
            case (funct6)
            6'h24: uop_op = `RVV_MDU_MULHU; // vmulhu
            6'h25: uop_op = `RVV_MDU_MUL; // vmul
            6'h26: uop_op = `RVV_MDU_MULHSU; // vs2 signed, vs1 unsigned
            6'h27: uop_op = `RVV_MDU_MULH; // vmulh
            6'h29: uop_op = `RVV_MDU_MADD; // vs2 + vs1*vd
            6'h2b: uop_op = `RVV_MDU_NMSUB; // vs2 - vs1*vd
            6'h2d: uop_op = `RVV_MDU_MAC; // vd + vs2*vs1
            6'h2f: uop_op = `RVV_MDU_NMSAC; // vd - vs2*vs1
            6'h20: uop_op = `RVV_MDU_DIVU;
            6'h21: uop_op = `RVV_MDU_DIV;
            6'h22: uop_op = `RVV_MDU_REMU;
            6'h23: uop_op = `RVV_MDU_REM;
            default: supported = 1'b0;
            endcase
        end
    end
    assign uop_sew    = vsew;
    assign uop_vlmul  = vlmul;
    assign uop_vl     = vl;
    assign uop_vstart = vstart;
    assign uop_vm     = vm;
    assign uop_vd     = vd;
    assign uop_vs2    = vs2;
    assign uop_vs1    = vs1;
    assign uop_scalar_en = (form == F_OPMVX);
endmodule
