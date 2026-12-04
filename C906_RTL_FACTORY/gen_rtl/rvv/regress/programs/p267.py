import io

# 1) AG: explicit ownership input instead of FVLS|FFLS
p = "C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = open(p).read()
a = "input           vlsu_beat_req;"
assert s.count(a) == 1
s = s.replace(a, a + """

// The RVV bridge owns the EX1 slot for a vector memory instruction.  This is an
// explicit signal from the core (rvv_mem_via_lsu && the slot holds a vector
// access) rather than a re-derivation from the function bits: FUNC_FFLS shares
// bit 10 with every scalar float load and store (FUNC_FLW/FLD/FSW/FSD/FLH/FSH and
// the C.* forms are all 12'b0111_0000_xxxx, so bit 10 is 1 for all of them), and
// using it here put scalar FLD/FSD into the vector beat ownership domain, where
// ag_dc_inst_vld_dp requires vlsu_beat_req and the access could never be issued.
// It was not conditioned on the switch either, so "the switch is off" did not
// protect the scalar float path.
input           vlsu_owns_ex1;""")
a2 = """wire idu_vls_present =
    ag_dp_sel && (ag_func[11] | ag_func[10]);

wire vector_beat_only =
    vec_acc_vld || vlsu_vs_start || idu_vls_present;"""
assert s.count(a2) == 1, s.count(a2)
b2 = """// Only a vector memory instruction that the bridge actually owns may hold the
// slot to a beat: rvv_mem_via_lsu && EX1 holds a vector access, from the core.
wire vector_beat_only =
    vec_acc_vld || vlsu_vs_start || vlsu_owns_ex1;"""
s = s.replace(a2, b2)
open(p, "w").write(s)
print("ag ok")

# 2) LSU top: carry it through
p = "C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_top.v"
s = open(p).read()
a = "  vlsu_vs_stall,"
if s.count(a) != 1:
    a = None
print("top marker:", a)
open(p, "w").write(s)
