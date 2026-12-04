#!/usr/bin/env python3
# A vector access may only be presented when the sequencer asks for a beat.
# Measured (DBG31): with `vsplit_busy`, `vec_rb` and `vlsu_beat_req` all low the
# AG still presented the instruction in its pipe -- once in the cycle
# `vlsu_vs_start` arrives (address 0x1000/0x2000, scalar-looking because
# ag_pipe_vls = vsplit_busy) and once in the cycle after the last beat is
# acknowledged, where it created a *stray* access at the next instruction's
# address (pa=0x1010 tag=2, pa=0x2010 tag=2) that no beat of any walk owns.
# The second one clogs the DC stage: the next walk's beat 0 never matches.
import io, re
P = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = io.open(P, encoding="utf-8").read()

subs = [
    # definition, next to the other vector-side facts
    (r"^assign vsplit_no_inst = 1'b0;\n",
     "assign vsplit_no_inst = 1'b0;\n"
     "// \"the access in the pipe belongs to a vector walk\".  Four things can say it\n"
     "// and they cover different cycles of one access:\n"
     "//   vlsu_vs_start  the cycle the sequencer dispatches it (vsplit has not gone\n"
     "//                  busy yet -- one cycle later)\n"
     "//   vsplit_busy    the walk is in flight\n"
     "//   vec_last_acked the last element was acknowledged and the entry is still\n"
     "//                  there: this is the window in which the AG used to present\n"
     "//                  one beat too many\n"
     "//   vec_rb         the request-buffer entry came from a vector start\n"
     "wire vec_beat_owned = vsplit_busy | vec_rb | vec_last_acked | vlsu_vs_start;\n"),
    # the two presentation gates
    (r"^assign ag_dc_inst_vld            = ag_pipe_inst_vld\n"
     r"^                                   && !ag_self_stall\n"
     r"^                                   && !vsplit_no_inst\n"
     r"^                                   && !ag_dc_pipe_mask\n"
     r"^                                   && \(!\(vsplit_busy \|\| vec_rb\) \|\| vlsu_beat_req\);\n",
     "assign ag_dc_inst_vld            = ag_pipe_inst_vld\n"
     "                                   && !ag_self_stall\n"
     "                                   && !vsplit_no_inst\n"
     "                                   && !ag_dc_pipe_mask\n"
     "                                   && (!vec_beat_owned || vlsu_beat_req);\n"),
    (r"^assign ag_dc_inst_vld_dp         = ag_pipe_dp_sel\n"
     r"^                                   && !vsplit_no_inst\n"
     r"^                                   && \(!\(vsplit_busy \|\| vec_rb\) \|\| vlsu_beat_req\);\n",
     "assign ag_dc_inst_vld_dp         = ag_pipe_dp_sel\n"
     "                                   && !vsplit_no_inst\n"
     "                                   && (!vec_beat_owned || vlsu_beat_req);\n"),
]
for old, new in subs:
    n = len(re.findall(old, s, re.M))
    assert n == 1, "%d matches for %r" % (n, old[:70])
    s = re.sub(old, new, s, count=1, flags=re.M)
io.open(P, "w", encoding="utf-8").write(s)
print("ag presentation gated on the sequencer's request")
