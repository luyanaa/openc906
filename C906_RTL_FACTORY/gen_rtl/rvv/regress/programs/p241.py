import io
TB = "/grid/openc906/smart_run/logical/tb/tb.v"
t = io.open(TB, encoding="utf-8").read()
anchor = "// The AG's request buffer while a vector walk runs.  +RVV_DBG24\n"
assert t.count(anchor) == 1
probe = (
"// TEMPORARY: the RF read itself.  +RVV_DBG35\n"
"always @(posedge clk)\n"
"  if ($test$plusargs(\"RVV_DBG35\") && $time >= 17500 && $time <= 17750)\n"
"    $display(\"%0t F rwst=%0h reqv=%b rden=%b reg=%0h beat=%b dw=%h | row=%0h en4=%b | ext=%h | bele=%0h off_r=%0h\",\n"
"      $time, `VSEQ.u_rw.state, `VSEQ.u_rw.req_vld, `VSEQ.u_rw.rd_en,\n"
"      `VSEQ.u_rw.rd_reg, `VSEQ.u_rw.rd_bank, `VSEQ.u_rw.rd_dw,\n"
"      `VCORE.rvv_seq_rd_row, `VCORE.rvv_ext_rd_en,\n"
"      `VCORE.rvv_unit_ext_rd_data[127:0],\n"
"      `VSEQ.beat_ele, `VSEQ.u_rw.off_r);\n\n")
t = t.replace(anchor, probe + anchor)
io.open(TB, "w", encoding="utf-8").write(t)
print("DBG35 added")
