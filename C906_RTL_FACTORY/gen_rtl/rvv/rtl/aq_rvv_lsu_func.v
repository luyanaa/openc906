//======================================================================
// aq_rvv_lsu_func.v -- the LSU's own word for "this is a vector access"
//
// Handing a vector load/store to the LSU is not enough: everything the LSU
// does differently for one is gated on two bits of the EX1 `func` payload,
// which aq_lsu_dc reads as
//
//   parameter FFLS = 10;  parameter FVLS = 11;          (aq_lsu_dc.v:1436)
//   dc_vls <= ag_ptw_func[FVLS];                        (:1457)
//   dc_fls <= ag_ptw_func[FFLS];
//   dc_vfls = dc_vls | dc_fls;                          (:1475)
//
// and dc_vfls is what selects the element byte enables, the store-data port,
// the absence of a GPR writeback (dc_data_vld excludes dc_vfls, :2220) and the
// lsu_vlsu_* outputs.  A vector instruction whose func does not carry FVLS is
// therefore serviced as one wide scalar access -- which is exactly what
// RVV_R2 reported when rvv_mem_via_lsu was forced on with no mapping in place
// (out0=0 out1=0).
//
// The 0.7.1 encoder for those funcs is still in the tree, per width, per
// access pattern, per direction (aq_idu_cfig.h:534-575):
//
//   20-bit func = {3'b0, mop[2:0], 1'b1 (FVLS), 1'b0 (FFLS),
//                  width[1:0], signed, store, 6'b0}
//   width = 00 B, 01 H, 10 W, 11 E      mop = 000 unit, 001 strided,
//                                             010 indexed, 100 fault-only-first
//
// which is why this block maps RVV 1.0 onto it instead of inventing a second
// convention: `sew` goes to `width` unchanged, and the four access patterns
// have the same four codes.
//
// `signed` is held at 0.  RVV loads place the element as it is in memory into
// the destination element, so there is nothing for the LSU to extend; the 0.7.1
// signed forms exist because that VLSU produced extended data for the VPU.
// `whole` (whole-register and mask forms) has no 0.7.1 code, so it takes the
// unit-stride one: those encodings address a register, not a layout, and
// inventing a code the dc does not know would be worse than reusing the one
// that means "one address, elements in order".
//======================================================================
module aq_rvv_lsu_func(
    input      [1:0]  sew,          // vtype vsew: 00=8 01=16 10=32 11=64
    input      [1:0]  mop,          // 00 unit, 01 strided, 10 indexed, 11 whole/mask
    input             store,
    input             ff,           // fault-only-first
    output     [19:0] func
);
    // The four arithmetic access patterns in the LSU's numbering.  Fault-only-
    // first is a property of the load, not a fifth access pattern -- the RVV
    // encoding keeps mop = unit-stride and sets vm=0/ff instead -- so `ff`
    // decides that code before `mop` is looked at, and a store can never reach
    // 3'b100.
    reg [2:0] mop_code;
    always @(*)
    begin
        if (ff && !store)
            mop_code = 3'b100;          // fault-only-first
        else begin
            case (mop)
            2'b00:   mop_code = 3'b000; // unit-stride
            2'b01:   mop_code = 3'b001; // strided
            2'b10:   mop_code = 3'b010; // indexed
            default: mop_code = 3'b000; // whole-register / mask: one address
            endcase
        end
    end

    assign func[19:15] = 5'b0;
    assign func[14:12] = mop_code;
    assign func[11]    = 1'b1;          // FVLS
    assign func[10]    = 1'b0;          // FFLS
    assign func[9:4]   = 6'b0;
    assign func[3:2]   = sew;           // width: B H W E
    assign func[1]     = 1'b0;          // signed: RVV needs no extension
    assign func[0]     = store;
endmodule
