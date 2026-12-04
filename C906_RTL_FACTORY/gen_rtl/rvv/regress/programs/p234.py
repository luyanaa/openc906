#!/usr/bin/env python3
# Narrow the gate to the create alone.  ag_dc_inst_vld also feeds vec_pop_ok and
# therefore the request-buffer pop, so gating it moved the pop and left the scalar
# side re-presenting the same store with no pop (measured after p233: creates at
# pipa=3000 every cycle for the rest of the run).  ag_ptw_vld_dp has exactly one
# consumer -- ag_dc_create_vld -- so gating that decides *when* an access is
# created and nothing else.
import io, re
P = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = io.open(P, encoding="utf-8").read()
old = (r"^assign ag_dc_inst_vld            = ag_pipe_inst_vld\n"
       r"^                                   && !ag_self_stall\n"
       r"^                                   && !vsplit_no_inst\n"
       r"^                                   && !ag_dc_pipe_mask\n"
       r"^                                   && \(!vec_beat_owned \|\| vlsu_beat_req\);\n")
new = ("assign ag_dc_inst_vld            = ag_pipe_inst_vld\n"
       "                                   && !ag_self_stall\n"
       "                                   && !vsplit_no_inst\n"
       "                                   && !ag_dc_pipe_mask\n"
       "                                   && (!(vsplit_busy || vec_rb) || vlsu_beat_req);\n")
assert len(re.findall(old, s, re.M)) == 1
s = re.sub(old, new, s, count=1, flags=re.M)
io.open(P, "w", encoding="utf-8").write(s)
print("gate narrowed to ag_dc_inst_vld_dp")
