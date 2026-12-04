p='/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v'
s=open(p).read()
old='assign vlsu_vs_idle = !vsplit_busy && !ag_req_buffer_vld;\n'
assert s.count(old)==1
new='''assign vlsu_vs_idle = !vsplit_busy && !vec_last_acked;
'''
s=s.replace(old,new,1)
old2='''// Both halves are needed: an entry can outlive the walker and a walker can
// outlive the entry.'''
assert s.count(old2)==1
s=s.replace(old2,'''// It is *not* "and no request-buffer entry": the access that is waiting to
// start has one already (it is created at the cycle the IDU hands it over, so
// that its address is the instruction's own), and asking for it to be gone
// deadlocks against the pop gate that waits for the walk.  What has to be gone
// is the *previous* access's, and that is exactly vec_last_acked: it latches at
// the previous walk's last ack and clears when its entry is popped.''',1)
open(p,'w').write(s)
print("OK")
