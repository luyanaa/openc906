import io
p = "/grid/openc906/smart_run/logical/tb/tb.v"
s = io.open(p).read()
anchor = "// The AG's request buffer while a vector walk runs.  +RVV_DBG24\n"
assert s.count(anchor) == 1
probe = (
"// TEMPORARY: the DC's store stage, cycle by cycle.  +RVV_DBG30\n"
"always @(posedge clk)\n"
"  if ($test$plusargs(\"RVV_DBG30\") && $time >= 12490000 && $time <= 12640000)\n"
"    $display(\"%0t X st=%0h rpl=%b wdv=%b wdvf=%b wk=%b sr=%b swr=%b s2d=%b vs2d=%b fwd=%b | stbr=%b stbg=%b srq=%b hit=%b miss=%b lfbh=%b | pa=%0h\",\n"
"      $time, `VDC.dc_cur_state, `VDC.dc_reply, `VDC.dc_wdata_vld,\n"
"      `VDC.dc_wdata_vld_final, `VDC.vlsu_create_wdata_en, `VDC.dc_st_reply,\n"
"      `VDC.dc_st_wdata_ready, `VDC.dc_src2_depd, `VDC.vlsu_lsu_src2_depd,\n"
"      `VDC.dc_st_fwd_vld,\n"
"      `VDC.dc_stb_req, `VDC.dc_stb_req_gate, `VDC.stb_dc_ready,\n"
"      `VDC.dc_cache_hit, `VDC.dc_cache_miss, `VDC.lfb_dc_hit_addr,\n"
"      `VDC.dc_pa[15:0]);\n\n")
s = s.replace(anchor, probe + anchor)
io.open(p, "w").write(s)
print("temp probe added")
