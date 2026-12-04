p='/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v'
s=open(p).read()
old='''                               && (vec_acc_vld ? vec_last_acked
                                               : (ag_pipe_last_inst && vec_pop_ok)); // LOCAL EXPERIMENT'''
assert s.count(old)==1
new='''                               && (vec_acc_vld ? (vec_last_acked || vsplit_done)
                                               : (ag_pipe_last_inst && vec_pop_ok)); // LOCAL EXPERIMENT'''
s=s.replace(old,new,1)
old2='''// A vector entry is popped by one fact and one only: the walk's last element was
// acknowledged (vec_last_acked).'''
assert s.count(old2)==1
new2='''// A vector entry is popped by one fact and one only: the walk's last element was
// acknowledged.  Two views of that fact, because one of them is a pulse and the
// other a level: vec_last_acked latches `vlsu_vs_ack && vsplit_last`, which is
// true only while the ack itself is high, and vsplit_done is the walker's own
// "there is nothing left", held until the next start.  Measured with the pulse
// alone: the simplest R2b program (one load, one add, one store) finished its
// store walk, the entry never popped, lsu_idu_full stayed up, the pipeline
// froze and the scalar loads that follow the store never ran -- dst 2000 was
// right and the signature word was never written.'''
s=s.replace(old2,new2,1)
open(p,'w').write(s)
print("OK")
