p='/grid/openc906/smart_run/logical/tb/tb.v'
s=open(p).read()
old='''      `VDC.dc_pa[15:0], `VDC.data, `VDC.data_align, `VDC.dc_da_data,
      `VDC.data_shift, `VDC.element_size, `VDC.dc_vlsu_data_shift,
      `VDC.dc_vlsu_stage_tag, `VDC.dc_vlsu_beat_tag);'''
assert s.count(old)==1
new='''      `VDC.dc_pa[15:0], `VDC.data, `VDC.data_align, `VDC.dc_da_data,
      `VDC.data_shift, `VDC.element_size, `VDC.dc_vlsu_data_shift,
      `VDC.dc_vlsu_stage_tag, `VDC.dc_vlsu_beat_tag);
  // ... and where `data` came from: the byte-mask merge of the *previous* data
  // (mb_data is a one-cycle-old copy of dc_data) or the live bus.
  if ($test$plusargs("RVV_DBG65") && dbg64_cnt < 16'd30000 &&
      `VDC.dc_da_data_vld && `VDC.dc_da_vls)
    $display("%0t D5 pa=%h dcbus=%h mb=%h mbmask=%b mbvld=%b sel=%b | split2=%b lfbsplit2=%b vfls=%b dshift=%0d rshift=%0d",
      $time, `VDC.dc_pa[15:0], `VDC.dc_data, `VDC.mb_data, `VDC.mb_bytes_vld,
      `VDC.mb_vld, `VDC.lfb_data_sel, `VDC.dc_split_second,
      `VDC.lfb_dc_split_second, `VDC.vfls, `VDC.dc_data_shift,
      `VDC.dc_rdata_shift);'''
s=s.replace(old,new,1)
open(p,'w').write(s)
print("OK")
