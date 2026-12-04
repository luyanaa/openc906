import io
p = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/rvv/rtl/aq_rvv_lsu_seq.v"
s = io.open(p, encoding="utf-8").read()
OLD = """                // a delivery is a pulse, one per access, in order
                if (lsu_data_vld && !lsu_data_vld_q) begin"""
assert s.count(OLD) == 1, "anchor %d" % s.count(OLD)
NEW = """                // a delivery is a pulse, one per access, in order -- and only
                // while this walk is in flight.  Captured while idle it belongs to
                // the access that has already ended: `beat_ok_r`/`beat_idx_r` then
                // hold the *previous* walk's doubleword, and the next walk's beat 0
                // takes it as its own.  Measured (Step 2bo): v9 ended up holding
                // 11 22 33 44 -- v8's data -- and the second store wrote it out as
                // 12 23 34 45.
                if (lsu_data_vld && !lsu_data_vld_q && busy) begin"""
s = s.replace(OLD, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
