p='/grid/openc906/smart_run/logical/tb/tb.v'
s=open(p).read()
probe = r'''
// Which term of the AG's own stall is holding the pipe: the five that make
// ag_self_stall, as they change.  +RVV_DBG70
wire [12:0] dbg70_sig = {`VAG.ag_pipe_tlb_miss, `VAG.mcic_ag_stall, `VAG.dt_stall,
                         `VAG.vsplit_stall, `VAG.ag_dcache_grnt, `VAG.ag_pipe_ca,
                         `VAG.target_ca_ff, `VAG.ag_pipe_inst_vld,
                         `VAG.ag_pipe_addr[15:0], `VAG.ag_self_stall};
reg [12:0] dbg70_q;
reg [15:0] dbg70_cnt;
always @(posedge clk) begin
  dbg70_q <= dbg70_sig;
  if (dbg70_cnt != 16'hffff) dbg70_cnt <= dbg70_cnt + 16'd1;
  if ($test$plusargs("RVV_DBG70") && (dbg70_sig != dbg70_q) && dbg70_cnt < 16'd30000)
    $display("%0t P0 tlbmiss=%b mcic=%b dt=%b vsplit=%b grnt=%b ca=%b cafe=%b | instvld=%b addr=%h self=%b",
      $time, `VAG.ag_pipe_tlb_miss, `VAG.mcic_ag_stall, `VAG.dt_stall,
      `VAG.vsplit_stall, `VAG.ag_dcache_grnt, `VAG.ag_pipe_ca,
      `VAG.target_ca_ff, `VAG.ag_pipe_inst_vld, `VAG.ag_pipe_addr[15:0],
      `VAG.ag_self_stall);
end

'''
anchor='\n// Opt-in with +RVV_DBG.\n'
assert s.count(anchor)==1
s=s.replace(anchor, probe+anchor, 1)
open(p,'w').write(s)
print("OK")
