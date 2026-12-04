import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
OLD = "      dbg48_cnt > 16'd1200 && dbg48_cnt < 16'd1600)"
assert s.count(OLD) == 1, "anchor %d" % s.count(OLD)
s = s.replace(OLD, "      dbg48_cnt < 16'd400)", 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
