p='/grid/openc906/C906_RTL_FACTORY/gen_rtl/rvv/tb/tb_aq_rvv_lsu_seq.v'
s=open(p).read()
old='''            if (req_pend !== (nele != 0)) begin
                $display("FAIL req_pend=%b while the captured access waits for the AG (%0d elements, sew=%0d vl=%0d vs=%0d store=%0d)",
                         req_pend, nele, sew, vl, vstart, store);'''
assert s.count(old)==1
new='''            // Every start is captured, including vl <= vstart: that access still
            // has to retire, and it does so from the captured fields (done, no
            // beat), so it is pending just like any other.
            if (req_pend !== 1'b1) begin
                $display("FAIL req_pend=%b while the captured access waits for the AG (%0d elements, sew=%0d vl=%0d vs=%0d store=%0d)",
                         req_pend, nele, sew, vl, vstart, store);'''
s=s.replace(old,new,1)
open(p,'w').write(s)
print("OK")
