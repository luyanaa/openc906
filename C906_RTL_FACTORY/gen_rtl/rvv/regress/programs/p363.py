p='/grid/openc906/smart_run/logical/tb/tb.v'
s=open(p).read()
probe = r'''
// Why a vector load's beat never replies: every term of dc_ld_reply for the
// access in the DC stage, per cycle, in the window where the second beat of the
// second vle32.v sits and never returns.  +RVV_DBG61
always @(posedge clk) begin
  if ($test$plusargs("RVV_DBG61") && $time >= 17300000 && $time <= 20000000 &&
      `VDC.dc_stage_vld)
    $display("%0t R1 pa=%h vls=%b vfls=%b cachehit=%b miss=%b reply=%b | lfb full=%b hitidx=%b uncvreg=%b datavld=%b | stb hit=%b notrdy=%b part=%b | vb=%b expt=%b",
      $time, `VDC.dc_pa[15:0], `VDC.dc_vls, `VDC.dc_vfls, `VDC.dc_cache_hit,
      `VDC.dc_cache_miss, `VDC.dc_ld_reply,
      `VDC.lfb_dc_full, `VDC.lfb_dc_hit_idx, `VDC.lfb_dc_uncmplt_vreg,
      `VDC.lfb_dc_data_vld, `VDC.stb_dc_hit_idx, `VDC.stb_dc_hit_not_ready,
      `VDC.stb_dc_multi_or_part_hit, `VDC.vb_dc_hit_idx, `VDC.dc_expt_vld);
end

'''
anchor='\n// Opt-in with +RVV_DBG.\n'
assert s.count(anchor)==1
s=s.replace(anchor, probe+anchor, 1)
open(p,'w').write(s)
print("OK")
