p = "C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_lfb_entry.v"
s = open(p).read()
a = """assign dc_hit_lfb_addr_x  = (dc_xx_pa[21:6] == lfb_pa[21:6]) & lfb_entry_vld
                            & (!lfb_vls | (dc_xx_pa[3] == lfb_pa[3]));"""
assert s.count(a) == 1, s.count(a)
b = """assign dc_hit_lfb_addr_x  = (dc_xx_pa[21:6] == lfb_pa[21:6]) & lfb_entry_vld;"""
s = s.replace(a, b)
open(p, "w").write(s)
print("p261 ok")
