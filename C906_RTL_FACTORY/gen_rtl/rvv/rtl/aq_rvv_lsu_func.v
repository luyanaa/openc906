//======================================================================
// aq_rvv_lsu_func.v -- the LSU's own word for "this is a vector access"
//
// Handing a vector load/store to the LSU is not enough: everything the LSU
// does differently for one is gated on two bits of the EX1 `func` payload,
// which aq_lsu_dc reads as
//
//   parameter FFLS = 10;  parameter FVLS = 11;          (aq_lsu_dc.v:1436)
//   dc_vls <= ag_ptw_func[FVLS];                        (:1457)
//   dc_vfls = dc_vls | dc_fls;                          (:1475)
//
// and dc_vfls is what selects the element byte enables, the store-data port,
// the absence of a GPR writeback (dc_data_vld excludes dc_vfls, :2220) and the
// lsu_vlsu_* outputs.  A vector instruction whose func does not carry FVLS is
// serviced as one wide scalar access.
//
// The 0.7.1 encoder for those funcs is still in the tree, per width, per access
// pattern, per direction (aq_idu_cfig.h:534-575):
//
//   20-bit func = {5'b0, mop[2:0], FVLS=1, FFLS=0, 6'b0,
//                  width[1:0], signed, store}
//   width = 00 B, 01 H, 10 W, 11 E
//   mop   = 000 unit, 001 strided, 010 indexed, 100 fault-only-first
//
// so this block maps RVV 1.0 onto it instead of inventing a second convention.
// `eew` goes to `width` unchanged.
//
// M2 (the mixed-EEW step): the width is the DATA element width of the
// access.  Unit-strided, strided and whole forms size their memory elements
// from the encoded width (000/101/110/111 -> 8/16/32/64), so their eew is
// the instruction's own width; indexed forms (M3) encode the INDEX width
// there and keep the data at vtype's SEW/LMUL, so their eew is SEW.  The
// decoder accepts EEW != SEW for the unit/strided forms
// (tb_aq_rvv_decd.v:592-625).  With the func width at this data width the
// DC's legacy element-size tables (aq_lsu_dc.v:2244, :2302) see
// element_size == sew on every vector access and pass the packed bytes
// through untouched -- they exist for the 0.7.1 VPU's SEW-slotted layout,
// which this path does not implement.  The sequencer's own walk sizes the
// memory footprint at the same data width (aq_core.v:rvv_lsu_seq_sew_in),
// so an EEW < SEW unit access reads vl EEW-sized elements, not vl SEW-sized
// ones.
//
// The access-pattern codes are NOT the RVV encoding of the same name, and that
// is the one place this mapping can go wrong silently.  RVV 1.0 lays out the
// `mop` field as 00 unit-stride, 10 strided, 01 indexed-unordered and
// 11 indexed-ordered -- the two middle codes are the other way round from the
// LSU's -- and RVV puts whole-register and mask forms in `lumop` with mop still
// unit-stride.  The in-tree oracle states the same split
// (rvv/isa/gen_rvv_mem_sem.py:23-28: UNIT mop=00, STRIDED mop=10,
// INDEXED mop=01,11, WHOLE lumop=01000, MASKMEM lumop=01011), so the mapping is
// read off that table rather than off the name of the LSU code.
//
// `signed` is held at 0: RVV loads place the element as it is in memory, so
// there is nothing for the LSU to extend.  The 0.7.1 signed forms exist because
// that VLSU produced extended data for the VPU.
//======================================================================
module aq_rvv_lsu_func(
    input      [1:0]  eew,          // the instruction's EEW: 00=8 01=16 10=32 11=64
    input      [1:0]  mop,          // RVV mop: 00 unit, 10 strided, 01/11 indexed
    input      [4:0]  lumop,        // only meaningful for mop = 00
    input             store,
    input             ff,           // fault-only-first (unit-stride loads only)
    output     [19:0] func
);
    localparam [4:0] LUMOP_WHOLE = 5'b01000;
    localparam [4:0] LUMOP_MASK  = 5'b01011;

    // Whole-register and mask forms address one register at one address; they
    // are not a separate LSU access pattern, so they take the unit-stride code.
    wire unit_form = (mop == 2'b00) &&
                     (lumop != LUMOP_WHOLE) && (lumop != LUMOP_MASK);
    wire whole_form = (mop == 2'b00) &&
                      ((lumop == LUMOP_WHOLE) || (lumop == LUMOP_MASK));

    reg [2:0] mop_code;
    always @(*)
    begin
        if (whole_form)
            mop_code = 3'b000;              // one register, one address
        else if (ff && !store)
            mop_code = 3'b100;              // fault-only-first
        else if (unit_form)
            mop_code = 3'b000;              // unit-stride
        else if (mop == 2'b10)
            mop_code = 3'b001;              // strided
        else
            mop_code = 3'b010;              // 01 indexed-unordered, 11 ordered
    end

    assign func[19:15] = 5'b0;
    assign func[14:12] = mop_code;
    assign func[11]    = 1'b1;              // FVLS
    assign func[10]    = 1'b0;              // FFLS
    assign func[9:4]   = 6'b0;
    assign func[3:2]   = eew;               // width: B H W E, the instruction's EEW
    assign func[1]     = 1'b0;              // signed: RVV needs no extension
    assign func[0]     = store;
endmodule
