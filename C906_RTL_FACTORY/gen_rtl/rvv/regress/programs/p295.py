import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
OLD = "      `VCTRL.ctrl_pipedown_eu_sel[7] && dbg53_cnt < 16'd2000)"
assert s.count(OLD) == 1, "anchor %d" % s.count(OLD)
s = s.replace(OLD, "      dbg53_cnt < 16'd2000)", 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
