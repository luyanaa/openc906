import io, re
P = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = io.open(P, encoding="utf-8").read()
old = (r"^                                   && \(!vec_acc_vld \|\| vlsu_beat_req\);\n")
new = ("                                   // ... and not in the cycle the sequencer\n"
       "                                   // dispatches the access either: vec_acc_vld rises\n"
       "                                   // at that edge, so the dispatch cycle itself is\n"
       "                                   // still outside it (measured: that is where the\n"
       "                                   // stray access at 0x2010 came from)\n"
       "                                   && (!(vec_acc_vld || vlsu_vs_start) || vlsu_beat_req);\n")
assert len(re.findall(old, s, re.M)) == 1
io.open(P, "w", encoding="utf-8").write(re.sub(old, new, s, count=1, flags=re.M))
print("dispatch cycle closed")
