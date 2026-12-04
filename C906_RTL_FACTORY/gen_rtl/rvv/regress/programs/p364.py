import re
ROOT='/grid/openc906/C906_RTL_FACTORY/gen_rtl/'

# ---------------- AG: publish "the vector side is idle" ----------------
p=ROOT+'lsu/rtl/aq_lsu_ag.v'
s=open(p).read()
assert s.count('  vlsu_vstart,\n  iu_lsu_ex1_cur_pc,\n')==1
s=s.replace('  vlsu_vstart,\n  iu_lsu_ex1_cur_pc,\n',
            '  vlsu_vstart,\n  vlsu_vs_idle,\n  iu_lsu_ex1_cur_pc,\n',1)
assert s.count('input   [6 :0]  vlsu_vstart;                   \n')==1
s=s.replace('input   [6 :0]  vlsu_vstart;                   \n',
            'input   [6 :0]  vlsu_vstart;                   \noutput          vlsu_vs_idle;                  \n',1)
assert s.count('wire    [6 :0]  vlsu_vstart;                   \n')==1
s=s.replace('wire    [6 :0]  vlsu_vstart;                   \n',
            'wire    [6 :0]  vlsu_vstart;                   \nwire            vlsu_vs_idle;                  \n',1)
old='assign vsplit_on      = vsplit_busy;\n'
assert s.count(old)==1
s=s.replace(old, old + '''// Nothing of a vector access is left in this pipe: the element sequencer is
// idle AND the request-buffer entry its beats are addressed from is gone.  The
// core's sequencer may only start a new walk on this, because vsplit ignores a
// start pulse in the cycle its own busy is still high -- one cycle after the
// last ack -- and that pulse is gone by then.  Measured: the second vle32.v's
// start landed in exactly that cycle, its walk was never initialised,
// vsplit_last stayed 0, and the walker had nothing to run the beats out of.
// Both halves are needed: an entry can outlive the walker and a walker can
// outlive the entry.
assign vlsu_vs_idle = !vsplit_busy && !ag_req_buffer_vld;
''',1)
open(p,'w').write(s)
print('AG OK')

# ---------------- LSU top: plumb it out ----------------
p=ROOT+'lsu/rtl/aq_lsu_top.v'
s=open(p).read()
assert s.count('  vlsu_vs_stall,\n  vlsu_owns_ex1,\n')==1
s=s.replace('  vlsu_vs_stall,\n  vlsu_owns_ex1,\n',
            '  vlsu_vs_stall,\n  vlsu_vs_idle,\n  vlsu_owns_ex1,\n',1)
assert s.count('input            vlsu_vs_stall;\n')==1
s=s.replace('input            vlsu_vs_stall;\n',
            'input            vlsu_vs_stall;\noutput           vlsu_vs_idle;                 \n',1)
assert s.count('wire             vlsu_vs_stall;\n')==1
s=s.replace('wire             vlsu_vs_stall;\n',
            'wire             vlsu_vs_stall;\nwire             vlsu_vs_idle;                 \n',1)
assert s.count('  .vlsu_vs_stall               (vlsu_vs_stall              ),\n')==1
s=s.replace('  .vlsu_vs_stall               (vlsu_vs_stall              ),\n',
            '  .vlsu_vs_stall               (vlsu_vs_stall              ),\n  .vlsu_vs_idle                (vlsu_vs_idle               ),\n',1)
open(p,'w').write(s)
print('TOP OK')
