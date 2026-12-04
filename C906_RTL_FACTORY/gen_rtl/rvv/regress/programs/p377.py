p='/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_lfb.v'
s=open(p).read()
old='assign lfb_dc_data_vld             = rvalid & ldbus[`LSU_LD_WB_EN];\n'
assert s.count(old)==1
new='''// LOCAL EXPERIMENT.  The refill that just returned belongs to the entry the bus
// response named (ld_sel = rid_final), and the data handed to the DC is that
// entry's half of the line -- selected, as it always was, by the *entry's* own
// saved address bit 3 (lfb_dc_data below).  That is sound only while the DC has
// exactly one entry's worth of access in its stage.  A vector walk breaks that:
// the DC re-created the access of one beat while its earlier entry was still in
// the LFB, so a refill for 0x1008 returned while the stage held 0x1010, and the
// stale half was delivered as that access's data.  Measured: v9 got 0x33,0x44
// (offset 8 of the line) for a beat that asked for 0x1010, and 0x55,0x66 for
// 0x1018 -- each beat one doubleword behind.
//
// The half is a function of the address, so an entry whose half is not the half
// the DC's current access needs cannot be that access's reply.
wire lfb_ld_half_match = !ldbus[`LSU_LD_VLS] ||
                         (ldbus[`LSU_LD_ADDR_3] == dc_xx_pa[3]);
assign lfb_dc_data_vld             = rvalid & ldbus[`LSU_LD_WB_EN] & lfb_ld_half_match;
'''
s=s.replace(old,new,1)
open(p,'w').write(s)
print("OK")
