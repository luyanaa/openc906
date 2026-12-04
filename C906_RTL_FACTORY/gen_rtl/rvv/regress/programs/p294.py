import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p, encoding="utf-8").read()
OLD = ('    $display("%%0t V3 eu=%%b ex1inst=%%h lsuinst=%%h func=%%h | vecfull=%%b lsufull=%%b",\n'
       '      $time, `VCTRL.ctrl_pipedown_eu_sel, `VCORE.rvv_idu_ex1_inst,\n'
       '      `VCORE.idu_lsu_ex1_inst, `VCORE.idu_lsu_ex1_func,\n'
       '      `VCORE.vidu_idu_vec_full, `VCORE.lsu_idu_full);')
assert s.count(OLD) == 1, "anchor %d" % s.count(OLD)
NEW = ('    $display("%0t V3 eu=%b ex1inst=%h | vecfull=%b lsufull=%b",\n'
       '      $time, `VCTRL.ctrl_pipedown_eu_sel, `VCORE.rvv_idu_ex1_inst,\n'
       '      `VCORE.vidu_idu_vec_full, `VCORE.lsu_idu_full);')
s = s.replace(OLD, NEW, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("PATCH_OK")
