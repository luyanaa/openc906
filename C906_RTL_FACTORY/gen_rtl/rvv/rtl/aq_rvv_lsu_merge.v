//======================================================================
// aq_rvv_lsu_merge.v -- where one loaded element goes in the vector RF
//
// The AG hands a vector load back one doubleword at a time:
//
//   lsu_vlsu_data[63:0]       the beat
//   lsu_vlsu_bytes_vld[7:0]   which bytes of that beat this access owns
//   lsu_vlsu_data_vld         the beat is present
//
// and the byte mask is already placed: aq_lsu_ag does
//
//   access_bytes_vld     = ag_pipe_bytes_vld & bytes_vld_vmask   (:1474)
//   ag_pipe_access_bytes_vld = ag_pipe_addr[3] ? {bytes,8'b0}
//                                              : {8'b0,bytes}    (:1479)
//
// so the mask's lanes are absolute lanes of the 64-bit value, split by the
// address bit that selects the half.  A load therefore needs no shifting on
// this side; it needs two things the AG cannot know: *which* vector register
// and *which* 64-bit half the element belongs to, and a merge that leaves
// every other byte of that doubleword alone (pre-vstart elements, tail
// elements, and the other elements of the beat).
//
// Address arithmetic, for element `ele` of SEW bytes:
//
//   off    = ele * SEW                      (bytes from the start of the group)
//   reg    = vd + off / 16                  (16 bytes per vector register)
//   in_reg = off mod 16                     (0..15 inside that register)
//   bank   = in_reg / 8                     (which 64-bit half)
//
// `elem * SEW` rather than the element index alone is the whole point: the
// 0.7.1 slice in aq_rvv_mem_unit merges at 32-bit granularity
// ({loaded_elem, old_beat[31:0]}, aq_rvv_mem_unit.v:69) which is right for the
// one SEW that unit supports and wrong for every other.
//
// merge is a byte mask, not a width case, so one expression covers e8..e64
// and also covers a partially valid beat, which is what a fault or a
// misaligned base produces.
//======================================================================
module aq_rvv_lsu_merge(
    // element
    input      [1:0]  sew,          // vtype vsew: 00=8 01=16 10=32 11=64
    input      [7:0]  ele,          // architectural element index
    input      [4:0]  vd,           // vd of the instruction
    // what the AG returned for this beat
    input      [63:0] ld_data,
    input      [7:0]  ld_bytes,
    input             ld_vld,
    // the doubleword the element lands in, read back from the RF
    input      [63:0] old_dw,
    // where to write it
    output     [4:0]  vreg,
    output            bank,
    output            wr_en,
    output     [63:0] wr_data,
    output     [7:0]  wr_bytes
);
    // ele * SEW as a shift; VLEN 128 with LMUL 8 and e8 gives ele up to 127,
    // so off reaches 127*8 = 1016 and needs 10 bits.
    wire [10:0] off    = {3'b000, ele} << sew;

    wire [6:0]  reg_off = off[10:4];
    wire [3:0]  in_reg  = off[3:0];

    assign vreg    = vd + reg_off[4:0];
    assign bank    = in_reg[3];

    // Every byte the AG marked valid takes the loaded value; every other byte
    // keeps what the RF already had.  Written per byte and not as
    // (old & ~mask) | (new & mask): `~ld_bytes` is an 8-bit self-determined
    // expression, so it would be zero-extended to 64 bits and clear the seven
    // bytes the mask says nothing about.
    assign wr_en    = ld_vld;

    // A disabled beat selects nothing, so wr_data is old_dw rather than "the
    // merge of whatever ld_data happened to hold".  wr_en already gates the
    // write; this only makes the disabled output defined, so a caller that
    // forgets wr_en still cannot corrupt the RF.
    wire [7:0] self = ld_bytes & {8{ld_vld}};
    assign wr_bytes = self;

    genvar b;
    generate
        for (b = 0; b < 8; b = b + 1) begin : g_byte
            assign wr_data[b*8 +: 8] = self[b] ? ld_data[b*8 +: 8]
                                               : old_dw[b*8 +: 8];
        end
    endgenerate
endmodule
