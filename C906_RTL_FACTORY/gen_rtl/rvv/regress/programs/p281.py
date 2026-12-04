import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
OLD = "  if (dbg45_cnt != 16'hffff) dbg45_cnt <= dbg45_cnt + 16'd1;\n  if ($test$plusargs(\"RVV_DBG45\") && dbg45_cnt < 16'd400 &&\n      (|`VLFB.lfb_entry_vld))"
assert s.count(OLD) == 1, "anchor %d" % s.count(OLD)
NEW = ("  if ($time < 15500) dbg45_cnt <= 16'd0;\n"
       "  else if (dbg45_cnt != 16'hffff) dbg45_cnt <= dbg45_cnt + 16'd1;\n"
       "  if ($test$plusargs(\"RVV_DBG45\") && $time >= 15500 && dbg45_cnt < 16'd120 &&\n"
       "      (|`VLFB.lfb_entry_vld))")
s = s.replace(OLD, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
