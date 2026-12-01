//======================================================================
// aq_rvv_math_rf_map.v -- P2u Unified Math RF address map
//
// FPR and VRF share four physical 64-bit banks but keep separate
// architectural address spaces:
//
//   f0..f31 : bank = freg[1:0]      row = freg[4:2]          (0..7)
//   v0..v31 : bank = vreg[1:0] ^ vreg[3:2] ^ {1'b0,vreg[4]} ^ beat
//             row  = 8 + (vreg[4:2] * NBEATS) + beat
//
// The folded-XOR bank map avoids the worst "all operands share the same
// beat" conflict of a direct beat-index bank map.  The row map is static;
// no register renaming is required.
//======================================================================
module aq_rvv_math_rf_map #(
    parameter VLEN   = 128,
    parameter NBEATS = VLEN / 64,
    parameter ROW_W  = 6
)(
    input             is_fp,
    input      [4:0]  reg_id,
    input      [1:0]  beat,
    output     [1:0]  bank,
    output     [ROW_W-1:0] row
);
    wire [1:0] b = (NBEATS == 2) ? {1'b0, beat[0]} : beat;

    wire [1:0] vbank = reg_id[1:0] ^ reg_id[3:2] ^ {1'b0, reg_id[4]} ^ b;
    wire [ROW_W-1:0] vrow = 8 + (reg_id[4:2] * NBEATS) + {{(ROW_W-2){1'b0}}, b};

    assign bank = is_fp ? reg_id[1:0] : vbank;
    assign row  = is_fp ? {{(ROW_W-3){1'b0}}, reg_id[4:2]} : vrow;
endmodule
