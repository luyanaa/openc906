//======================================================================
// aq_rvv_lsu_wdata.v -- one vector element on the LSU's store-data port
//
// The LSU takes vector store data through the 0.7.1 side port
// (vlsu_lsu_wdata / data_vld / data_shift / src2_reg / src2_depd).  The
// consumer is aq_lsu_dc, and it decides what to do with them in exactly
// one place:
//
//   vlsu_create_wdata_en = dc_stage_vld & dc_vfls & !dc_wdata_vld
//                          & vlsu_lsu_data_vld;            (aq_lsu_dc.v:1521)
//   ... dc_st_data_reg <= vlsu_lsu_wdata;
//       dc_src2_reg    <= vlsu_lsu_src2_reg;   // forwarding key
//       dc_src2_depd   <= vlsu_lsu_src2_depd;
//       dc_vlsu_data_shift <= vlsu_lsu_data_shift;
//   dc_st_data_shift = dc_data_shift + vlsu_fwd_data_shift; (aq_lsu_dc.v:1848)
//   dc_st_wdata      = ... vlsu_lsu_wdata ...               (aq_lsu_dc.v:1574)
//
// So the contract is: present the store data for the current store-stage
// beat, plus the *element's* byte offset inside the doubleword.  The LSU
// adds that offset to the address shift and rotates the data itself.  The
// data must therefore be valid bytes for every rotation, which is why the
// 0.7.1 align buffer fills the whole doubleword before it hands the value
// over (aq_vlsu_st_align_buffer.v:396-410 replicates a narrow element across
// the doubleword for exactly this reason).
//
// This block is the RVV 1.0 replacement for that last step, one element at a
// time:
//
//   lsu_wdata      = ele_data replicated to fill 64 bits
//   lsu_data_shift = (ele * element_bytes) mod 8
//   elem_mask      = the byte lanes the element occupies after that shift
//
// `ele` is the architectural element index, so the offset is a function of
// the instruction, not of how the beat was split: re-running a faulted store
// with a different vstart reproduces the same offset for the same element.
// The offset is relative to a beat base, i.e. it is exact when the vector
// base address is 8-byte aligned; a misaligned base shifts every element by
// the same amount and that is the AG's ag_dc_vlsu_wdata_shift, not this.
//
// Nothing here waits or counts.  Beats, elements and the RF read are the
// sequencer's job (aq_rvv_lsu_seq); this block only maps one element.
//======================================================================
module aq_rvv_lsu_wdata(
    // element view
    input      [1:0]  sew,          // vtype vsew: 00=8 01=16 10=32 11=64
    input      [7:0]  ele,          // architectural element index
    input      [63:0] ele_data,     // that element, right justified
    input             ele_vld,      // the RF side presents the element now
    input      [4:0]  src2_reg,     // vector register it was read from
    input             src2_depd,    // ... and it is not available yet
    // LSU store-data port
    output            lsu_data_vld,
    output     [63:0] lsu_wdata,
    output     [3:0]  lsu_data_shift,
    output     [4:0]  lsu_src2_reg,
    output            lsu_src2_depd,
    // what the LSU's byte enables have to keep
    output     [7:0]  elem_mask
);
    // Every byte lane carries a byte of this element, so rotating the
    // doubleword by any amount still lands real data under the element's
    // byte enables.  A narrower element is replicated; e64 already fills it.
    reg [63:0] repl;
    always @(*)
    begin
        case (sew)
        2'd0:    repl = {8{ele_data[7:0]}};
        2'd1:    repl = {4{ele_data[15:0]}};
        2'd2:    repl = {2{ele_data[31:0]}};
        default: repl = ele_data[63:0];
        endcase
    end

    // (ele * ebytes) mod 8 == (ele mod 8) * ebytes, because 8 is a multiple
    // of every element size.  The product never exceeds 7*8 = 56.
    wire [5:0] off = {3'b000, ele[2:0]} << sew;

    // The element's byte lanes after the shift, as an 8-bit rotate left.
    reg [7:0] lane;
    always @(*)
    begin
        case (sew)
        2'd0:    lane = 8'h01;
        2'd1:    lane = 8'h03;
        2'd2:    lane = 8'h0f;
        default: lane = 8'hff;
        endcase
    end

    assign lsu_data_vld    = ele_vld;
    assign lsu_wdata       = repl;
    assign lsu_data_shift  = {1'b0, off[2:0]};
    assign lsu_src2_reg    = src2_reg;
    assign lsu_src2_depd   = src2_depd;
    assign elem_mask       = (lane << off[2:0]) | (lane >> (8 - off[2:0]));

    // &CombEnd;
endmodule
