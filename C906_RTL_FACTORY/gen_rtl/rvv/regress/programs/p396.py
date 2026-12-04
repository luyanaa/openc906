#!/usr/bin/env python3
"""Step 2bz: do the fail block's two ALU ops issue and retire, and what data does the store carry?

The vl=8 program's signature shows the store at the fail label writing `t4 = 0x56`,
the value the last check left there, so the `lui`/`addi` that should compute `0x0bad`
never reached it.  Two explanations remain: those two instructions never issue after
the taken branch, or they issue and their writebacks are lost.  This probe prints
the IDU's issue strobes, the retire PC, the AG's address and src2, and the store
data the cache is given, from the moment the retire PC enters the fail block.
"""
TB = "/grid/openc906/smart_run/logical/tb/tb.v"

ANCHOR = "// Opt-in with +RVV_DBG."

block = r'''
// The fail block, instruction by instruction.  +RVV_DBG77
reg        dbg77_on;
reg [15:0] dbg77_cnt;
wire [46:0] dbg77_sig = {`VCORE.idu_iu_ex1_alu_sel, `VCORE.idu_lsu_ex1_sel,
                         `VCORE.rtu_hpcp_retire_pc[11:0],
                         `VAG.ag_pipe_addr[15:0], `VDC.ag_dc_create_vld,
                         `VDC.ag_dc_st_data[7:0], `VAG.ag_pipe_src2_data[7:0]};
reg [46:0] dbg77_q;
initial begin
  dbg77_on  = 1'b0;
  dbg77_cnt = 16'd0;
end
always @(posedge clk) begin
  if (!dbg77_on && `VCORE.rtu_hpcp_retire_pc[11:0] >= 12'h0dc)
    dbg77_on <= 1'b1;
  dbg77_q <= dbg77_sig;
  if ($test$plusargs("RVV_DBG77") && dbg77_on && dbg77_sig != dbg77_q
      && dbg77_cnt != 16'hffff) begin
    dbg77_cnt = dbg77_cnt + 16'd1;
    $display("%0t P2 iu=%b lsu=%b pc=%h | addr=%h create=%b std=%h src2=%h",
      $time, `VCORE.idu_iu_ex1_alu_sel, `VCORE.idu_lsu_ex1_sel,
      `VCORE.rtu_hpcp_retire_pc[11:0], `VAG.ag_pipe_addr[15:0],
      `VDC.ag_dc_create_vld, `VDC.ag_dc_st_data[7:0], `VAG.ag_pipe_src2_data[7:0]);
  end
end


'''

src = open(TB).read()
assert src.count(ANCHOR) == 1
assert "RVV_DBG77" not in src
src = src.replace(ANCHOR, block.lstrip("\n") + ANCHOR, 1)
open(TB, "w").write(src)
print("patched tb.v with DBG77")
