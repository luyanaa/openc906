p='/grid/openc906/C906_RTL_FACTORY/gen_rtl/rvv/tb/tb_aq_rvv_lsu_seq.v'
s=open(p).read()
start=s.index('            @(negedge clk); start = 1\'b1;')
end=s.index('            guard = 0;', start)
new = '''            // The strobe is the IDU's accept: one cycle wide, and the access it
            // carries exists only in that cycle, so the sequencer captures it and
            // starts the walk when the AG's vector pipe is free.  The AG is held
            // busy on the capture cycle here on purpose: that is the case the
            // capture exists for (two accesses back to back), and it is the only
            // cycle in which the pending register can be seen at all.
            ag_idle = 1'b0;
            @(negedge clk); start = 1'b1;
            #1;
            checks = checks + 1;
            if (seq_start !== 1'b0) begin
                $display("FAIL seq_start=%b on the capture cycle (sew=%0d vl=%0d vs=%0d store=%0d)",
                         seq_start, sew, vl, vstart, store);
                errors = errors + 1;
            end
            @(negedge clk); #1;
            checks = checks + 1;
            if (req_pend !== (nele != 0)) begin
                $display("FAIL req_pend=%b while the captured access waits for the AG (%0d elements, sew=%0d vl=%0d vs=%0d store=%0d)",
                         req_pend, nele, sew, vl, vstart, store);
                errors = errors + 1;
            end
            checks = checks + 1;
            if (seq_start !== 1'b0) begin
                $display("FAIL seq_start=%b while the captured access waits for the AG");
                errors = errors + 1;
            end
            // the AG finishes: the walk starts from the captured fields
            start = 1'b0; ag_idle = 1'b1;
            #1;
            checks = checks + 1;
            if (seq_start !== (nele != 0)) begin
                $display("FAIL seq_start=%b when the AG went idle with %0d elements (sew=%0d vl=%0d vs=%0d store=%0d)",
                         seq_start, nele, sew, vl, vstart, store);
                errors = errors + 1;
            end
            @(negedge clk); #1;
            checks = checks + 1;
            if (seq_start !== 1'b0) begin
                $display("FAIL seq_start still high the cycle after the walk started");
                errors = errors + 1;
            end
'''
s = s[:start] + new + s[end:]
open(p,'w').write(s)
print("OK")
