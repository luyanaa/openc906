p='/grid/openc906/smart_run/logical/tb/tb.v'
s=open(p).read()
probe = r'''
// Why a vector request-buffer entry that has finished its walk never pops:
// every term of the pop condition, as it changes.  +RVV_DBG67
wire [12:0] dbg67_sig = {`VAG.ag_req_buffer_vld, `VAG.ag_stall, `VAG.dc_ag_stall,
                         `VAG.ag_self_stall, `VAG.dt_fsm_idle, `VAG.dt_cmplt_ready,
                         `VAG.vec_acc_vld, `VAG.vec_last_acked, `VAG.vsplit_done,
                         `VAG.vsplit_busy, `VAG.ag_pipe_last_inst, `VAG.vec_pop_ok,
                         `VAG.ag_req_buffer_pop_vld};
reg [12:0] dbg67_q;
reg [15:0] dbg67_cnt;
always @(posedge clk) begin
  dbg67_q <= dbg67_sig;
  if (dbg67_cnt != 16'hffff) dbg67_cnt <= dbg67_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG67") && (dbg67_sig != dbg67_q) && dbg67_cnt < 16'd30000)
    $display("%0t P7 rbv=%b stall=%b dcst=%b self=%b | dtidle=%b dtcmpl=%b | vacc=%b lastack=%b done=%b vsb=%b lastinst=%b popok=%b pop=%b",
      $time, `VAG.ag_req_buffer_vld, `VAG.ag_stall, `VAG.dc_ag_stall,
      `VAG.ag_self_stall, `VAG.dt_fsm_idle, `VAG.dt_cmplt_ready,
      `VAG.vec_acc_vld, `VAG.vec_last_acked, `VAG.vsplit_done, `VAG.vsplit_busy,
      `VAG.ag_pipe_last_inst, `VAG.vec_pop_ok, `VAG.ag_req_buffer_pop_vld);
end

'''
anchor='\n// Opt-in with +RVV_DBG.\n'
assert s.count(anchor)==1
s=s.replace(anchor, probe+anchor, 1)
open(p,'w').write(s)
print("OK")
