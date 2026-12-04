import io
p = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/cpu/rtl/aq_core.v"
s = io.open(p, encoding="utf-8").read()

# 1. the LSU's own full output gets a name, the IDU keeps seeing `lsu_idu_full`
OLD = """  .lsu_idu_full                 (lsu_idu_full                ),"""
assert s.count(OLD) == 2, "ports %d" % s.count(OLD)
# first occurrence is the LSU instance (line ~1509), second the IDU (~1951)
i = s.index(OLD)
j = s.index(OLD, i + 1)
s = s[:i] + """  .lsu_idu_full                 (lsu_idu_full_raw            ),""" + s[i + len(OLD):j] + OLD + s[j + len(OLD):]

OLD2 = "wire             lsu_idu_full;"
assert s.count(OLD2) == 1, "decl %d" % s.count(OLD2)
NEW2 = """wire             lsu_idu_full;
// A vector access is presented to the LSU for exactly one cycle: the IDU's
// `idu_lsu_ex1_sel` is a pulse, and the LSU's own `full` says nothing about the
// vector sequencer, which keeps walking long after the slot presentation is
// gone.  Measured (Step 2be): the second `vle32.v` of the probe program was
// selected at 15105000 with `lsu_idu_full` = 0 while the first walk was still
// running, `rvv_lsu_seq_req` was false for that reason alone, and the access
// vanished -- no beat was ever requested for it and its register stayed zero.
// Holding the IDU off while the sequencer owns the access makes the
// presentation repeat until it is accepted.
wire             lsu_idu_full_raw;
assign lsu_idu_full = lsu_idu_full_raw | (rvv_mem_via_lsu && rvv_lsu_seq_busy);"""
s = s.replace(OLD2, NEW2, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
