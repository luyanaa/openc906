import re, sys
p = "smart_run/logical/tb/tb.v"
s = open(p).read()
old = 'if ($test$plusargs("RVV_DBG13") && $time >= 12150 && $time <= 17000 &&'
assert s.count(old) == 1, s.count(old)
new = 'if ($test$plusargs("RVV_DBG13") && $time >= 12000 && $time <= 24000 &&'
s = s.replace(old, new)
open(p, "w").write(s)
print("patched window 12000..24000")
