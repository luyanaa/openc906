import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p).read()
anchor = "// The AG's request buffer while a vector walk runs.  +RVV_DBG24\n"
assert s.count(anchor) == 1
probe = (
"// TEMPORARY: who creates what, between the two vector accesses.  +RVV_DBG31\n"
"always @(posedge clk)\n"
"  if ($test$plusargs(\"RVV_DBG31\") && `VAG.ag_dc_inst_vld_dp)\n"
"    $display(\"%0t B cr=%b dpv=%b pinst=%b rbv=%b pop=%b vls=%b brq=%b vbusy=%b vrb=%b vsst=%b vsk=%b first_ele=%0h | pipa=%0h pa=%0h stag=%0h sv=%b | stt=%0h bn=%0h breq=%b\",\n"
"      $time, `VDC.ag_dc_create_vld, `VDC.ag_ptw_vld_dp, `VAG.ag_pipe_inst_vld,\n"
"      `VAG.ag_req_buffer_vld, `VAG.ag_req_buffer_pop_vld, `VAG.ag_pipe_vls,\n"
"      `VAG.vlsu_beat_req, `VAG.vsplit_busy, `VAG.vec_rb, `VAG.vlsu_vs_start,\n"
"      `VAG.vlsu_vs_ack, `VAG.vsplit_first_ele,\n"
"      `VAG.ag_pipe_addr[15:0], `VDC.dc_pa[15:0], `VDC.dc_stage_tag,\n"
"      `VDC.dc_stage_vld, `VSEQ.state, `VSEQ.beat_no, `VSEQ.beat_req);\n\n")
s = s.replace(anchor, probe + anchor)
io.open(p, "w").write(s)
print("DBG31 added")
