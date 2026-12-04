p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = open(p).read()
old = "`VAG.ag_ptw_func[6:0]"
new = "`VAG.ag_dc_func[6:0]"
assert s.count(old) == 2, s.count(old)
s = s.replace(old, new)
open(p, "w").write(s)
print("patched remote tb.v")
