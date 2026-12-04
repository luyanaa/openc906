p='/grid/openc906/C906_RTL_FACTORY/gen_rtl/cpu/rtl/aq_core.v'
s=open(p).read()
old='assign lsu_idu_full = lsu_idu_full_lsu | (rvv_mem_via_lsu & rvv_lsu_seq_busy);\n'
assert s.count(old)==1
s=s.replace(old,'''assign lsu_idu_full = lsu_idu_full_lsu
                      | (rvv_mem_via_lsu & (rvv_lsu_seq_busy | rvv_lsu_seq_pend));
''',1)
open(p,'w').write(s)
print("OK")
