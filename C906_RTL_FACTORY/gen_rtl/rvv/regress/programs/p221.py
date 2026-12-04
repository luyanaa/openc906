#!/usr/bin/env python3
# one create per beat: "the stage is mine" is a condition, so it has to be made
# sticky -- otherwise beat_req pulses again when the stage empties and the beat
# would be accessed twice.
import io, re
P = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/rvv/rtl/aq_rvv_lsu_seq.v"
s = io.open(P, encoding="utf-8").read()
subs = [
    (r"^    reg        data_seen;    // this beat's doubleword is out of the RF\n",
     "    reg        data_seen;    // this beat's doubleword is out of the RF\n"
     "    reg        beat_created; // this beat's access has been created (sticky)\n"),
    (r"^    assign beat_req   = busy && !stage_mine && \(!store_r \|\| data_seen\);\n",
     "    // One create per beat: stage_mine is a condition, not an event, so the\n"
     "    // create has to be latched or beat_req pulses again the cycle the stage\n"
     "    // empties and the same beat is accessed a second time.\n"
     "    assign beat_req   = busy && !beat_created && (!store_r || data_seen);\n"),
    (r"^                lsu_data_vld_q <= lsu_data_vld;\n"
     r"^                // a delivery is a pulse, one per access, in order\n",
     "                lsu_data_vld_q <= lsu_data_vld;\n"
     "                // this beat's access exists from the cycle the stage is ours\n"
     "                if (stage_mine)\n"
     "                    beat_created <= 1'b1;\n"
     "                // a delivery is a pulse, one per access, in order\n"),
    (r"^            pres_data <= 64'b0; data_seen <= 1'b0;\n",
     "            pres_data <= 64'b0; data_seen <= 1'b0; beat_created <= 1'b0;\n"),
    (r"^            data_seen <= 1'b0;\n        end\n",
     "            data_seen <= 1'b0; beat_created <= 1'b0;\n        end\n"),
    (r"^                        deliv_cnt  <= 8'b0;\n"
     r"^                        data_seen <= 1'b0;\n",
     "                        deliv_cnt  <= 8'b0;\n"
     "                        data_seen <= 1'b0;\n"
     "                        beat_created <= 1'b0;\n"),
    (r"^                    seq_ack   <= 1'b1;\n"
     r"^                    data_seen <= 1'b0;\n",
     "                    seq_ack   <= 1'b1;\n"
     "                    data_seen <= 1'b0;\n"
     "                    beat_created <= 1'b0;\n"),
]
for old, new in subs:
    n = len(re.findall(old, s, re.M))
    assert n == 1, "%d matches for %r" % (n, old[:70])
    s = re.sub(old, new, s, count=1, flags=re.M)
io.open(P, "w", encoding="utf-8").write(s)
print("patched seq", len(subs))
