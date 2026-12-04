p = "C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_lfb_entry.v"
s = open(p).read()
a = """assign dc_hit_lfb_addr_x  = (dc_xx_pa[21:6] == lfb_pa[21:6]) & lfb_entry_vld;"""
assert s.count(a) == 1
b = """// A hit promises the DC a doubleword, and that promise is kept out of the refill
// word by lfb_cell_data's half select, which uses the ENTRY's own saved address
// (ldbus[LSU_LD_ADDR_3]) -- the address of the request that created the entry.
// Comparing on the 64-byte block therefore promises a doubleword the entry cannot
// serve: the second beat of a vector load (0x1008) hit the entry created for the
// first beat (0x1000) and was handed the low half again, i.e. 11 22 instead of
// 33 44.  A hit has to mean "this entry's doubleword", so the compare is at bit 3.
// Scalar accesses are unaffected: two accesses inside one doubleword still share
// bit 3, and two inside one 64-byte block but in different doublewords now simply
// take an entry each.
assign dc_hit_lfb_addr_x  = (dc_xx_pa[21:3] == lfb_pa[21:3]) & lfb_entry_vld;"""
s = s.replace(a, b)
open(p, "w").write(s)
print("p255 ok")
