p='/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v'
s=open(p).read()
old='''    else if (vlsu_vs_start)
        vec_acc_vld <= 1'b1;'''
assert s.count(old)==1
new='''    else if (vlsu_vs_start)
        vec_acc_vld <= 1'b1;
    // ... and it starts at the cycle the IDU hands the access over, which is a
    // cycle (or more) before the sequencer can start the walk: a store has to
    // read the VRF first, and the sequencer only fires when the pipe is free.
    // Its request-buffer entry is created at that presentation cycle and must
    // live until the walk's last beat is acknowledged, so the pop gate below
    // needs the same window.
    else if (ag_inst_vld && vlsu_owns_ex1)
        vec_acc_vld <= 1'b1;'''
s=s.replace(old,new,1)

old='''assign ag_req_buffer_pop_vld = ag_req_buffer_vld
                               && !ag_stall
                               && (dt_fsm_idle || dt_cmplt_ready) 
                               && ag_pipe_last_inst
                               && vec_pop_ok;'''
assert s.count(old)==1
new='''assign ag_req_buffer_pop_vld = ag_req_buffer_vld
                               && !ag_stall
                               && (dt_fsm_idle || dt_cmplt_ready) 
                               && (vec_acc_vld ? vec_last_acked
                                               : (ag_pipe_last_inst && vec_pop_ok)); // LOCAL EXPERIMENT
// A vector entry is popped by one fact and one only: the walk's last element was
// acknowledged (vec_last_acked).  Every other route to ag_pipe_last_inst is a
// guess about timing -- vsplit_last is combinational off the walker's element
// counter, ag_pipe_vls falls a cycle before the beat's create pulse, and for a
// store the sequencer reads the VRF before it asks for the beat, so there are
// whole cycles in which the entry exists and nothing is presenting it.  Popped
// in one of those, the walk had no entry left: measured, the vse32.v's beats
// were addressed from the dead IDU slot (addr 0, func 60420) and the store's
// access sat in the DC stage waiting for data that never came.  The scalar path
// does not have vec_acc_vld set, so it keeps the old condition unchanged.'''
s=s.replace(old,new,1)
open(p,'w').write(s)
print("OK")
