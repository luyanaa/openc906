p='/grid/openc906/smart_run/logical/tb/tb.v'
s=open(p).read()
old='''    if (`VSEQ.st_vld && `VSEQ.st_ack)
      $display("%0t S8 TAKE  vd_r=%0d data=%h bytes=%b beat=%0d inst=%h",
        $time, `VSEQ.vd_r, `VSEQ.pres_data, `VSEQ.st_bytes, `VSEQ.beat_no,
        `VCORE.rvv_idu_ex1_inst);'''
new='''    if (`VSEQ.st_vld && `VSEQ.st_ack)
      $display("%0t S8 TAKE  vd_r=%0d data=%h bytes=%b beat=%0d dcpa=%h inst=%h",
        $time, `VSEQ.vd_r, `VSEQ.pres_data, `VSEQ.st_bytes, `VSEQ.beat_no,
        `VDC.dc_pa, `VCORE.rvv_idu_ex1_inst);'''
assert s.count(old)==1
s=s.replace(old,new,1)
anchor='`define VDP `VCORE.x_aq_idu_top.x_aq_idu_id_dp'
assert s.count(anchor)==1
s=s.replace(anchor, '`define VDC  `CPU_TOP.x_aq_top_0.x_aq_core.x_aq_lsu_top.x_aq_lsu_dc\n'+anchor,1)
open(p,'w').write(s)
print("OK")
