import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p).read()
for old, new, n in [
    ("ds=%b dsn=%b", "bcr=%b dsn=%b", 2),
    ("`VSEQ.disp_seen", "`VSEQ.beat_created", 2),
]:
    assert s.count(old) == n, (old, s.count(old))
    s = s.replace(old, new)
io.open(p, "w").write(s)
print("patched tb.v probes")
