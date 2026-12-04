p = "C906_RTL_FACTORY/gen_rtl/rvv/tb/tb_aq_lsu_vsplit.v"
s = open(p).read()
a = """            @(negedge rvv_clk); beat_ack = 1'b0;
            guard = guard + 1;"""
assert s.count(a) == 1, s.count(a)
b = """            // The acknowledgement is a level in the real design (the DC's create
            // and the store data grant both last more than one cycle): hold it one
            // more cycle and require that the walk does not move again.  Without
            // the edge-detected ack this fires on every non-last beat, which is
            // how the load's second beat ended up at base+16.
            @(negedge rvv_clk);
            if (busy && (offset_up !== 1'b0)) begin
                $display("FAIL sew=%0d vl=%0d vst=%0d a second ack cycle moved the offset",
                         sew, vl, vstart);
                errors = errors + 1;
            end
            beat_ack = 1'b0;
            guard = guard + 1;"""
s = s.replace(a, b)
open(p, "w").write(s)
print("p248 tb ok")
