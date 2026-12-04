p = "C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_lfb_entry.v"
lines = open(p).read().split("\n")
# find the index of the addr assign
i = next(k for k, l in enumerate(lines) if l.startswith("assign dc_hit_lfb_addr_x"))
# the comment block immediately above it (may be a duplicated pair) is replaced wholesale
start = i
while start > 0 and lines[start-1].startswith("//"):
    start -= 1
new = ["// Stays on the 64-byte block.  The doubleword an access needs is resolved by the",
       "// lanes and the preg side, and tightening this compare was measured to hang the",
       "// scalar loads that follow the vector stores.  The vector fill stall below is",
       "// where the doubleword has to be part of the match.",
       "assign dc_hit_lfb_addr_x  = (dc_xx_pa[21:6] == lfb_pa[21:6]) & lfb_entry_vld;"]
lines[start:i+1] = new
# and the comment block above the vreg assign
j = next(k for k, l in enumerate(lines) if l.startswith("assign dc_hit_lfb_vreg_x"))
s2 = j
while s2 > 0 and lines[s2-1].startswith("//"):
    s2 -= 1
new2 = ["// A vector load may only treat an entry as its own when the entry holds the same",
       "// doubleword, not merely the same 64-byte block.  The data a hit delivers is one",
       "// doubleword selected by the ENTRY's own saved address, so a beat that accepted a",
       "// neighbour's entry both stalled on it and was handed that neighbour's half: the",
       "// second beat of the R2b load (0x1008) took 0x1000's doubleword for this reason."]
lines[s2:j] = new2
open(p, "w").write("\n".join(lines))
print("p262 ok")
