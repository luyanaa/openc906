import io
P = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/rvv/rtl/aq_rvv_lsu_seq.v"
s = io.open(P).read()
old = "    assign st_vld     = store_r && data_seen && stage_mine;\n"
new = ("    // The data may be presented while the stage is still free: the DC takes it\n"
       "    // in the cycle it creates the access.  What must not happen is presenting\n"
       "    // while the stage holds *another* access -- that is how a beat's data used\n"
       "    // to be absorbed by the previous beat's store (measured, make-or-break for\n"
       "    // the store path: taking it only once the stage is already ours leaves the\n"
       "    // access stuck in the DC stage with its data never latched).\n"
       "    assign st_vld     = store_r && data_seen && (!stage_busy || stage_mine);\n")
assert s.count(old) == 1
io.open(P, "w").write(s.replace(old, new))
print("st_vld gated by identity")
