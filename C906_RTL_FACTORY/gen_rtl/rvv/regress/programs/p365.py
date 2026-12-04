ROOT='/grid/openc906/C906_RTL_FACTORY/gen_rtl/'

# ---------------- sequencer: capture the request, fire when the AG is idle ----
p=ROOT+'rvv/rtl/aq_rvv_lsu_seq.v'
s=open(p).read()
old='    // issue\n    input             start,\n'
assert s.count(old)==1
s=s.replace(old, '''    // issue
    input             start,
    // Nothing of the previous access is left in the AG's vector pipe.  The start
    // above is one cycle wide and comes from the IDU's EX1 accept, so it cannot
    // be retried: an access whose pulse arrives while the AG is still finishing
    // the one before it would be silently dropped (measured: the second
    // consecutive vle32.v).  So the access is captured here and the walk fires on
    // this instead.
    input             ag_idle,
''',1)
old='    output            seq_start,\n    output     [7:0]  seq_vl,\n    output     [6:0]  seq_vstart,\n'
if s.count(old)!=1:
    old='    output            seq_start,\n    output     [7:0]  seq_vl,\n    output     [6:0]  seq_vstart,\n'
assert s.count(old)>=1
# add req_pend output next to busy/done/trap
old2='    output reg        busy,\n    output reg        done,\n'
assert s.count(old2)==1
s=s.replace(old2, '    output            req_pend,\n    output reg        busy,\n    output reg        done,\n',1)

# pending descriptor
old3='    output reg        trap,\n    output     [7:0]  vl_upval\n);\n'
assert s.count(old3)==1
s=s.replace(old3, '''    output reg        trap,
    output     [7:0]  vl_upval
);
    // ---- the captured access --------------------------------------------
    reg        pend_vld;
    reg [4:0]  pend_vd;
    reg        pend_store;
    reg [1:0]  pend_sew;
    reg [7:0]  pend_vl;
    reg [6:0]  pend_vstart;
    assign req_pend = pend_vld;
''',1)

# start / seq_start / seq_vl / seq_vstart
old4='    assign seq_start  = start && (state == S_IDLE) && (vl > {1\'b0, vstart});\n'
assert s.count(old4)==1
s=s.replace(old4, '''    // Capture on the accept strobe, fire when the AG is free.  One access at a
    // time: the core also holds the IDU off while this is pending or running.
    wire fire = pend_vld && (state == S_IDLE) && !busy && ag_idle;
    assign seq_start  = fire && (pend_vl > {1'b0, pend_vstart});
''',1)
old5='    assign seq_vl     = vl;\n    assign seq_vstart = vstart;\n'
assert s.count(old5)==1
s=s.replace(old5, '''    assign seq_vl     = pend_vl;
    assign seq_vstart = pend_vstart;
''',1)

# S_IDLE decode
old6='''                    if (start) begin
                        sew_r    <= sew;
                        store_r  <= store;
                        vd_r     <= vd;
                        vl_r     <= vl;

                        ele      <= {1'b0, vstart};'''
assert s.count(old6)==1
s=s.replace(old6, '''                    if (fire) begin
                        pend_vld <= 1'b0;
                        sew_r    <= pend_sew;
                        store_r  <= pend_store;
                        vd_r     <= pend_vd;
                        vl_r     <= pend_vl;

                        ele      <= {1'b0, pend_vstart};''',1)
old7='''                        if (vl > {1\'b0, vstart}) begin'''
assert s.count(old7)==1
s=s.replace(old7,'''                        if (pend_vl > {1'b0, pend_vstart}) begin''',1)

# capture + reset of pending
old8='''            state <= S_IDLE; seq_ack <= 1'b0;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0;
            ele <= 8'd0; vl_r <= 8'd0;'''
assert s.count(old8)==1
s=s.replace(old8,'''            state <= S_IDLE; seq_ack <= 1'b0;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0;
            pend_vld <= 1'b0; pend_vd <= 5'd0; pend_store <= 1'b0;
            pend_sew <= 2'd0; pend_vl <= 8'd0; pend_vstart <= 7'd0;
            ele <= 8'd0; vl_r <= 8'd0;''',1)
old9='''        else if (flush) begin
            state <= S_IDLE; seq_ack <= 1'b0;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0;
            data_seen <= 1'b0; beat_created <= 1'b0;
        end'''
assert s.count(old9)==1
s=s.replace(old9,'''        else if (flush) begin
            state <= S_IDLE; seq_ack <= 1'b0;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0;
            pend_vld <= 1'b0;
            data_seen <= 1'b0; beat_created <= 1'b0;
        end''',1)
old10='''            else begin
                lsu_data_vld_q <= lsu_data_vld;'''
assert s.count(old10)==1
s=s.replace(old10,'''            else begin
                // the access's own fields, at the cycle the IDU is giving it to
                // the LSU -- they name the instruction only then
                if (start && !pend_vld && !busy && (state == S_IDLE)) begin
                    pend_vld     <= 1'b1;
                    pend_vd      <= vd;
                    pend_store   <= store;
                    pend_sew     <= sew;
                    pend_vl      <= vl;
                    pend_vstart  <= vstart;
                end
                lsu_data_vld_q <= lsu_data_vld;''',1)
open(p,'w').write(s)
print('SEQ OK')

# ---------------- core: plumb ag_idle, drive start with the raw strobe ------
p=ROOT+'cpu/rtl/aq_core.v'
s=open(p).read()
old='wire                 rvv_lsu_seq_busy;\n'
assert s.count(old)==1
s=s.replace(old, old+'wire                 rvv_lsu_seq_pend;\nwire                 rvv_vs_idle;\n',1)
old='assign rvv_lsu_seq_req = rvv_lsu_ex1_vec && !rvv_lsu_seq_busy && rvv_vec_score_ok;\n'
assert s.count(old)==1
s=s.replace(old, '''// ... and it is a one-cycle strobe, so it must not also carry the "can start
// now" condition: the sequencer captures it and starts the walk when the AG's
// vector pipe is free (ag_idle).  Measured with the busy term here: the second
// consecutive vle32.v's strobe arrived while the first walk was running and was
// dropped, taking the access with it.
assign rvv_lsu_seq_req = rvv_lsu_ex1_vec && rvv_vec_score_ok;
''',1)
old='    .start                (rvv_lsu_seq_req     ),\n'
assert s.count(old)==1
s=s.replace(old, old+'    .ag_idle              (rvv_vs_idle         ),\n',1)
old='    .busy                 (rvv_lsu_seq_busy    ),\n'
assert s.count(old)==1
s=s.replace(old, '    .req_pend             (rvv_lsu_seq_pend    ),\n'+old,1)
# the LSU's vector side idle, from the LSU
old='  .lsu_idu_full                 (lsu_idu_full_lsu            ),\n'
assert s.count(old)==1
s=s.replace(old, '''  .vlsu_vs_idle                 (rvv_vs_idle                 ),
'''+old,1)
open(p,'w').write(s)
print('CORE OK')
