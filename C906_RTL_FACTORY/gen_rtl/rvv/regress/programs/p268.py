# AG: add port + declaration + use explicit ownership
p = "C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = open(p).read()

a = "  vlsu_beat_req,"
assert s.count(a) == 1, ("portlist", s.count(a))
s = s.replace(a, a + "\n  vlsu_owns_ex1,")

a = "input           vlsu_beat_req;"
assert s.count(a) == 1, ("decl", s.count(a))
s = s.replace(a, a + """

// The RVV bridge owns the EX1 slot only for a vector memory instruction.  This is an
// explicit signal from the core (rvv_mem_via_lsu && the slot holds a vector access)
// instead of a re-derivation from the function bits: FUNC_FFLS shares bit 10 with
// every scalar float load and store (FUNC_FLW/FLD/FSW/FSD/FLH/FSH and the C.* forms
// are all 12'b0111_0000_xxxx, so bit 10 is 1 for all of them), which put scalar
// FLD/FSD/FLW/FSW into the vector beat ownership domain.  There ag_dc_inst_vld_dp
// requires vlsu_beat_req, so the access could never be issued -- and the gate was not
// conditioned on the switch, so "RVV memory off" did not protect the float path.
input           vlsu_owns_ex1;""")

a = """// The func bit says so: FVLS/FFLS are the vector load/store markers (:1136,
// ag_pipe_fls is bit 10 in the same field).  A vector access is presented only
// by the sequencer's request, i.e. from the replay entry.
wire idu_vls_present = ag_dp_sel && (ag_func[11] | ag_func[10]);
wire vector_beat_only = vec_acc_vld || vlsu_vs_start || idu_vls_present;"""
assert s.count(a) == 1, ("use", s.count(a))
b = """// A vector access is presented only by the sequencer's own request; the slot may be
// held to a beat only while the bridge owns it.  Both come from the core now
// (vlsu_owns_ex1 = rvv_mem_via_lsu && EX1 holds a vector access), so a scalar float
// load or store is never gated by the beat handshake.
wire vector_beat_only = vec_acc_vld || vlsu_vs_start || vlsu_owns_ex1;"""
s = s.replace(a, b)
open(p, "w").write(s)
print("ag ok")

# LSU top: port + declaration + AG instance connection
p = "C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_top.v"
s = open(p).read()
a = "  vlsu_vs_stall,"
assert s.count(a) == 1
s = s.replace(a, a + "\n  vlsu_owns_ex1,")

a = "input            vlsu_vs_stall;"
assert s.count(a) == 1
s = s.replace(a, a + "\ninput            vlsu_owns_ex1;              // the RVV bridge owns this EX1 slot")

a = "wire             vlsu_vs_stall;"
assert s.count(a) == 1
s = s.replace(a, a + "\nwire             vlsu_owns_ex1;")
open(p, "w").write(s)
print("top ok")
