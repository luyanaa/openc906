p='/grid/openc906/C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_ag.v'
s=open(p).read()
old = '''                                  || ag_vsplit_start
                                     && !vsplit_finish_once
                                     && !vsplit_on; '''
assert s.count(old)==1
new = '''                                  || ag_vsplit_start
                                     && !vsplit_finish_once
                                     && !ag_req_buffer_vld; // LOCAL EXPERIMENT
// The third term used to be qualified by !vsplit_on (= !vsplit_busy), which is
// the walk's own notion of being in flight -- and it is still high in the cycle
// the *next* access's start pulse arrives, because the walker only falls back to
// idle in the cycle after its last beat.  Measured with the sequencer's busy
// holding the slot: the second vle32.v's start pulse landed in exactly that
// cycle, the entry was never created, the beats were then run out of the dead
// IDU slot and addressed at 0, the DC's load never came back, and the walk sat
// in S_ELEM for ever.  What the term has to exclude is an entry that already
// exists (the walk runs out of it, and it is popped after the last beat), which
// is ag_req_buffer_vld itself. '''
s=s.replace(old,new,1)
open(p,'w').write(s)
print("AG OK")

t='/grid/openc906/smart_run/logical/tb/tb.v'
s=open(t).read()
probe = r'''
// The creation of a vector access's request-buffer entry, at the cycle the
// sequencer starts the walk.  +RVV_DBG60
reg [15:0] dbg60_cnt;
always @(posedge clk) begin
  if (dbg60_cnt != 16'hffff) dbg60_cnt <= dbg60_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG60") && (`VAG.ag_vsplit_start || `VAG.ag_req_buffer_create_vld)
      && dbg60_cnt < 16'd2000)
    $display("%0t C0 vsstart=%b create=%b rbv=%b vsb=%b fin1=%b dp=%b instvld=%b src0=%h func=%h addr=%h",
      $time, `VAG.ag_vsplit_start, `VAG.ag_req_buffer_create_vld,
      `VAG.ag_req_buffer_vld, `VAG.vsplit_busy, `VAG.vsplit_finish_once,
      `VAG.ag_dp_sel, `VAG.ag_inst_vld, `VAG.ag_src0_data, `VAG.ag_func,
      `VAG.ag_pipe_addr[15:0]);
end

'''
anchor='\n// Opt-in with +RVV_DBG.\n'
assert s.count(anchor)==1
s=s.replace(anchor, probe+anchor, 1)
open(t,'w').write(s)
print("TB OK")
