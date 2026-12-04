p='/grid/openc906/C906_RTL_FACTORY/gen_rtl/rvv/rtl/aq_rvv_lsu_seq.v'
s=open(p).read()
old='''                if (lsu_data_vld && !lsu_data_vld_q) begin
                    beat_data_r <= lsu_data;
                    beat_idx_r  <= deliv_cnt;'''
assert s.count(old)==1
new='''                // A delivery is only this walk's when the access it comes from is
                // the one this beat created.  Order ("the Nth delivery is the Nth
                // beat") was measured wrong: the second load's walk saw two
                // replays of the *previous* access's last beat before its own
                // reply, and counting them gave v9 the stale doubleword twice.
                // trial_ok is the same question asked of the DC's own tag.
                if (lsu_data_vld && !lsu_data_vld_q && trial_ok) begin
                    beat_data_r <= lsu_data;
                    beat_idx_r  <= deliv_cnt;'''
s=s.replace(old,new,1)
old2='''    wire        beat_hit = beat_ok_r && (beat_idx_r == beat_no);'''
assert s.count(old2)==1
s=s.replace(old2,'''    wire        beat_hit = beat_ok_r && (beat_idx_r == beat_no);
    // The stage's tag is the tag this walk wrote into the access when it created
    // it, so it names the beat the reply belongs to.
    wire        trial_ok = !stage_busy || (stage_tag == beat_no);''',1)
open(p,'w').write(s)
print("OK")
