//======================================================================
// aq_rvv_sh_stage.v -- one stage of the P2b segmented barrel shifter
//
// K selects a right shift by S = 1<<K (1,2,4,8,16,32).  The stage is a
// single 64-bit data path: it shifts the whole 64-bit vector right by S
// and then, per element, selects either the unshifted element, the
// in-element shifted bits, or the fill bits.  The fill is:
//   mode 0 : zero                       (SRL/SLL)
//   mode 1 : replicated sign            (SRA)
//   mode 2 : the low S bits wrapped     (ROR/ROL)
//
// The masks/fill are generated per SEW; the 64-bit data mux itself is
// shared, not replicated once per SEW.
//======================================================================
module aq_rvv_sh_stage #(
    parameter K = 0
)(
    input  [63:0] data,
    input  [63:0] shamt,
    input  [2:0]  sew,
    input  [1:0]  mode,
    output [63:0] out
);
    localparam S = 1 << K;

    reg [63:0] cm8, um8, fv8;
    reg [63:0] cm16, um16, fv16;
    reg [63:0] cm32, um32, fv32;
    reg [63:0] cm64, um64, fv64;
    reg [63:0] ctrl_mask, use_mask, fillv;

    generate
        //--------------------------------------------------------------
        // 8-bit elements
        //--------------------------------------------------------------
        if (K < 3) begin : g8
            integer e;
            reg ctrl;
            reg [7:0] fill8;
            always @* begin
                cm8 = 64'b0;
                um8 = 64'b0;
                fv8 = 64'b0;
                for (e = 0; e < 8; e = e + 1) begin
                    ctrl = shamt[e*8 + K];
                    cm8[e*8 +: 8] = {8{ctrl}};
                    um8[e*8 +: 8] = ctrl ? (8'hFF >> S) : 8'h00;
                    if (mode == 2'd1)
                        fill8 = {8{data[e*8 + 7]}};
                    else if (mode == 2'd2)
                        fill8 = {{(8-S){1'b0}}, data[e*8 +: S]};
                    else
                        fill8 = 8'h00;
                    fv8[e*8 +: 8] = ctrl ? (fill8 << (8-S)) : 8'h00;
                end
            end
        end else begin : g8_off
            always @(data or shamt or sew or mode) begin cm8 = 64'b0; um8 = 64'b0; fv8 = 64'b0; end
        end

        //--------------------------------------------------------------
        // 16-bit elements
        //--------------------------------------------------------------
        if (K < 4) begin : g16
            integer e;
            reg ctrl;
            reg [15:0] fill16;
            always @* begin
                cm16 = 64'b0;
                um16 = 64'b0;
                fv16 = 64'b0;
                for (e = 0; e < 4; e = e + 1) begin
                    ctrl = shamt[e*16 + K];
                    cm16[e*16 +: 16] = {16{ctrl}};
                    um16[e*16 +: 16] = ctrl ? (16'hFFFF >> S) : 16'h0000;
                    if (mode == 2'd1)
                        fill16 = {16{data[e*16 + 15]}};
                    else if (mode == 2'd2)
                        fill16 = {{(16-S){1'b0}}, data[e*16 +: S]};
                    else
                        fill16 = 16'h0000;
                    fv16[e*16 +: 16] = ctrl ? (fill16 << (16-S)) : 16'h0000;
                end
            end
        end else begin : g16_off
            always @(data or shamt or sew or mode) begin cm16 = 64'b0; um16 = 64'b0; fv16 = 64'b0; end
        end

        //--------------------------------------------------------------
        // 32-bit elements
        //--------------------------------------------------------------
        if (K < 5) begin : g32
            integer e;
            reg ctrl;
            reg [31:0] fill32;
            always @* begin
                cm32 = 64'b0;
                um32 = 64'b0;
                fv32 = 64'b0;
                for (e = 0; e < 2; e = e + 1) begin
                    ctrl = shamt[e*32 + K];
                    cm32[e*32 +: 32] = {32{ctrl}};
                    um32[e*32 +: 32] = ctrl ? (32'hFFFFFFFF >> S) : 32'h00000000;
                    if (mode == 2'd1)
                        fill32 = {32{data[e*32 + 31]}};
                    else if (mode == 2'd2)
                        fill32 = {{(32-S){1'b0}}, data[e*32 +: S]};
                    else
                        fill32 = 32'h00000000;
                    fv32[e*32 +: 32] = ctrl ? (fill32 << (32-S)) : 32'h00000000;
                end
            end
        end else begin : g32_off
            always @(data or shamt or sew or mode) begin cm32 = 64'b0; um32 = 64'b0; fv32 = 64'b0; end
        end

        //--------------------------------------------------------------
        // 64-bit element
        //--------------------------------------------------------------
        if (K < 6) begin : g64
            reg ctrl;
            reg [63:0] fill64;
            always @* begin
                cm64 = 64'b0;
                um64 = 64'b0;
                fv64 = 64'b0;
                ctrl = shamt[K];
                cm64 = {64{ctrl}};
                um64 = ctrl ? (64'hFFFFFFFFFFFFFFFF >> S) : 64'h0;
                if (mode == 2'd1)
                    fill64 = {64{data[63]}};
                else if (mode == 2'd2)
                    fill64 = {{(64-S){1'b0}}, data[0 +: S]};
                else
                    fill64 = 64'h0;
                fv64 = ctrl ? (fill64 << (64-S)) : 64'h0;
            end
        end else begin : g64_off
            always @(data or shamt or sew or mode) begin cm64 = 64'b0; um64 = 64'b0; fv64 = 64'b0; end
        end
    endgenerate

    always @* begin
        case (sew)
        3'd0: begin ctrl_mask = cm8;  use_mask = um8;  fillv = fv8;  end
        3'd1: begin ctrl_mask = cm16; use_mask = um16; fillv = fv16; end
        3'd2: begin ctrl_mask = cm32; use_mask = um32; fillv = fv32; end
        default: begin ctrl_mask = cm64; use_mask = um64; fillv = fv64; end
        endcase
    end

    assign out = (data & ~ctrl_mask) | ((data >> S) & use_mask) | fillv;
endmodule
