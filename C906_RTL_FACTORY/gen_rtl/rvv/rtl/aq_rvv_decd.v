//======================================================================
// aq_rvv_decd.v -- RVV 1.0 instruction decode (spec: riscv-v-spec 1.0)
//
// Replaces the 0.7.1 group classification that used to live inside
// aq_idu_id_decd.v. Encoding is taken verbatim from the RVV 1.0 tables
// (ch.16 "Vector Arithmetic Instruction Format", ch.17 "Vector Load/Store
// Instruction Format") and cross-checked against riscv-opcodes rv_v.
//
// Funk3 -> operand form (0x57):
//   000 OPIVV (vs2,vs1)  100 OPIVX (vs2,rs1)  011 OPIVI (vs2,simm5)
//   010 OPMVV (vs2,vs1)  110 OPMVX (vs2,rs1)  001 OPFVV  101 OPFVF
//   111 vset*
// OPMVV/OPMVX carry the mask/reduce/move side band, OPF* the FP side band.
// Per-class legal funct6 sets are the 64-bit masks below, generated from
// riscv-opcodes; any funct6 outside the mask is a reserved encoding and
// must trap, per spec ("reserved" != "nop").
//
// Note on state: a vector instruction with vtype.vill=1 is illegal; vl=0 is
// NOT illegal (it is a defined no-op), so vl is not an input here -- that
// check stays in aq_idu_id_decd (decd_vec_nop).
//======================================================================
module aq_rvv_decd (
    input  [31:0] inst,
    input         rvv_vill,
    output        vec_vld,
    output        vec_illegal,
    output [3:0]  vec_grp,
    output [5:0]  vec_funct6,
    output        vec_vm,
    output [4:0]  vec_vd,
    output [4:0]  vec_vs1,
    output [4:0]  vec_vs2,
    output [2:0]  vec_width,
    output [2:0]  vec_nf,
    output [1:0]  vec_mop,
    output        vec_mew,
    output        vec_ff
);
    localparam [3:0] G_VSETVLI = 4'd0, G_VSETVL  = 4'd1, G_VSETIVLI= 4'd2,
                     G_OPIVV   = 4'd3, G_OPIVX   = 4'd4, G_OPIVI   = 4'd5,
                     G_OPMVV   = 4'd6, G_OPMVX   = 4'd7, G_OPFVV   = 4'd8,
                     G_OPFVF   = 4'd9, G_VLOAD   = 4'd10,G_VSTORE  = 4'd11;

    // legal funct6 masks (bit f = funct6 value f is defined)
    localparam [63:0] M_OPIVV = 64'h0003ffaf3f8f5ef5;
    localparam [63:0] M_OPFVV = 64'hf15fff111b0d07ff;
    localparam [63:0] M_OPMVV = 64'hbdffaaffff950fff;
    localparam [63:0] M_OPIVI = 64'h0000ffa3f383de09;
    localparam [63:0] M_OPIVX = 64'h0000ffafff8fdefd;
    localparam [63:0] M_OPFVF = 64'hf155ff93bb81c755;
    localparam [63:0] M_OPMVX = 64'hfdffaaff0001cf00;

    wire [6:0] opcode = inst[6:0];
    wire [2:0] funct3 = inst[14:12];
    wire [5:0] funct6 = inst[31:26];

    assign vec_funct6 = funct6;
    assign vec_grp    = grp_r;
    assign vec_vd     = inst[11:7];
    assign vec_vs1    = inst[19:15];
    assign vec_vs2    = inst[24:20];
    assign vec_width  = funct3;
    assign vec_nf     = inst[31:29];
    assign vec_mew    = inst[28];
    assign vec_mop    = inst[27:26];
    assign vec_ff     = inst[20];           // load only: bit20 is part of lumop
    // vm lives at bit25 for *every* vector format (arithmetic: vm, memory: vm).
    // bit26 is the LSB of funct6, never vm.
    assign vec_vm     = inst[25];

    reg  [3:0] grp_r;
    reg        grp_ok;
    reg        legal;
    always @(*) begin
        grp_ok = 1'b0;
        legal  = 1'b0;
        grp_r = G_VSETVLI;
        case (opcode)
        7'b1010111: begin                       // 0x57 vector arithmetic
            grp_ok = 1'b1;
            case (funct3)
            3'b000: begin grp_r = G_OPIVV; legal = M_OPIVV[funct6]; end
            3'b100: begin grp_r = G_OPIVX; legal = M_OPIVX[funct6]; end
            3'b011: begin grp_r = G_OPIVI; legal = M_OPIVI[funct6]; end
            3'b010: begin grp_r = G_OPMVV; legal = M_OPMVV[funct6]; end
            3'b110: begin grp_r = G_OPMVX; legal = M_OPMVX[funct6]; end
            3'b001: begin grp_r = G_OPFVV; legal = M_OPFVV[funct6]; end
            3'b101: begin grp_r = G_OPFVF; legal = M_OPFVF[funct6]; end
            3'b111: begin
                if (!inst[31]) begin
                    grp_r = G_VSETVLI;  legal = 1'b1;   // vsetvli: zimm11
                end else if (!inst[30]) begin
                    // vsetvl needs funct7=1000000; anything else reserved
                    grp_r = G_VSETVL;   legal = (inst[29:25] == 5'b0);
                end else begin
                    grp_r = G_VSETIVLI; legal = 1'b1;   // vsetivli: zimm10
                end
            end
            default: legal = 1'b0;
            endcase
            // sub-opcode field checks that the funct6 mask cannot express
            if (legal && funct3 == 3'b010 && funct6 == 6'h10) begin
                // OPMVV 0x10: vs1 field selects vmv.x.s(0)/vcpop(0x10)/vfirst(0x11)
                legal = (vec_vs1 == 5'h00) || (vec_vs1 == 5'h10) || (vec_vs1 == 5'h11);
            end
            if (legal && funct3 == 3'b010 && funct6 == 6'h14 &&
                (vec_vs1 == 5'h00 || vec_vs1 >= 5'h04 && vec_vs1 <= 5'h0f)) begin
                legal = 1'b0;   // 0x14 only defines vmsbf/vmsof/vmsif/viota/vid
            end
        end
        7'b0000111: begin                       // 0x07 vector load
            grp_ok  = 1'b1;
            grp_r = G_VLOAD;
            // width 001..100 are reserved for memory ops
            legal = (funct3 == 3'b000) || (funct3 == 3'b101) ||
                    (funct3 == 3'b110) || (funct3 == 3'b111);
        end
        7'b0100111: begin                       // 0x27 vector store
            grp_ok  = 1'b1;
            grp_r = G_VSTORE;
            legal = (funct3 == 3'b000) || (funct3 == 3'b101) ||
                    (funct3 == 3'b110) || (funct3 == 3'b111);
        end
        default: ;
        endcase
    end

    assign vec_vld     = grp_ok;
    assign vec_illegal = grp_ok & (~legal | rvv_vill);
endmodule
