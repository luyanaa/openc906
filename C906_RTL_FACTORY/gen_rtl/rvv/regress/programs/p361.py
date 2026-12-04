p='/grid/openc906/C906_RTL_FACTORY/gen_rtl/cpu/rtl/aq_core.v'
s=open(p).read()

# 1. the LSU's own output gets its own net
old_decl='wire             lsu_idu_full;                    \n'
assert s.count(old_decl)==1
new_decl = old_decl + '''wire             lsu_idu_full_lsu;                // the LSU's own answer
// LOCAL EXPERIMENT: the vector sequencer is a second client of the same slot.
// It generates every beat of one access and cannot start a second one until the
// walk is done, but the IDU's accept (idu_lsu_ex1_sel, aq_idu_id_ctrl.v:650) is
// a one-cycle strobe qualified by lsu_idu_full -- and the LSU is empty at that
// moment because the walk has nothing to do with the slot.  Measured: the second
// consecutive vle32.v was selected for exactly one cycle while the first walk
// was still running, the sequencer's req (which includes !busy) was therefore
// false in that cycle, and no later cycle ever presented the access again.  Its
// v9 kept the value it had.  A vector access must not be accepted while the
// sequencer still owes beats, so the sequencer's busy stalls the slot the same
// way occupancy does.
assign lsu_idu_full = lsu_idu_full_lsu | (rvv_mem_via_lsu & rvv_lsu_seq_busy);
'''
s=s.replace(old_decl,new_decl,1)

# 2. the IDU keeps reading lsu_idu_full (gated), the LSU drives the raw net
old_lsu='  .lsu_idu_full                 (lsu_idu_full                ),\n'
assert s.count(old_lsu)==2
i=s.index(old_lsu)            # first occurrence: IDU instance (line ~1509)
s = s[:i] + old_lsu + s[i+len(old_lsu):]
j = s.index(old_lsu, i+len(old_lsu))
s = s[:j] + '  .lsu_idu_full                 (lsu_idu_full_lsu            ),\n' + s[j+len(old_lsu):]
open(p,'w').write(s)
print("OK")
