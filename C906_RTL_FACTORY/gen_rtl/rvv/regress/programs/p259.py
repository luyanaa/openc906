p = "C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_lfb_entry.v"
s = open(p).read()
a = "assign dc_hit_lfb_addr_x  = (dc_xx_pa[21:6] == lfb_pa[21:6]) & lfb_entry_vld;"
assert s.count(a) == 1
b = """// A hit promises the DC one doubleword, and the promise is kept out of the refill
// word by the half select that uses the ENTRY's own saved address
// (ldbus[LSU_LD_ADDR_3] -- the address of the request that created the entry).
// Comparing on the 64-byte block therefore promises a doubleword the entry cannot
// serve: the second beat of a vector load (0x1008) hit the entry created for the
// first beat (0x1000) and was handed the low half again.
assign dc_hit_lfb_addr_x  = (dc_xx_pa[21:3] == lfb_pa[21:3]) & lfb_entry_vld;"""
s = s.replace(a, b)

a2 = """assign dc_hit_lfb_vreg_x  = lfb_entry_vld & lfb_ld & lfb_vls & !lfb_pf
                            & (dc_xx_pa[`D_TAG_INDEX_WIDTH+6-1:6]
                               == lfb_pa[`D_TAG_INDEX_WIDTH+6-1:6]);"""
assert s.count(a2) == 1
b2 = """// Same argument for the vector fill stall: a beat may only treat "my fill is in
// flight" as its own when the entry holds its own doubleword, otherwise an
// unrelated access in the same 64-byte block inherits both the entry and the
// response that completes it.
assign dc_hit_lfb_vreg_x  = lfb_entry_vld & lfb_ld & lfb_vls & !lfb_pf
                            & (dc_xx_pa[`D_TAG_INDEX_WIDTH+6-1:3]
                               == lfb_pa[`D_TAG_INDEX_WIDTH+6-1:3]);"""
s = s.replace(a2, b2)
open(p, "w").write(s)
print("p259 ok")
