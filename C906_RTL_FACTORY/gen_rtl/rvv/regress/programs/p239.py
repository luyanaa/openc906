import io
TB = "/grid/openc906/smart_run/logical/tb/tb.v"
t = io.open(TB, encoding="utf-8").read()
anchor = "// TEMPORARY: who presents what.  +RVV_DBG33\n"
assert t.count(anchor) == 1
probe = (
"// TEMPORARY: the store data path, cycle by cycle.  +RVV_DBG34\n"
"always @(posedge clk)\n"
"  if ($test$plusargs(\"RVV_DBG34\") && $time >= 17500 && $time <= 17900 &&\n"
"      (`VSEQ.busy || `VDC.dc_stage_vld))\n"
"    $display(\"%0t R stt=%0h bn=%0h ele=%0h bele=%0h breq=%b bcr=%b dsn=%b stv=%b stak=%b | sb=%b stag=%0h dtag=%0h cr=%b pa=%0h | pres=%h rwdw=%h stw=%h stb=%0h\",\n"
"      $time, `VSEQ.state, `VSEQ.beat_no, `VSEQ.ele, `VSEQ.beat_ele,\n"
"      `VSEQ.beat_req, `VSEQ.beat_created, `VSEQ.data_seen, `VSEQ.st_vld,\n"
"      `VSEQ.st_ack, `VDC.dc_stage_vld, `VSEQ.stage_tag, `VDC.dc_stage_tag,\n"
"      `VDC.ag_dc_create_vld, `VDC.dc_pa[15:0],\n"
"      `VSEQ.pres_data, `VSEQ.rw_beat_dw, `VSEQ.st_wdata, `VSEQ.st_bytes);\n\n")
t = t.replace(anchor, probe + anchor)
io.open(TB, "w", encoding="utf-8").write(t)
print("DBG34 added")
