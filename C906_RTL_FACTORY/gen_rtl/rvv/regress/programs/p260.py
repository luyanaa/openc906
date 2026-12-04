p = "C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_lfb_entry.v"
s = open(p).read()
a = """assign dc_hit_lfb_addr_x  = (dc_xx_pa[21:3] == lfb_pa[21:3]) & lfb_entry_vld;"""
assert s.count(a) == 1
b = """// A hit promises the DC one doubleword, and that promise is kept out of the refill
// word by the half select that uses the ENTRY's own saved address
// (ldbus[LSU_LD_ADDR_3]: the address of the request that created the entry).
// Comparing on the 64-byte block therefore promises a doubleword the entry cannot
// serve -- the second beat of a vector load (0x1008) hit the entry created for the
// first beat (0x1000) and was handed the low half again.  The extra bit is only
// required for a vector entry: a scalar access is served by its own doubleword's
// lanes out of the entry regardless, and tightening it there was measured to hang
// the scalar loads that follow the vector stores.
assign dc_hit_lfb_addr_x  = (dc_xx_pa[21:6] == lfb_pa[21:6]) & lfb_entry_vld
                            & (!lfb_vls | (dc_xx_pa[3] == lfb_pa[3]));"""
s = s.replace(a, b)
open(p, "w").write(s)
print("p260 ok")
