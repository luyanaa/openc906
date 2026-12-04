#!/usr/bin/env python3
# vec_acc_vld has to end when the vector access does, and the measurement says the
# walk's own end is not always visible (vsplit_done && !vsplit_busy &&
# !ag_req_buffer_vld): with the two-access program the entry can be gone while the
# walk is still winding down, and measured on the single-access R2b it can also
# stay set, which then blocks every scalar create (the program stopped with a
# correct 0x2000 and a missing signature).  A scalar instruction arriving in the
# IDU slot is proof that no vector access owns the pipe.
import io, re
AG = "/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v"
s = io.open(AG, encoding="utf-8").read()
old = (r"^    else if \(vec_acc_vld && \(rtu_yy_xx_flush \|\|\n"
       r"^                             \(vsplit_done && !vsplit_busy && !ag_req_buffer_vld\)\)\)\n"
       r"^        vec_acc_vld <= 1'b0;\n")
new = ("    // ... and it ends when the walk has finished and its entry is gone, or on\n"
       "    // flush, or as soon as a scalar instruction arrives in the IDU slot: that\n"
       "    // one is proof the pipe does not hold a vector access any more, and it does\n"
       "    // not depend on the walk's own end being visible in one cycle.\n"
       "    else if (rtu_yy_xx_flush\n"
       "             || (vsplit_done && !vsplit_busy && !ag_req_buffer_vld)\n"
       "             || (ag_inst_vld && !(ag_func[11] | ag_func[10])))\n"
       "        vec_acc_vld <= 1'b0;\n")
assert len(re.findall(old, s, re.M)) == 1
io.open(AG, "w", encoding="utf-8").write(re.sub(old, new, s, count=1, flags=re.M))
print("clear condition widened")
