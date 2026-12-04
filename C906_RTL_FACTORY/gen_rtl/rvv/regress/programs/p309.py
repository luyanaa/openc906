import io
p = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/rvv/rtl/aq_rvv_lsu_seq.v"
s = io.open(p, encoding="utf-8").read()
OLD = """                // this beat's access exists from the cycle the stage is ours
                if (stage_mine)
                    beat_created <= 1'b1;"""
assert s.count(OLD) == 1, "anchor %d" % s.count(OLD)
NEW = """                // this beat's access exists from the cycle the stage is ours --
                // and only while a walk is in flight: `stage_mine` is
                // `stage_tag == beat_no`, which is also true when the sequencer is
                // idle and the DC happens to hold an access with that tag.  Measured
                // (Step 2bn): with the second store about to start, `busy=0` and
                // `created=1` (stage tag 2 == beat_no 2), so its first beat could
                // never be requested -- `beat_req` is `busy && !beat_created`.
                if (stage_mine && busy)
                    beat_created <= 1'b1;"""
s = s.replace(OLD, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
