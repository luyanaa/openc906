p = "C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_top.v"
s = open(p).read()
a = "  .vlsu_beat_req               (vlsu_beat_req              ),"
assert s.count(a) == 1, s.count(a)
s = s.replace(a, a + "\n  .vlsu_owns_ex1               (vlsu_owns_ex1              ),")
open(p, "w").write(s)
print("top conn ok")

p = "C906_RTL_FACTORY/gen_rtl/cpu/rtl/aq_core.v"
s = open(p).read()
a = "wire                 rvv_seq_stall;"
assert s.count(a) == 1
s = s.replace(a, a + """
// The bridge owns the EX1 slot only when the RVV memory path is on and the slot holds a
// vector access.  Deriving this inside the AG from the function bits was wrong: every
// scalar float load and store (FUNC_FLW/FLD/FSW/FSD/FLH/FSH, and the C.* forms) has the
// same bit 10 set, so they were held to a vector beat request that never comes.
wire                 rvv_vlsu_owns_ex1;
assign rvv_vlsu_owns_ex1 = rvv_mem_via_lsu && rvv_lsu_ex1_vec;""")

a = "  .vlsu_vs_stall                (rvv_seq_stall               ),"
assert s.count(a) == 1, s.count(a)
s = s.replace(a, a + "\n  .vlsu_owns_ex1                (rvv_vlsu_owns_ex1           ),")
open(p, "w").write(s)
print("core ok")
