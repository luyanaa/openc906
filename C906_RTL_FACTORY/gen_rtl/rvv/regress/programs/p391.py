#!/usr/bin/env python3
"""Step 2bw fix: the first scalar access after a vector access is not swallowed.

Measured (DBG75, switch on, the tree's own RVV_R2b):

    16775000 P5 sel=1 dp=1 gck=1 | psel=1 pdp=1 piv=1 addr=2000 |
              dcinst=0 create=0 | st=0 bjug=0 lsug=0 stbidle=0
    16785000 P5 sel=0 dp=0 gck=0 | psel=0 pdp=0 piv=0 addr=0000 ... (AG empty)

The IDU issues `lw t3, 0(a1)` with ag_pipe_dp_sel=1 and the cache is never asked
to create the access, because vector_beat_only is still 1: it includes the sticky
vec_acc_vld, which is cleared by the `ag_inst_vld && !(ag_func[11]|ag_func[10])`
arm of its `else if` -- i.e. one cycle *after* the cycle in which that same
scalar instruction is presented.  ag_dc_inst_vld (the validity) uses a different
gate and stays 1, so the load looks valid for one cycle, is never executed, and
still completes; the branch behind it then waits for t3 forever.

The gate only has to hold a *replay* cycle to a beat (ag_inst_vld = 0, the walk's
buffer entry re-running) or a vector instruction's own presentation.  A scalar
instruction in the slot is proof the pipe no longer holds a vector access, so the
sticky flag must not gate it -- but only when the walk's buffer entry is gone, so
that a replayed beat can never be created as if it were the scalar's access.
"""
AG = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"

OLD = "wire vector_beat_only = vec_acc_vld || vlsu_vs_start || vlsu_owns_ex1;"
NEW = """// vec_acc_vld clears one cycle late: its clear arm needs `ag_inst_vld &&
// !(ag_func[11]|ag_func[10])`, which is true in the same cycle the scalar
// instruction is presented.  With the stale flag still set the presentation is
// gated by `(!vector_beat_only || vlsu_beat_req)` in ag_dc_inst_vld_dp
// (:1925-1930), while ag_dc_inst_vld (:1886) uses another gate and stays up, so
// the access is valid for one cycle, is never created, and completes anyway.
// Measured (Step 2bw): pad=0x2000, ag_pipe_dp_sel=1, vec_acc_vld=1,
// vlsu_beat_req=0, ag_dc_create_vld=0 -- the first scalar load after a vector
// store retired with the cache never asked to run it.
//
// A scalar instruction in the slot is proof the pipe holds no vector access, so
// the sticky flag must not gate it.  The buffer-entry test keeps a replayed beat
// out of this: with the walk's entry still valid the address comes from the
// buffer (:1074), and presenting it as the scalar's access would mix two
// accesses' address and function bits.
wire vec_acc_scalar_now = ag_inst_vld && !vlsu_owns_ex1 && !ag_req_buffer_vld;
wire vector_beat_only   = vec_acc_vld && !vec_acc_scalar_now
                          || vlsu_vs_start || vlsu_owns_ex1;"""

src = open(AG).read()
assert src.count(OLD) == 1, "anchor must be unique"
assert "vec_acc_scalar_now" not in src
open(AG, "w").write(src.replace(OLD, NEW, 1))
print("patched aq_lsu_ag.v")
