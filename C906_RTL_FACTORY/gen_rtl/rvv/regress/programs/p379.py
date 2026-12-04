p='/grid/openc906/C906_RTL_FACTORY/gen_rtl/rvv/tb/tb_aq_rvv_lsu_seq.v'
s=open(p).read()

old='    reg clk, rst_b, flush, start, store, eng_idle;\n'
assert s.count(old)==1
s=s.replace(old,'''    reg clk, rst_b, flush, start, store, eng_idle;
    // The AG's vector pipe has nothing of the previous access left in it.  This
    // model has no separate pipe to hold anything, so it is always idle: what
    // the sequencer needs from it is the guarantee that the walk it starts owns
    // its request-buffer entry, which the model below provides by construction.
    reg ag_idle;
    wire req_pend;
''',1)

old='        .start (start), .eng_idle (eng_idle),\n'
assert s.count(old)==1
s=s.replace(old,'        .start (start), .eng_idle (eng_idle), .ag_idle (ag_idle),\n        .req_pend (req_pend),\n',1)

# launch-cycle expectation: the strobe is captured, the walk fires one cycle later
old='''            @(negedge clk); start = 1'b1;
            // The AG captures the instruction into its replay buffer on the cycle
            // seq_start is high, and every later beat is addressed out of that
            // buffer.  A start one cycle later captures an IDU slot that has moved
            // on -- base and offset come back as zero -- so the pulse has to be in
            // this cycle, not the next one.
            #1;
            checks = checks + 1;
            if (seq_start !== (nele != 0)) begin
                $display("FAIL seq_start=%b on the launch cycle with %0d elements (sew=%0d vl=%0d vs=%0d store=%0d)",
                         seq_start, nele, sew, vl, vstart, store);
                errors = errors + 1;
            end
            @(negedge clk); start = 1'b1;
'''
s2 = s
old2='''            @(negedge clk); start = 1'b1;
            // The AG captures the instruction into its replay buffer on the cycle
            // seq_start is high, and every later beat is addressed out of that
            // buffer.  A start one cycle later captures an IDU slot that has moved
            // on -- base and offset come back as zero -- so the pulse has to be in
            // this cycle, not the next one.
            #1;
            checks = checks + 1;
            if (seq_start !== (nele != 0)) begin'''
assert s.count(old2)==1, s.count(old2)
new2='''            @(negedge clk); start = 1'b1;
            // The strobe is the IDU's accept: one cycle wide, and the access it
            // carries exists only in that cycle, so the sequencer captures it and
            // starts the walk when the AG's vector pipe is free.  seq_start
            // therefore drives the AG one cycle after the strobe, never on it.
            #1;
            checks = checks + 1;
            if (seq_start !== 1'b0) begin
                $display("FAIL seq_start=%b on the capture cycle (sew=%0d vl=%0d vs=%0d store=%0d)",
                         seq_start, sew, vl, vstart, store);
                errors = errors + 1;
            end
            if (req_pend !== (nele != 0)) begin
                $display("FAIL req_pend=%b after capturing %0d elements (sew=%0d vl=%0d vs=%0d store=%0d)",
                         req_pend, nele, sew, vl, vstart, store);
                errors = errors + 1;
            end
            @(negedge clk); #1;
            checks = checks + 1;
            if (seq_start !== (nele != 0)) begin'''
s=s.replace(old2,new2,1)

# the "still high the cycle after launch" check must move one cycle later: it now
# follows the fire cycle
old3='''            @(negedge clk); start = 1'b0;
            #1;
            checks = checks + 1;
            if (seq_start !== 1'b0) begin
                $display("FAIL seq_start still high the cycle after launch");
                errors = errors + 1;
            end'''
assert s.count(old3)==1
s=s.replace(old3,'''            @(negedge clk); start = 1'b0;
            #1;
            checks = checks + 1;
            if (seq_start !== 1'b0) begin
                $display("FAIL seq_start still high the cycle after the walk started");
                errors = errors + 1;
            end''',1)

# ag_idle must be driven
old4='    always #5 clk = ~clk;\n'
assert s.count(old4)==1
s=s.replace(old4,'''    always #5 clk = ~clk;

    initial begin ag_idle = 1'b1; end
''',1)
open(p,'w').write(s)
print("OK")
